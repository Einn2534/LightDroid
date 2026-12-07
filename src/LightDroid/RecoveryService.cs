using Microsoft.Extensions.Options;
using System.Diagnostics;

namespace LightDroid;

public sealed class RecoveryService
{
    private readonly DeviceManager _devices;
    private readonly ProcessRunner _processes;
    private readonly JobObjectManager _jobObjects;
    private readonly AndroidTargetGuard _targets;
    private readonly AndroidToolchain _toolchain;
    private readonly JsonlAuditLog _audit;
    private readonly LightDroidOptions _options;

    public RecoveryService(
        DeviceManager devices,
        ProcessRunner processes,
        JobObjectManager jobObjects,
        AndroidTargetGuard targets,
        AndroidToolchain toolchain,
        JsonlAuditLog audit,
        IOptions<LightDroidOptions> options)
    {
        _devices = devices;
        _processes = processes;
        _jobObjects = jobObjects;
        _targets = targets;
        _toolchain = toolchain;
        _audit = audit;
        _options = options.Value;
    }

    public Task<OperationResult> RecoverAsync(
        string id,
        string reason,
        CancellationToken cancellationToken) =>
        RecoverAsync(id, reason, cancellationToken, expectedProcessId: null, expectedProcessStartedAt: null);

    internal async Task<OperationResult> RecoverAsync(
        string id,
        string reason,
        CancellationToken cancellationToken,
        int? expectedProcessId,
        DateTimeOffset? expectedProcessStartedAt)
    {
        var (initialDef, _) = await _devices.ReadDeviceAsync(id, cancellationToken);
        if (initialDef is null)
        {
            return new OperationResult(false, "not-found", "Device not found.");
        }

        var deviceGate = _devices.GetDeviceGate(initialDef.Id);
        await deviceGate.WaitAsync(cancellationToken);
        try
        {
            var (definition, runtime) = await _devices.ReadDeviceAsync(initialDef.Id, cancellationToken);
            if (definition is null || runtime is null)
            {
                return new OperationResult(false, "not-found", "Device not found.");
            }

            if (runtime.Status is DeviceStatus.Stopped or DeviceStatus.Queued or DeviceStatus.Starting or DeviceStatus.Stopping or DeviceStatus.Recovering)
            {
                return new OperationResult(true, "not-needed", $"Device is in '{runtime.Status}' state; recovery not needed.", DeviceManager.ToView(definition, runtime));
            }

            if (expectedProcessId.HasValue &&
                (runtime.ProcessId != expectedProcessId || runtime.ProcessStartedAt != expectedProcessStartedAt))
            {
                return new OperationResult(true, "not-needed", "Device runtime generation changed before recovery began.", DeviceManager.ToView(definition, runtime));
            }

            var started = Stopwatch.GetTimestamp();
            var mode = runtime.RequestedMode ?? EmulatorMode.Headless;
            var recovering = runtime with
            {
                Status = DeviceStatus.Recovering,
                LastError = $"Recovery started: {reason}",
                UpdatedAt = DateTimeOffset.UtcNow
            };
            await _devices.SaveRuntimeAsync(recovering, CancellationToken.None);

            var snapshotCorruption = reason.Contains("snapshot", StringComparison.OrdinalIgnoreCase);
            string? quarantinePath = null;
            OperationResult result;
            try
            {
                _jobObjects.TerminateAndRemove(definition.Id);
                if (runtime.ProcessId.HasValue && _targets.IsExpectedHostProcess(runtime))
                {
                    _processes.KillProcessTree(runtime.ProcessId.Value);
                    _processes.KillChildrenOf(runtime.ProcessId.Value);
                }

                if (snapshotCorruption)
                {
                    quarantinePath = QuarantineSnapshots(definition);
                }

                var resetRuntime = recovering.WithoutProcess(DeviceStatus.Stopped, recovering.LastError);
                await _devices.SaveRuntimeAsync(resetRuntime, CancellationToken.None);

                using var deadline = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
                deadline.CancelAfter(TimeSpan.FromSeconds(_options.RecoveryDeadlineSeconds));
                try
                {
                    result = await _devices.StartForRecoveryUnlockedAsync(definition.Id, mode, snapshotCorruption, deadline.Token);
                }
                catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
                {
                    result = new OperationResult(false, "timeout", $"Recovery exceeded {_options.RecoveryDeadlineSeconds} seconds.");
                }
            }
            catch (Exception exception)
            {
                var failed = recovering.WithoutProcess(DeviceStatus.Failed, $"Recovery failed: {exception.Message}");
                await _devices.SaveRuntimeAsync(failed, CancellationToken.None);
                var failDuration = Stopwatch.GetElapsedTime(started);
                await _audit.WriteAsync("device-recovery-completed", new
                {
                    deviceId = definition.Id,
                    reason,
                    snapshotCorruption,
                    quarantinePath,
                    success = false,
                    outcome = "failed",
                    error = exception.Message,
                    durationMs = (long)failDuration.TotalMilliseconds,
                    withinDeadline = failDuration <= TimeSpan.FromSeconds(_options.RecoveryDeadlineSeconds)
                }, CancellationToken.None);
                if (exception is OperationCanceledException or LightDroidException)
                {
                    throw;
                }
                return new OperationResult(false, "failed", $"Recovery failed: {exception.Message}", DeviceManager.ToView(definition, failed));
            }

            var duration = Stopwatch.GetElapsedTime(started);
            await _audit.WriteAsync("device-recovery-completed", new
            {
                deviceId = definition.Id,
                reason,
                snapshotCorruption,
                quarantinePath,
                result.Success,
                result.Outcome,
                durationMs = (long)duration.TotalMilliseconds,
                withinDeadline = duration <= TimeSpan.FromSeconds(_options.RecoveryDeadlineSeconds)
            }, CancellationToken.None);
            return result with
            {
                Message = $"{result.Message} Recovery duration: {duration.TotalSeconds:F1}s."
            };
        }
        finally
        {
            deviceGate.Release();
        }
    }

    private string? QuarantineSnapshots(DeviceDefinition device)
    {
        var instanceRoot = Path.GetFullPath(_toolchain.InstanceRoot)
            .TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar) + Path.DirectorySeparatorChar;
        var avdPath = Path.GetFullPath(device.AvdPath);
        if (!avdPath.StartsWith(instanceRoot, StringComparison.OrdinalIgnoreCase))
        {
            throw new LightDroidException("Refusing to quarantine snapshots outside the LightDroid instance root.");
        }

        var snapshotsPath = Path.Combine(avdPath, "snapshots");
        if (!Directory.Exists(snapshotsPath))
        {
            return null;
        }

        var quarantineRoot = Path.Combine(_options.DataRoot, "quarantine", device.Id);
        Directory.CreateDirectory(quarantineRoot);
        var destination = Path.Combine(quarantineRoot, $"snapshots-{DateTimeOffset.UtcNow:yyyyMMdd-HHmmssfff}");
        Directory.Move(snapshotsPath, destination);
        return destination;
    }
}
