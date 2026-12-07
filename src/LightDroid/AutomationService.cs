using Microsoft.Extensions.Options;
using System.Diagnostics;
using System.Text.RegularExpressions;

namespace LightDroid;

public sealed partial class AutomationService
{
    private readonly StateStore _store;
    private readonly AndroidToolchain _toolchain;
    private readonly ProcessRunner _processes;
    private readonly AndroidTargetGuard _targets;
    private readonly JsonlAuditLog _audit;
    private readonly LightDroidOptions _options;

    public AutomationService(
        StateStore store,
        AndroidToolchain toolchain,
        ProcessRunner processes,
        AndroidTargetGuard targets,
        JsonlAuditLog audit,
        IOptions<LightDroidOptions> options)
    {
        _store = store;
        _toolchain = toolchain;
        _processes = processes;
        _targets = targets;
        _audit = audit;
        _options = options.Value;
    }

    public async Task<IReadOnlyList<AutomationResult>> ExecuteAsync(
        TargetSelector selector,
        AutomationAction action,
        CancellationToken cancellationToken)
    {
        if (selector is null)
        {
            throw new LightDroidException("Target selector is required.");
        }
        if (action is null)
        {
            throw new LightDroidException("Automation action is required.");
        }

        // A running instance may remain controllable even if a later host
        // acceleration probe fails; automation only requires the SDK tools.
        _toolchain.RequireSdkReady();
        var state = await _store.ReadAsync(cancellationToken);
        var targets = selector.RequireMatches(state);

        var command = BuildActionCommand(action);
        var actionKind = action.Kind ?? string.Empty;
        if (string.Equals(actionKind.Trim(), "install", StringComparison.OrdinalIgnoreCase) && command.Count >= 3)
        {
            ValidateInstallPathWithinDataRoot(command[2], _options.DataRoot);
        }

        var timeout = TimeSpan.FromSeconds(Math.Clamp(action.TimeoutSeconds ?? _options.CommandTimeoutSeconds, 1, 300));
        using var concurrency = new SemaphoreSlim(Math.Max(1, _options.AutomationParallelism));
        var tasks = targets.Select(async device =>
        {
            await concurrency.WaitAsync(cancellationToken);
            try
            {
                return await ExecuteOneAsync(device, command, actionKind, timeout, cancellationToken);
            }
            finally
            {
                concurrency.Release();
            }
        });
        var results = await Task.WhenAll(tasks);
        await _audit.WriteAsync("automation-batch-completed", new
        {
            targetType = selector.All ? "all" : selector.Group is not null ? "group" : "devices",
            selector.Group,
            targetCount = targets.Count,
            action = actionKind,
            successCount = results.Count(item => item.Outcome == "success"),
            failureCount = results.Count(item => item.Outcome == "failure"),
            timeoutCount = results.Count(item => item.Outcome == "timeout")
        }, cancellationToken);
        return results;
    }

    public async Task<byte[]?> CaptureScreenshotAsync(string deviceId, CancellationToken cancellationToken)
    {
        _toolchain.RequireSdkReady();
        var state = await _store.ReadAsync(cancellationToken);
        var device = state.Devices.FirstOrDefault(item =>
            string.Equals(item.Id, deviceId, StringComparison.OrdinalIgnoreCase));
        if (device is null ||
            !state.Runtimes.TryGetValue(device.Id, out var runtime) ||
            runtime.Status != DeviceStatus.Running ||
            string.IsNullOrWhiteSpace(runtime.Serial))
        {
            return null;
        }

        if (!(await _targets.VerifyAsync(device, runtime, cancellationToken)).Matches)
        {
            return null;
        }

        return await _processes.RunBinaryAsync(
            _toolchain.AdbPath,
            AdbCommandFactory.ForSerial(runtime.Serial, "exec-out", "screencap", "-p"),
            _toolchain.EnvironmentVariables(),
            TimeSpan.FromSeconds(10),
            cancellationToken);
    }

    public static IReadOnlyList<DeviceDefinition> ResolveTargets(LightDroidState state, TargetSelector selector) =>
        selector.Match(state);

    public static IReadOnlyList<string> BuildActionCommand(AutomationAction action)
    {
        if (action is null)
        {
            throw new LightDroidException("Automation action is required.");
        }

        var kind = (action.Kind ?? string.Empty).Trim().ToLowerInvariant();
        switch (kind)
        {
            case "tap" when action.X.HasValue && action.Y.HasValue:
                return ["shell", "input", "tap", Coordinate(action.X.Value), Coordinate(action.Y.Value)];
            case "swipe" when action.X.HasValue && action.Y.HasValue && action.X2.HasValue && action.Y2.HasValue:
                return
                [
                    "shell", "input", "swipe",
                    Coordinate(action.X.Value), Coordinate(action.Y.Value),
                    Coordinate(action.X2.Value), Coordinate(action.Y2.Value),
                    Math.Clamp(action.DurationMs ?? 300, 1, 10_000).ToString(System.Globalization.CultureInfo.InvariantCulture)
                ];
            case "keyevent" when !string.IsNullOrWhiteSpace(action.Value):
                var key = action.Value.Trim().ToUpperInvariant();
                if (!KeyEventRegex().IsMatch(key))
                {
                    throw new LightDroidException("Key event must be a numeric code or KEYCODE_* name.");
                }
                return ["shell", "input", "keyevent", key];
            case "text" when action.Value is not null:
                if (action.Value.Length > 512 || !InputTextRegex().IsMatch(action.Value))
                {
                    throw new LightDroidException("Text input contains unsupported characters or is longer than 512 characters.");
                }
                return ["shell", "input", "text", action.Value.Replace(" ", "%s", StringComparison.Ordinal)];
            case "shell" when action.Arguments is { Count: > 0 }:
                if (action.Arguments.Count > 32 ||
                    action.Arguments[0] is null ||
                    !AllowedShellCommands.Contains(action.Arguments[0], StringComparer.Ordinal) ||
                    action.Arguments.Any(item => item is null || !ShellArgumentRegex().IsMatch(item)))
                {
                    throw new LightDroidException("Shell action is limited to allowlisted Android commands and safe argument sizes.");
                }
                return new[] { "shell" }.Concat(action.Arguments).ToArray();
            case "install" when !string.IsNullOrWhiteSpace(action.Value):
                if (action.Value.StartsWith(@"\\", StringComparison.Ordinal) ||
                    action.Value.StartsWith("//", StringComparison.Ordinal) ||
                    !Path.IsPathFullyQualified(action.Value))
                {
                    throw new LightDroidException("Install action requires a local absolute APK path (UNC paths are prohibited).");
                }

                string apkPath;
                try
                {
                    apkPath = Path.GetFullPath(action.Value);
                    if (Uri.TryCreate(apkPath, UriKind.Absolute, out var uri) && uri.IsUnc)
                    {
                        throw new LightDroidException("Install action does not allow UNC paths.");
                    }
                }
                catch (LightDroidException)
                {
                    throw;
                }
                catch (Exception ex) when (ex is ArgumentException or NotSupportedException or PathTooLongException)
                {
                    throw new LightDroidException("Install action APK path is invalid.");
                }

                if (!string.Equals(Path.GetExtension(apkPath), ".apk", StringComparison.OrdinalIgnoreCase) ||
                    !File.Exists(apkPath))
                {
                    throw new LightDroidException("Install action requires an existing local absolute APK path.");
                }
                return ["install", "-r", apkPath];
            default:
                throw new LightDroidException("Supported actions are tap, swipe, keyevent, text, install, and allowlisted shell with their required fields.");
        }
    }

    private static void ValidateInstallPathWithinDataRoot(string apkPath, string dataRoot)
    {
        if (string.IsNullOrWhiteSpace(dataRoot))
        {
            return;
        }

        var allowedRoot = Path.GetFullPath(dataRoot)
            .TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar) + Path.DirectorySeparatorChar;
        if (!apkPath.StartsWith(allowedRoot, StringComparison.OrdinalIgnoreCase))
        {
            throw new LightDroidException("Install action APK path must reside within the LightDroid DataRoot directory.");
        }
    }

    private static readonly string[] AllowedShellCommands =
        ["am", "cmd", "content", "dumpsys", "getprop", "input", "pm", "screenrecord", "settings", "sleep"];

    private async Task<AutomationResult> ExecuteOneAsync(
        DeviceDefinition device,
        IReadOnlyList<string> command,
        string actionKind,
        TimeSpan timeout,
        CancellationToken cancellationToken)
    {
        // Re-read current state after acquiring concurrency slot to avoid stale runtime TOCTOU.
        var state = await _store.ReadAsync(cancellationToken);
        if (!state.Runtimes.TryGetValue(device.Id, out var runtime) ||
            runtime.Status != DeviceStatus.Running ||
            string.IsNullOrWhiteSpace(runtime.Serial))
        {
            return new AutomationResult(device.Id, runtime?.Serial, "failure", -1, 0, string.Empty, "Device is not running.");
        }

        var identity = await _targets.VerifyAsync(device, runtime, cancellationToken);
        if (!identity.Matches)
        {
            await _audit.WriteAsync("automation-target-rejected", new
            {
                deviceId = device.Id,
                serial = runtime.Serial,
                reason = identity.Reason
            }, cancellationToken);
            return new AutomationResult(
                device.Id,
                runtime.Serial,
                "failure",
                -1,
                0,
                string.Empty,
                $"Target identity check failed: {identity.Reason}");
        }

        var started = Stopwatch.GetTimestamp();
        var process = await _processes.RunAsync(
            _toolchain.AdbPath,
            AdbCommandFactory.ForSerial(runtime.Serial, command.ToArray()),
            _toolchain.EnvironmentVariables(),
            timeout,
            cancellationToken);
        var outcome = process.TimedOut ? "timeout" : process.Success ? "success" : "failure";
        await _audit.WriteAsync("automation-device-completed", new
        {
            deviceId = device.Id,
            serial = runtime.Serial,
            action = actionKind,
            outcome,
            process.ExitCode,
            durationMs = (long)process.Duration.TotalMilliseconds
        }, cancellationToken);
        return new AutomationResult(
            device.Id,
            runtime.Serial,
            outcome,
            process.ExitCode,
            (long)Stopwatch.GetElapsedTime(started).TotalMilliseconds,
            process.StandardOutput,
            process.StandardError);
    }

    private static string Coordinate(int value)
    {
        if (value is < 0 or > 100_000)
        {
            throw new LightDroidException("Coordinates must be between 0 and 100000.");
        }
        return value.ToString(System.Globalization.CultureInfo.InvariantCulture);
    }

    [GeneratedRegex("^(?:KEYCODE_[A-Z0-9_]+|[0-9]{1,4})$", RegexOptions.CultureInvariant)]
    private static partial Regex KeyEventRegex();

    [GeneratedRegex("^[A-Za-z0-9 _.,@:+-]*$", RegexOptions.CultureInvariant)]
    private static partial Regex InputTextRegex();

    [GeneratedRegex("^[A-Za-z0-9_./:=,@+-]{1,512}$", RegexOptions.CultureInvariant)]
    private static partial Regex ShellArgumentRegex();
}
