using System.Text.RegularExpressions;

namespace LightDroid;

public sealed partial class DeviceManager
{
    public Task<OperationResult> StartAsync(
        string id,
        StartDeviceRequest request,
        CancellationToken cancellationToken) =>
        StartCoreAsync(id, request, forceColdBoot: false, requireQueued: false, expectedQueuedMode: null, cancellationToken);

    internal Task<OperationResult> StartIfQueuedAsync(
        string id,
        EmulatorMode expectedMode,
        CancellationToken cancellationToken) =>
        StartCoreAsync(
            id,
            new StartDeviceRequest(expectedMode, QueueIfInsufficientMemory: false),
            forceColdBoot: false,
            requireQueued: true,
            expectedQueuedMode: expectedMode,
            cancellationToken);

    internal Task<OperationResult> StartForRecoveryUnlockedAsync(
        string canonicalDeviceId,
        EmulatorMode mode,
        bool forceColdBoot,
        CancellationToken cancellationToken) =>
        StartCoreUnlockedAsync(
            canonicalDeviceId,
            new StartDeviceRequest(mode, QueueIfInsufficientMemory: false),
            forceColdBoot,
            requireQueued: false,
            expectedQueuedMode: null,
            cancellationToken);

    private async Task<OperationResult> StartCoreAsync(
        string id,
        StartDeviceRequest request,
        bool forceColdBoot,
        bool requireQueued,
        EmulatorMode? expectedQueuedMode,
        CancellationToken cancellationToken)
    {
        _toolchain.RequireReady();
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
            return await StartCoreUnlockedAsync(
                initialDevice.Id,
                request,
                forceColdBoot,
                requireQueued,
                expectedQueuedMode,
                cancellationToken);
        }
        finally
        {
            deviceGate.Release();
        }
    }

    private async Task<OperationResult> StartCoreUnlockedAsync(
        string canonicalDeviceId,
        StartDeviceRequest request,
        bool forceColdBoot,
        bool requireQueued,
        EmulatorMode? expectedQueuedMode,
        CancellationToken cancellationToken)
    {
        while (true)
        {
            _toolchain.RequireReady();
            var state = await _store.ReadAsync(cancellationToken);
            var device = FindDevice(state, canonicalDeviceId);
            if (device is null)
            {
                return new OperationResult(false, "not-found", "Device not found.");
            }

            var current = GetRuntime(state, device.Id);
            if (requireQueued && (current.Status != DeviceStatus.Queued || current.RequestedMode != expectedQueuedMode))
            {
                return new OperationResult(true, "dequeued", "Device is no longer queued for start.", ToView(device, current));
            }

            if (current.Status is DeviceStatus.Running or DeviceStatus.Starting or DeviceStatus.Recovering)
            {
                var identity = await _targets.VerifyAsync(device, current, cancellationToken);
                var existing = await TryReuseProcessAsync(device, current, identity, cancellationToken);
                if (existing is not null)
                {
                    return existing;
                }

                current = current.WithoutProcess(DeviceStatus.Stopped, "A stale runtime binding was cleared before restart.");
                await SaveRuntimeAsync(current, cancellationToken);
                await _audit.WriteAsync("device-stale-runtime-cleared", new { deviceId = device.Id, identity.Reason }, cancellationToken);
            }

            // Hold the short-lived admission gate only for storage/memory checks, port allocation, and Starting reservation.
            DeviceRuntime starting;
            int port;
            string serial;
            await _admissionGate.WaitAsync(cancellationToken);
            try
            {
                var storage = _storageAdmission.Evaluate(_toolchain.InstanceRoot);
                if (!storage.Allowed)
                {
                    var storageMessage = storage.AvailableBytes is null
                        ? "保存先の空き容量を取得できないため、端末を起動できません。"
                        : "保存先の空き容量が10 GiB未満のため、端末を起動できません。";
                    await _audit.WriteAsync("device-start-rejected", new
                    {
                        deviceId = device.Id,
                        reason = storage.Reason,
                        storage.AvailableBytes,
                        storage.RequiredBytes
                    }, cancellationToken);
                    return new OperationResult(false, "rejected", storageMessage, ToView(device, current));
                }

                var admission = _admission.Evaluate(device.EffectiveMemoryMb);
                if (!admission.Allowed)
                {
                    return await HandleInsufficientMemoryAsync(device, current, request, admission, cancellationToken);
                }

                port = await _ports.AllocateAsync(cancellationToken);
                serial = $"emulator-{port}";
                var now = DateTimeOffset.UtcNow;
                starting = new DeviceRuntime
                {
                    DeviceId = device.Id,
                    Status = DeviceStatus.Starting,
                    RequestedMode = request.Mode,
                    Serial = serial,
                    ConsolePort = port,
                    StartedAt = now,
                    UpdatedAt = now
                };
                await SaveRuntimeAsync(starting, cancellationToken);
            }
            finally
            {
                _admissionGate.Release();
            }

            var result = await LaunchAndBootAsync(device, starting, request.Mode, port, serial, forceColdBoot, cancellationToken);
            if (result is not null)
            {
                return result;
            }
            // Quick Boot failed; retry cold boot under the same deviceGate without allowing Stop to slip in between.
            forceColdBoot = true;
            requireQueued = false;
        }
    }

    private async Task<OperationResult?> TryReuseProcessAsync(
        DeviceDefinition device,
        DeviceRuntime current,
        TargetIdentityResult activeIdentity,
        CancellationToken cancellationToken)
    {
        var activeReason = activeIdentity.Reason;
        if (activeIdentity.Matches && current.Status == DeviceStatus.Running)
        {
            return new OperationResult(true, "already-running", "Device is already active.", ToView(device, current));
        }

        if (activeIdentity.Matches && current.ProcessId.HasValue)
        {
            var activeBoot = await WaitForBootAsync(current.Serial!, current.ProcessId.Value, cancellationToken);
            if (activeBoot.Success)
            {
                var reconciled = current with
                {
                    Status = DeviceStatus.Running,
                    LastError = null,
                    UpdatedAt = DateTimeOffset.UtcNow
                };
                await SaveRuntimeAsync(reconciled, cancellationToken);
                return new OperationResult(true, "reconciled-running", "Existing emulator boot completed.", ToView(device, reconciled));
            }
            activeReason = activeBoot.Message;
        }

        if (_targets.IsExpectedHostProcess(current))
        {
            return new OperationResult(
                false,
                "identity-unverified",
                $"The registered emulator process is live but cannot be reconciled safely: {activeReason}",
                ToView(device, current));
        }

        return null;
    }

    private async Task<OperationResult> HandleInsufficientMemoryAsync(
        DeviceDefinition device,
        DeviceRuntime current,
        StartDeviceRequest request,
        AdmissionDecision admission,
        CancellationToken cancellationToken)
    {
        var admissionMessage = admission.Reason switch
        {
            "commit-pressure" => "Windowsのコミット使用率が起動制限に達しています。",
            "insufficient-commit-headroom" => "起動後にWindowsのコミット使用率が上限に達する見込みです。",
            "memory-metrics-unavailable" => "Windowsのメモリ情報を取得できないため起動を待機します。",
            _ => "起動後にWindows用の空きメモリを確保できません。"
        };
        if (!request.QueueIfInsufficientMemory)
        {
            await _audit.WriteAsync("device-start-rejected", new
            {
                deviceId = device.Id,
                admission.AvailableBytes,
                admission.RequiredBytes,
                admission.CommitUsedBytes,
                admission.CommitLimitBytes,
                admission.RequiredCommitBytes,
                reason = admission.Reason
            }, cancellationToken);
            return new OperationResult(false, "rejected", admissionMessage, ToView(device, current));
        }

        var queued = current with
        {
            Status = DeviceStatus.Queued,
            RequestedMode = request.Mode,
            LastError = admissionMessage,
            UpdatedAt = DateTimeOffset.UtcNow
        };
        await SaveRuntimeAsync(queued, cancellationToken);
        await _audit.WriteAsync("device-start-queued", new
        {
            deviceId = device.Id,
            request.Mode,
            admission.AvailableBytes,
            admission.RequiredBytes,
            admission.CommitUsedBytes,
            admission.CommitLimitBytes,
            admission.RequiredCommitBytes,
            reason = admission.Reason
        }, cancellationToken);
        return new OperationResult(true, "queued", admissionMessage, ToView(device, queued));
    }

    // A null result requests the single cold retry after a persistent device fails to boot.
    private async Task<OperationResult?> LaunchAndBootAsync(
        DeviceDefinition device,
        DeviceRuntime starting,
        EmulatorMode mode,
        int port,
        string serial,
        bool forceColdBoot,
        CancellationToken cancellationToken)
    {
        var logDirectory = Path.Combine(_options.DataRoot, "logs", "emulators", device.Id);
        var timestamp = DateTimeOffset.UtcNow.ToString("yyyyMMdd-HHmmssfff");
        StartedProcess started;
        try
        {
            started = _processes.StartLongRunning(
                _toolchain.EmulatorPath,
                BuildEmulatorArguments(device, mode, port, forceColdBoot),
                _toolchain.EnvironmentVariables(),
                Path.Combine(logDirectory, $"{timestamp}.stdout.log"),
                Path.Combine(logDirectory, $"{timestamp}.stderr.log"),
                device.Id);
        }
        catch (Exception exception)
        {
            var failed = starting.WithoutProcess(DeviceStatus.Failed, exception.Message);
            await SaveRuntimeAsync(failed, CancellationToken.None);
            await _audit.WriteAsync("device-launch-failed", new { deviceId = device.Id, exception.Message }, CancellationToken.None);
            return new OperationResult(false, "failed", "Emulator process could not be launched.", ToView(device, failed));
        }

        starting = starting with
        {
            ProcessId = started.ProcessId,
            ProcessStartedAt = started.ProcessStartedAt,
            UpdatedAt = DateTimeOffset.UtcNow
        };
        DeviceRuntime running;
        try
        {
            await SaveRuntimeAsync(starting, cancellationToken);
            var boot = await WaitForBootAsync(serial, started.ProcessId, cancellationToken);
            if (!boot.Success)
            {
                var retryCold = device.Kind == DeviceKind.Persistent && !forceColdBoot && !device.PreferColdBoot;
                var ended = await EndBootAttemptAsync(starting,
                    retryCold ? DeviceStatus.Stopped : DeviceStatus.Failed,
                    retryCold ? $"Quick Boot failed; retrying this device with a cold boot: {boot.Message}" : boot.Message);
                await _audit.WriteAsync(retryCold ? "device-quick-boot-fallback" : "device-boot-failed",
                    new { deviceId = device.Id, serial, port, boot.Message }, CancellationToken.None);
                return retryCold ? null : new OperationResult(false, "failed", boot.Message, ToView(device, ended));
            }

            var identity = await _targets.VerifyAsync(device, starting, cancellationToken);
            if (!identity.Matches)
            {
                var message = $"Emulator identity check failed: {identity.Reason}";
                var failed = await EndBootAttemptAsync(starting, DeviceStatus.Failed, message);
                await _audit.WriteAsync("device-identity-failed",
                    new { deviceId = device.Id, serial, port, identity.Reason }, CancellationToken.None);
                return new OperationResult(false, "failed", message, ToView(device, failed));
            }

            if (mode == EmulatorMode.Gui)
            {
                var display = await PrepareGuiDisplayAsync(serial, cancellationToken);
                if (!display.Success)
                {
                    var failed = await EndBootAttemptAsync(starting, DeviceStatus.Failed, display.Message);
                    await _audit.WriteAsync("device-display-prepare-failed",
                        new { deviceId = device.Id, serial, port, display.Message }, CancellationToken.None);
                    return new OperationResult(false, "failed", display.Message, ToView(device, failed));
                }
            }

            running = starting with { Status = DeviceStatus.Running, UpdatedAt = DateTimeOffset.UtcNow };
            await SaveRuntimeAsync(running, cancellationToken);
        }
        catch (OperationCanceledException)
        {
            await EndBootAttemptAsync(starting, DeviceStatus.Failed, "Boot was cancelled or exceeded its caller deadline.");
            throw;
        }
        catch (Exception exception)
        {
            await EndBootAttemptAsync(starting, DeviceStatus.Failed, $"Boot failed unexpectedly: {exception.Message}");
            throw;
        }

        await _audit.WriteAsync("device-started", new
        {
            deviceId = device.Id,
            serial,
            port,
            processId = started.ProcessId,
            mode,
            device.Kind,
            forceColdBoot
        }, CancellationToken.None);
        return new OperationResult(true, "started", "Device boot completed.", ToView(device, running));
    }

    private async Task<DeviceRuntime> EndBootAttemptAsync(DeviceRuntime starting, DeviceStatus status, string reason)
    {
        if (_targets.IsExpectedHostProcess(starting))
        {
            _processes.KillProcessTree(starting.ProcessId!.Value);
            _processes.KillChildrenOf(starting.ProcessId!.Value);
        }
        _jobObjects.TerminateAndRemove(starting.DeviceId);
        var ended = starting.WithoutProcess(status, reason);
        await SaveRuntimeAsync(ended, CancellationToken.None);
        return ended;
    }

    public static IReadOnlyList<string> BuildEmulatorArguments(
        DeviceDefinition device,
        EmulatorMode mode,
        int port,
        bool forceColdBoot)
    {
        var arguments = new List<string>
        {
            "-avd", device.AvdName,
            "-port", port.ToString(System.Globalization.CultureInfo.InvariantCulture),
            "-memory", device.EffectiveMemoryMb.ToString(System.Globalization.CultureInfo.InvariantCulture),
            "-cores", "2",
            "-gpu", "auto",
            "-camera-back", "none",
            "-camera-front", "none",
            "-no-audio",
            "-no-boot-anim"
        };

        if (mode == EmulatorMode.Headless)
        {
            arguments.Add("-no-window");
        }

        if (device.Kind == DeviceKind.Disposable)
        {
            arguments.Add("-read-only");
            arguments.Add("-no-snapshot");
        }
        else if (forceColdBoot || device.PreferColdBoot)
        {
            arguments.Add("-no-snapshot-load");
        }

        return arguments;
    }

    private async Task<(bool Success, string Message)> WaitForBootAsync(
        string serial,
        int processId,
        CancellationToken cancellationToken)
    {
        var deadline = DateTimeOffset.UtcNow.AddSeconds(_options.BootTimeoutSeconds);
        while (DateTimeOffset.UtcNow < deadline)
        {
            cancellationToken.ThrowIfCancellationRequested();
            if (!_processes.IsProcessRunning(processId))
            {
                return (false, "Emulator process exited before Android completed booting.");
            }

            if (!TryComputeAttemptTimeout(deadline, out var attemptTimeout))
            {
                break;
            }

            var result = await _processes.RunAsync(
                _toolchain.AdbPath,
                AdbCommandFactory.ForSerial(serial, "shell", "getprop", "sys.boot_completed"),
                _toolchain.EnvironmentVariables(),
                attemptTimeout,
                cancellationToken);
            if (result.Success && string.Equals(result.StandardOutput.Trim(), "1", StringComparison.Ordinal))
            {
                if (!TryComputeAttemptTimeout(deadline, out var animTimeout))
                {
                    break;
                }

                var animation = await _processes.RunAsync(
                    _toolchain.AdbPath,
                    AdbCommandFactory.ForSerial(serial, "shell", "getprop", "init.svc.bootanim"),
                    _toolchain.EnvironmentVariables(),
                    animTimeout,
                    cancellationToken);
                if (animation.Success && string.Equals(animation.StandardOutput.Trim(), "stopped", StringComparison.Ordinal))
                {
                    return (true, "boot-complete");
                }
                // API 36 with -no-boot-anim can leave bootanim unset. Require
                // both sys.boot_completed and a resolvable HOME activity.
                if (animation.Success && string.IsNullOrWhiteSpace(animation.StandardOutput))
                {
                    if (!TryComputeAttemptTimeout(deadline, out var homeTimeout))
                    {
                        break;
                    }

                    var home = await _processes.RunAsync(
                        _toolchain.AdbPath,
                        AdbCommandFactory.ForSerial(serial, "shell", "cmd", "package", "resolve-activity",
                            "--brief", "-a", "android.intent.action.MAIN", "-c", "android.intent.category.HOME"),
                        _toolchain.EnvironmentVariables(), homeTimeout, cancellationToken);
                    if (home.Success && Regex.IsMatch(home.StandardOutput, @"[A-Za-z0-9_.]+/[A-Za-z0-9_.$]+"))
                    {
                        return (true, "boot-complete-without-animation");
                    }
                }
            }

            var delayRemaining = deadline - DateTimeOffset.UtcNow;
            if (delayRemaining <= TimeSpan.Zero)
            {
                break;
            }
            var delay = delayRemaining < TimeSpan.FromSeconds(2) ? delayRemaining : TimeSpan.FromSeconds(2);
            await Task.Delay(delay, cancellationToken);
        }

        return (false, $"Android boot timed out after {_options.BootTimeoutSeconds} seconds.");
    }

    private static bool TryComputeAttemptTimeout(DateTimeOffset deadline, out TimeSpan attemptTimeout)
    {
        var remaining = deadline - DateTimeOffset.UtcNow;
        if (remaining <= TimeSpan.Zero)
        {
            attemptTimeout = TimeSpan.Zero;
            return false;
        }

        attemptTimeout = remaining < TimeSpan.FromSeconds(5) ? remaining : TimeSpan.FromSeconds(5);
        return true;
    }

    private async Task<(bool Success, string Message)> PrepareGuiDisplayAsync(
        string serial,
        CancellationToken cancellationToken)
    {
        var commands = new[]
        {
            new[] { "shell", "input", "keyevent", "KEYCODE_WAKEUP" },
            new[] { "shell", "wm", "dismiss-keyguard" },
            new[] { "shell", "input", "keyevent", "KEYCODE_HOME" }
        };
        foreach (var command in commands)
        {
            var result = await _processes.RunAsync(
                _toolchain.AdbPath,
                AdbCommandFactory.ForSerial(serial, command),
                _toolchain.EnvironmentVariables(),
                TimeSpan.FromSeconds(10),
                cancellationToken);
            if (!result.Success)
            {
                return (false, $"Android display preparation failed: {SafeMessage(result.StandardError, result.StandardOutput)}");
            }
        }

        await Task.Delay(TimeSpan.FromSeconds(2), cancellationToken);
        return (true, "display-ready");
    }
}
