using System.Text.RegularExpressions;

namespace LightDroid;

public sealed record TargetIdentityResult(bool Matches, string Reason);

/// <summary>
/// Binds a persisted device record to the live official-emulator instance before
/// any mutable ADB operation. A serial alone is not sufficient because console
/// ports can be reused after a manager or emulator crash.
/// </summary>
public sealed class AndroidTargetGuard
{
    private readonly AndroidToolchain _toolchain;
    private readonly ProcessRunner _processes;

    public AndroidTargetGuard(AndroidToolchain toolchain, ProcessRunner processes)
    {
        _toolchain = toolchain;
        _processes = processes;
    }

    public async Task<TargetIdentityResult> VerifyAsync(
        DeviceDefinition device,
        DeviceRuntime runtime,
        CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(runtime.Serial) || !runtime.ConsolePort.HasValue)
        {
            return new TargetIdentityResult(false, "The device has no active serial and console port binding.");
        }

        var expectedSerial = $"emulator-{runtime.ConsolePort.Value}";
        if (!string.Equals(runtime.Serial, expectedSerial, StringComparison.Ordinal))
        {
            return new TargetIdentityResult(false, "The persisted serial and console port do not match.");
        }

        if (!IsExpectedHostProcess(runtime))
        {
            return new TargetIdentityResult(false, "The registered emulator host process identity does not match.");
        }

        ProcessResult result;
        try
        {
            result = await _processes.RunAsync(
                _toolchain.AdbPath,
                AdbCommandFactory.ForSerial(runtime.Serial, "emu", "avd", "name"),
                _toolchain.EnvironmentVariables(),
                TimeSpan.FromSeconds(5),
                cancellationToken);
        }
        catch (ArgumentException exception)
        {
            return new TargetIdentityResult(false, exception.Message);
        }

        if (!result.Success)
        {
            return new TargetIdentityResult(false, result.TimedOut
                ? "AVD identity query timed out."
                : "AVD identity query failed.");
        }

        var names = Regex.Split(result.StandardOutput, "\\r?\\n")
            .Select(line => line.Trim())
            .Where(line => line.Length > 0 && !string.Equals(line, "OK", StringComparison.OrdinalIgnoreCase))
            .ToArray();
        if (names.Length == 1 && string.Equals(names[0], device.AvdName, StringComparison.Ordinal) && device.ExpectedApiLevel.HasValue)
        {
            var api = await _processes.RunAsync(_toolchain.AdbPath,
                AdbCommandFactory.ForSerial(runtime.Serial, "shell", "getprop", "ro.build.version.sdk"),
                _toolchain.EnvironmentVariables(), TimeSpan.FromSeconds(5), cancellationToken);
            if (!api.Success || api.StandardOutput.Trim() != device.ExpectedApiLevel.Value.ToString(System.Globalization.CultureInfo.InvariantCulture))
                return new TargetIdentityResult(false, "Android API level does not match the registered device profile.");
        }
        return names.Length == 1 && string.Equals(names[0], device.AvdName, StringComparison.Ordinal)
            ? new TargetIdentityResult(true, "matched")
            : new TargetIdentityResult(false, "The live AVD name does not match the registered device.");
    }

    public bool IsExpectedHostProcess(DeviceRuntime runtime) =>
        runtime.ProcessId.HasValue &&
        runtime.ProcessStartedAt.HasValue &&
        _processes.IsExpectedProcess(runtime.ProcessId.Value, _toolchain.EmulatorPath, runtime.ProcessStartedAt.Value);
}
