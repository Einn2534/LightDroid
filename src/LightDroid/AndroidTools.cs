using Microsoft.Extensions.Options;
using System.Diagnostics;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;

namespace LightDroid;

public sealed class AndroidToolchain
{
    private readonly LightDroidOptions _options;
    private readonly Lazy<AccelerationProbe> _acceleration;
    private readonly Lazy<JavaProbe> _java;

    public AndroidToolchain(IOptions<LightDroidOptions> options)
    {
        _options = options.Value;
        _acceleration = new Lazy<AccelerationProbe>(ProbeAcceleration, LazyThreadSafetyMode.ExecutionAndPublication);
        _java = new Lazy<JavaProbe>(ProbeJava, LazyThreadSafetyMode.ExecutionAndPublication);
    }

    public string SdkRoot => Path.GetFullPath(_options.SdkRoot);
    public string AdbPath => Path.Combine(SdkRoot, "platform-tools", "adb.exe");
    public string EmulatorPath => Path.Combine(SdkRoot, "emulator", "emulator.exe");
    public string AvdManagerPath => Path.Combine(SdkRoot, "cmdline-tools", "latest", "bin", "avdmanager.bat");
    public string AvdManagerClassPath => Path.Combine(SdkRoot, "cmdline-tools", "latest", "lib", "avdmanager-classpath.jar");
    public string SystemImagePath
    {
        get
        {
            var parts = _options.SystemImagePackage.Split(';', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
            return parts.Length == 4
                ? Path.Combine(SdkRoot, parts[0], parts[1], parts[2], parts[3], "system.img")
                : Path.Combine(SdkRoot, "invalid-system-image-package");
        }
    }
    public string AvdHome => Path.Combine(_options.DataRoot, "avds");
    public string InstanceRoot => Path.Combine(_options.DataRoot, "instances");

    public ToolchainStatus GetStatus()
    {
        var required = new[] { AdbPath, EmulatorPath, AvdManagerPath, AvdManagerClassPath, SystemImagePath };
        var missing = required.Where(path => !File.Exists(path)).ToArray();
        var filesReady = missing.Length == 0;
        var java = filesReady ? _java.Value : new JavaProbe(false, null);
        var sdkReady = filesReady && java.Ready;
        var acceleration = sdkReady
            ? _acceleration.Value
            : new AccelerationProbe(false, null, null);
        var blockers = new List<string>();
        if (!filesReady)
        {
            blockers.Add($"Missing Android SDK files: {string.Join(", ", missing)}");
        }
        if (filesReady && !java.Ready)
        {
            blockers.Add(java.Message ?? "Java 17 or later is unavailable.");
        }
        if (sdkReady && !acceleration.Ready)
        {
            blockers.Add(acceleration.Message ?? "Android Emulator acceleration is unavailable.");
        }
        return new ToolchainStatus(
            sdkReady && acceleration.Ready,
            sdkReady,
            acceleration.Ready,
            SdkRoot,
            AdbPath,
            EmulatorPath,
            AvdManagerPath,
            missing,
            blockers,
            acceleration.Message,
            acceleration.ExitCode);
    }

    public IReadOnlyDictionary<string, string?> EnvironmentVariables() =>
        new Dictionary<string, string?>(StringComparer.OrdinalIgnoreCase)
        {
            ["ANDROID_SDK_ROOT"] = SdkRoot,
            ["ANDROID_HOME"] = SdkRoot,
            ["ANDROID_AVD_HOME"] = AvdHome
        };

    public void RequireReady()
    {
        var status = GetStatus();
        if (!status.Ready)
        {
            throw new LightDroidException(
                $"Android Emulator is not ready. {string.Join(" ", status.Blockers)}",
                StatusCodes.Status503ServiceUnavailable);
        }
    }

    public void RequireSdkReady()
    {
        var status = GetStatus();
        if (!status.SdkReady)
        {
            throw new LightDroidException(
                $"Android SDK is not ready. {string.Join(" ", status.Blockers)}",
                StatusCodes.Status503ServiceUnavailable);
        }
    }

    public string GetAvdPath(string deviceId) => Path.Combine(InstanceRoot, deviceId);

    private AccelerationProbe ProbeAcceleration()
    {
        try
        {
            var startInfo = new ProcessStartInfo(EmulatorPath)
            {
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true
            };
            startInfo.ArgumentList.Add("-accel-check");
            using var process = new Process { StartInfo = startInfo };
            process.Start();
            var stdout = process.StandardOutput.ReadToEndAsync();
            var stderr = process.StandardError.ReadToEndAsync();
            if (!process.WaitForExit(10_000))
            {
                process.Kill(entireProcessTree: true);
                process.WaitForExit();
                return new AccelerationProbe(false, "Official Android Emulator acceleration check timed out.", null);
            }

            Task.WaitAll(stdout, stderr);
            var message = string.Join(
                " ",
                new[] { stdout.Result, stderr.Result }
                    .Where(value => !string.IsNullOrWhiteSpace(value))
                    .Select(value => value.Replace('\r', ' ').Replace('\n', ' ').Trim()));
            return new AccelerationProbe(
                process.ExitCode == 0,
                string.IsNullOrWhiteSpace(message) ? null : message,
                process.ExitCode);
        }
        catch (Exception exception) when (exception is InvalidOperationException or System.ComponentModel.Win32Exception)
        {
            return new AccelerationProbe(false, $"Official Android Emulator acceleration check failed: {exception.Message}", null);
        }
    }

    private static JavaProbe ProbeJava()
    {
        try
        {
            var startInfo = new ProcessStartInfo("java.exe")
            {
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true
            };
            startInfo.ArgumentList.Add("-version");
            using var process = new Process { StartInfo = startInfo };
            process.Start();
            var stdout = process.StandardOutput.ReadToEndAsync();
            var stderr = process.StandardError.ReadToEndAsync();
            if (!process.WaitForExit(10_000))
            {
                process.Kill(entireProcessTree: true);
                process.WaitForExit();
                return new JavaProbe(false, "Java version check timed out.");
            }

            Task.WaitAll(stdout, stderr);
            var versionOutput = string.Join(" ", stdout.Result, stderr.Result);
            var match = System.Text.RegularExpressions.Regex.Match(versionOutput, "version\\s+\"(?<major>\\d+)", System.Text.RegularExpressions.RegexOptions.CultureInvariant);
            var ready = process.ExitCode == 0 && match.Success && int.Parse(match.Groups["major"].Value, System.Globalization.CultureInfo.InvariantCulture) >= 17;
            return new JavaProbe(ready, ready ? null : $"Java 17 or later is required. Observed: {versionOutput.Trim()}");
        }
        catch (Exception exception) when (exception is InvalidOperationException or System.ComponentModel.Win32Exception)
        {
            return new JavaProbe(false, $"Java 17 or later is required: {exception.Message}");
        }
    }

    private sealed record AccelerationProbe(bool Ready, string? Message, int? ExitCode);
    private sealed record JavaProbe(bool Ready, string? Message);
}

public static class AdbCommandFactory
{
    public static IReadOnlyList<string> ForSerial(string serial, params string[] command)
    {
        if (string.IsNullOrWhiteSpace(serial))
        {
            throw new ArgumentException("Every ADB command requires a target serial.", nameof(serial));
        }

        if (!serial.StartsWith("emulator-", StringComparison.Ordinal) ||
            !int.TryParse(serial["emulator-".Length..], out var port) ||
            port is < 5554 or > 5682 ||
            port % 2 != 0)
        {
            throw new ArgumentException("The target serial must be an allocated emulator serial.", nameof(serial));
        }

        return new[] { "-s", serial }.Concat(command).ToArray();
    }
}

public sealed class PortAllocator
{
    private readonly SemaphoreSlim _gate = new(1, 1);
    private readonly StateStore _store;

    public PortAllocator(StateStore store)
    {
        _store = store;
    }

    public async Task<int> AllocateAsync(CancellationToken cancellationToken)
    {
        await _gate.WaitAsync(cancellationToken);
        try
        {
            var state = await _store.ReadAsync(cancellationToken);
            var leased = state.Runtimes.Values
                .Where(item => item.ConsolePort.HasValue && item.Status != DeviceStatus.Stopped)
                .Select(item => item.ConsolePort!.Value)
                .ToHashSet();
            var listeners = IPGlobalProperties.GetIPGlobalProperties()
                .GetActiveTcpListeners()
                .Select(endpoint => endpoint.Port)
                .ToHashSet();

            for (var port = 5554; port <= 5682; port += 2)
            {
                if (leased.Contains(port) || listeners.Contains(port) || listeners.Contains(port + 1))
                {
                    continue;
                }

                if (CanBind(port) && CanBind(port + 1))
                {
                    return port;
                }
            }

            throw new LightDroidException("No free Android Emulator console/ADB port pair is available.", StatusCodes.Status503ServiceUnavailable);
        }
        finally
        {
            _gate.Release();
        }
    }

    private static bool CanBind(int port)
    {
        TcpListener? listener = null;
        try
        {
            listener = new TcpListener(IPAddress.Loopback, port);
            listener.Start();
            return true;
        }
        catch (SocketException)
        {
            return false;
        }
        finally
        {
            listener?.Stop();
        }
    }
}
