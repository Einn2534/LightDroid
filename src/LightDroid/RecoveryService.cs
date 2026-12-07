using Microsoft.Extensions.Options;
using System.Diagnostics;

namespace LightDroid;

public sealed class RecoveryService
{
    private readonly SemaphoreSlim _gate = new(1, 1);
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

    public async Task<OperationResult> RecoverAsync(
        string id,
        string reason,
        CancellationToken cancellationToken)
    {
        await _gate.WaitAsync(cancellationToken);
        try
        {
            var (definition, runtime) = await _devices.ReadDeviceAsync(id, cancellationToken);
            if (definition is null || runtime is null)
            {
                return new OperationResult(false, "not-found", "Device not found.");
            }

            if (runtime.Status is DeviceStatus.Stopped or DeviceStatus.Queued)
            {
                return new OperationResult(true, "not-needed", "Device is stopped; recovery not needed.", DeviceManager.ToView(definition, runtime));
            }

            var started = Stopwatch.GetTimestamp();
            var mode = runtime.RequestedMode ?? EmulatorMode.Headless;
            var recovering = runtime with
            {
                Status = DeviceStatus.Recovering,
                LastError = $"Recovery started: {reason}",
                UpdatedAt = DateTimeOffset.UtcNow
            };
            await _devices.SaveRuntimeAsync(recovering, cancellationToken);
            _jobObjects.TerminateAndRemove(id);
            if (runtime.ProcessId.HasValue)
            {
                _processes.KillProcessTree(runtime.ProcessId.Value);
                _processes.KillChildrenOf(runtime.ProcessId.Value);
            }

            var snapshotCorruption = reason.Contains("snapshot", StringComparison.OrdinalIgnoreCase);
            string? quarantinePath = null;
            if (snapshotCorruption)
            {
                quarantinePath = QuarantineSnapshots(definition);
            }

            var resetRuntime = recovering.WithoutProcess(DeviceStatus.Stopped, recovering.LastError);
            await _devices.SaveRuntimeAsync(resetRuntime, cancellationToken);
            using var deadline = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
            deadline.CancelAfter(TimeSpan.FromSeconds(_options.RecoveryDeadlineSeconds));
            OperationResult result;
            try
            {
                result = await _devices.StartForRecoveryAsync(id, mode, snapshotCorruption, deadline.Token);
            }
            catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
            {
                result = new OperationResult(false, "timeout", $"Recovery exceeded {_options.RecoveryDeadlineSeconds} seconds.");
            }

            var duration = Stopwatch.GetElapsedTime(started);
            await _audit.WriteAsync("device-recovery-completed", new
            {
                deviceId = id,
                reason,
                snapshotCorruption,
                quarantinePath,
                result.Success,
                result.Outcome,
                durationMs = (long)duration.TotalMilliseconds,
                withinDeadline = duration <= TimeSpan.FromSeconds(_options.RecoveryDeadlineSeconds)
            }, cancellationToken);
            return result with
            {
                Message = $"{result.Message} Recovery duration: {duration.TotalSeconds:F1}s."
            };
        }
        finally
        {
            _gate.Release();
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
