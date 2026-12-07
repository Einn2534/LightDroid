using Microsoft.Extensions.Options;
using System.Collections.Concurrent;

namespace LightDroid;

public sealed partial class DeviceManager
{
    private readonly SemaphoreSlim _admissionGate = new(1, 1);
    private readonly ConcurrentDictionary<string, SemaphoreSlim> _deviceGates = new(StringComparer.OrdinalIgnoreCase);
    private readonly StateStore _store;
    private readonly JsonlAuditLog _audit;
    private readonly ProcessRunner _processes;
    private readonly JobObjectManager _jobObjects;
    private readonly AndroidToolchain _toolchain;
    private readonly AndroidTargetGuard _targets;
    private readonly PortAllocator _ports;
    private readonly MemoryAdmission _admission;
    private readonly StorageAdmission _storageAdmission;
    private readonly LightDroidOptions _options;

    public DeviceManager(
        StateStore store,
        JsonlAuditLog audit,
        ProcessRunner processes,
        JobObjectManager jobObjects,
        AndroidToolchain toolchain,
        AndroidTargetGuard targets,
        PortAllocator ports,
        MemoryAdmission admission,
        StorageAdmission storageAdmission,
        IOptions<LightDroidOptions> options)
    {
        _store = store;
        _audit = audit;
        _processes = processes;
        _jobObjects = jobObjects;
        _toolchain = toolchain;
        _targets = targets;
        _ports = ports;
        _admission = admission;
        _storageAdmission = storageAdmission;
        _options = options.Value;
    }

    internal SemaphoreSlim GetDeviceGate(string canonicalDeviceId) =>
        _deviceGates.GetOrAdd(canonicalDeviceId, _ => new SemaphoreSlim(1, 1));

    public async Task<IReadOnlyList<DeviceView>> ListAsync(CancellationToken cancellationToken)
    {
        var state = await _store.ReadAsync(cancellationToken);
        return state.Devices.Select(device => ToView(device, GetRuntime(state, device.Id))).ToArray();
    }

    public async Task<OperationResult> StopAsync(string id, CancellationToken cancellationToken)
    {
        var initialState = await _store.ReadAsync(cancellationToken);
        var initialDevice = FindDevice(initialState, id);
        if (initialDevice is null)
        {
            return new OperationResult(false, "not-found", "Device not found.");
        }

        var deviceGate = GetDeviceGate(initialDevice.Id);
        await deviceGate.WaitAsync(cancellationToken);
        try
        {
            var state = await _store.ReadAsync(cancellationToken);
            var device = FindDevice(state, initialDevice.Id);
            if (device is null)
            {
                return new OperationResult(false, "not-found", "Device not found.");
            }

            var runtime = GetRuntime(state, device.Id);
            var expectedHostProcess = _targets.IsExpectedHostProcess(runtime);
            if (runtime.Status == DeviceStatus.Stopped && !(runtime.ProcessId.HasValue && expectedHostProcess))
            {
                return new OperationResult(true, "already-stopped", "Device is already stopped.", ToView(device, runtime));
            }

            // Transition to Stopping first; once started, complete termination even if the caller disconnects.
            var stopping = runtime with
            {
                Status = DeviceStatus.Stopping,
                UpdatedAt = DateTimeOffset.UtcNow
            };
            await SaveRuntimeAsync(stopping, CancellationToken.None);

            ProcessResult? adbResult = null;
            TargetIdentityResult? identity = null;
            if (!string.IsNullOrWhiteSpace(runtime.Serial) && _toolchain.GetStatus().SdkReady)
            {
                try
                {
                    identity = await _targets.VerifyAsync(device, runtime, CancellationToken.None);
                    if (identity.Matches)
                    {
                        adbResult = await _processes.RunAsync(
                            _toolchain.AdbPath,
                            AdbCommandFactory.ForSerial(runtime.Serial, "emu", "kill"),
                            _toolchain.EnvironmentVariables(),
                            TimeSpan.FromSeconds(10),
                            CancellationToken.None);
                    }
                }
                catch (Exception ex)
                {
                    Console.Error.WriteLine($"[DeviceManager] ADB stop probe failed for '{device.Id}': {ex.Message}");
                }
            }

            expectedHostProcess = _targets.IsExpectedHostProcess(runtime);
            if (runtime.ProcessId.HasValue && expectedHostProcess)
            {
                var deadline = DateTimeOffset.UtcNow.AddSeconds(10);
                while (_targets.IsExpectedHostProcess(runtime) && DateTimeOffset.UtcNow < deadline)
                {
                    await Task.Delay(250, CancellationToken.None);
                }

                if (_targets.IsExpectedHostProcess(runtime))
                {
                    _processes.KillProcessTree(runtime.ProcessId.Value);
                    _processes.KillChildrenOf(runtime.ProcessId.Value);
                }
            }

            _jobObjects.TerminateAndRemove(device.Id);

            var staleBinding = identity is { Matches: false } && !expectedHostProcess;
            var stopError = staleBinding
                ? $"Stale target binding was cleared without sending a mutable command: {identity!.Reason}"
                : adbResult is { Success: false }
                    ? "ADB stop failed; the verified target process was terminated directly."
                    : null;
            var stopped = runtime.WithoutProcess(DeviceStatus.Stopped, stopError);
            await SaveRuntimeAsync(stopped, CancellationToken.None);
            await _audit.WriteAsync("device-stopped", new
            {
                deviceId = device.Id,
                serial = runtime.Serial,
                processId = runtime.ProcessId,
                adbSuccess = adbResult?.Success,
                identityMatched = identity?.Matches,
                expectedHostProcess
            }, CancellationToken.None);
            var outcome = staleBinding ? "stale-binding-cleared" : "stopped";
            return new OperationResult(true, outcome, stopped.LastError ?? "Device stopped.", ToView(device, stopped));
        }
        finally
        {
            deviceGate.Release();
        }
    }

    internal async Task<(DeviceDefinition? Device, DeviceRuntime? Runtime)> ReadDeviceAsync(
        string id, CancellationToken cancellationToken)
    {
        var state = await _store.ReadAsync(cancellationToken);
        var device = FindDevice(state, id);
        return (device, device is null ? null : GetRuntime(state, device.Id));
    }

    private static DeviceDefinition? FindDevice(LightDroidState state, string id) =>
        state.Devices.FirstOrDefault(item => string.Equals(item.Id, id, StringComparison.OrdinalIgnoreCase));

    private static DeviceRuntime GetRuntime(LightDroidState state, string deviceId) =>
        state.Runtimes.TryGetValue(deviceId, out var runtime)
            ? runtime
            : new DeviceRuntime { DeviceId = deviceId, UpdatedAt = DateTimeOffset.UtcNow };

    internal Task SaveRuntimeAsync(DeviceRuntime runtime, CancellationToken cancellationToken) =>
        _store.UpdateAsync(state => state with { Runtimes = WithRuntime(state, runtime) }, cancellationToken);

    private static IReadOnlyDictionary<string, DeviceRuntime> WithRuntime(
        LightDroidState state,
        DeviceRuntime runtime)
    {
        var runtimes = new Dictionary<string, DeviceRuntime>(state.Runtimes, StringComparer.OrdinalIgnoreCase)
        {
            [runtime.DeviceId] = runtime
        };
        return runtimes;
    }

    internal static DeviceView ToView(DeviceDefinition device, DeviceRuntime runtime) =>
        new(
            device.Id,
            device.DisplayName,
            device.Kind,
            device.MemoryMb,
            device.Groups,
            runtime.Status,
            runtime.RequestedMode,
            runtime.Serial,
            runtime.ConsolePort,
            runtime.ProcessId,
            runtime.ProcessStartedAt,
            runtime.StartedAt,
            runtime.LastError,
            device.EffectiveMemoryMb);

    private static string SafeMessage(string standardError, string standardOutput)
    {
        var message = string.IsNullOrWhiteSpace(standardError) ? standardOutput : standardError;
        message = message.Replace('\r', ' ').Replace('\n', ' ').Trim();
        return message.Length <= 500 ? message : message[..500];
    }
}
