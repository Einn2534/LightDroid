using System.Text.RegularExpressions;

namespace LightDroid;

public sealed partial class DeviceManager
{
    public async Task<CreateDeviceResult> CreateAsync(
        CreateDeviceRequest request,
        CancellationToken cancellationToken)
    {
        if (request is null)
        {
            throw new LightDroidException("Device creation request body is required.");
        }

        _toolchain.RequireSdkReady();
        ValidateCreateRequest(request);

        await _admissionGate.WaitAsync(cancellationToken);
        try
        {
            var storage = _storageAdmission.Evaluate(_toolchain.InstanceRoot);
            if (!storage.Allowed)
            {
                await _audit.WriteAsync("device-create-rejected", new
                {
                    reason = storage.Reason,
                    storage.AvailableBytes,
                    storage.RequiredBytes
                }, cancellationToken);
                throw new LightDroidException(
                    storage.AvailableBytes is null
                        ? "保存先の空き容量を取得できないため、端末を作成できません。"
                        : "保存先の空き容量が10 GiB未満です。空きを確保してから端末を作成してください。",
                    StatusCodes.Status507InsufficientStorage);
            }
        }
        finally
        {
            _admissionGate.Release();
        }

        var id = Guid.NewGuid().ToString("N");
        var avdName = $"lightdroid-{id}";
        var avdPath = _toolchain.GetAvdPath(id);
        var avdIniPath = Path.Combine(_toolchain.AvdHome, $"{avdName}.ini");
        var memoryMb = request.MemoryMb ?? _options.DefaultDeviceMemoryMb;
        var groups = (request.Groups ?? [])
            .Where(item => item is not null)
            .Select(item => item.Trim())
            .Where(item => item.Length > 0)
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .Order(StringComparer.OrdinalIgnoreCase)
            .ToArray();
        var (agentToken, protectedAgentToken) = SecretProtector.CreateForDevice(id);

        Directory.CreateDirectory(_toolchain.AvdHome);
        Directory.CreateDirectory(_toolchain.InstanceRoot);

        var committed = false;
        try
        {
            var result = await _processes.RunAsync(
                "java.exe",
                BuildAvdManagerArguments(avdName, avdPath),
                _toolchain.EnvironmentVariables(),
                TimeSpan.FromMinutes(5),
                cancellationToken,
                "no" + Environment.NewLine);
            if (!result.Success)
            {
                await _audit.WriteAsync("device-create-failed", new
                {
                    deviceId = id,
                    result.ExitCode,
                    result.TimedOut,
                    result.StandardError
                }, CancellationToken.None);
                throw new LightDroidException(
                    $"AVD creation failed: {SafeMessage(result.StandardError, result.StandardOutput)}",
                    StatusCodes.Status502BadGateway);
            }

            try
            {
                await ConfigureAvdAsync(avdPath, request.Kind, memoryMb, cancellationToken);
            }
            catch (Exception exception) when (exception is IOException or UnauthorizedAccessException or InvalidDataException)
            {
                await _audit.WriteAsync("device-create-failed", new
                {
                    deviceId = id,
                    stage = "configure-avd",
                    exception.Message
                }, CancellationToken.None);
                throw new LightDroidException(
                    $"AVD profile configuration failed: {exception.Message}",
                    StatusCodes.Status502BadGateway);
            }

            var definition = new DeviceDefinition
            {
                Id = id,
                DisplayName = request.DisplayName.Trim(),
                AvdName = avdName,
                AvdPath = avdPath,
                Kind = request.Kind,
                MemoryMb = memoryMb,
                Groups = groups,
                ProtectedAgentToken = protectedAgentToken,
                CreatedAt = DateTimeOffset.UtcNow
            };
            var runtime = new DeviceRuntime { DeviceId = id, UpdatedAt = DateTimeOffset.UtcNow };
            await _store.UpdateAsync(state => state with
            {
                Devices = state.Devices.Append(definition).ToArray(),
                Runtimes = WithRuntime(state, runtime)
            }, cancellationToken);
            committed = true;

            await _audit.WriteAsync("device-created", new
            {
                deviceId = id,
                definition.DisplayName,
                definition.Kind,
                definition.MemoryMb,
                definition.EffectiveMemoryMb,
                definition.Groups,
                definition.AvdPath
            }, CancellationToken.None);

            return new CreateDeviceResult(ToView(definition, runtime), agentToken);
        }
        finally
        {
            if (!committed)
            {
                TryCleanupOrphanAvd(avdPath, avdIniPath);
            }
        }
    }

    private static void TryCleanupOrphanAvd(string avdPath, string avdIniPath)
    {
        try
        {
            if (File.Exists(avdIniPath))
            {
                File.Delete(avdIniPath);
            }
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine($"[DeviceManager] Failed to clean up orphan AVD ini '{avdIniPath}': {ex.Message}");
        }

        try
        {
            if (Directory.Exists(avdPath))
            {
                Directory.Delete(avdPath, recursive: true);
            }
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine($"[DeviceManager] Failed to clean up orphan AVD dir '{avdPath}': {ex.Message}");
        }
    }

    private IReadOnlyList<string> BuildAvdManagerArguments(string avdName, string avdPath)
    {
        ValidateToolIdentifier(_options.SystemImagePackage, nameof(_options.SystemImagePackage));
        ValidateToolIdentifier(_options.HardwareProfile, nameof(_options.HardwareProfile));
        return new[]
        {
            $"-Dcom.android.sdkmanager.toolsdir={Path.GetDirectoryName(Path.GetDirectoryName(_toolchain.AvdManagerPath))}",
            "-classpath", _toolchain.AvdManagerClassPath,
            "com.android.sdklib.tool.AvdManagerCli",
            "create", "avd",
            "--name", avdName,
            "--package", _options.SystemImagePackage,
            "--device", _options.HardwareProfile,
            "--path", avdPath,
            "--force"
        };
    }

    private static async Task ConfigureAvdAsync(
        string avdPath,
        DeviceKind kind,
        int memoryMb,
        CancellationToken cancellationToken)
    {
        var configPath = Path.Combine(avdPath, "config.ini");
        if (!File.Exists(configPath))
        {
            throw new InvalidDataException($"Official avdmanager did not create {configPath}.");
        }

        var settings = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var line in await File.ReadAllLinesAsync(configPath, cancellationToken))
        {
            var separator = line.IndexOf('=');
            if (separator > 0)
            {
                settings[line[..separator]] = line[(separator + 1)..];
            }
        }

        if (!settings.TryGetValue("tag.id", out var tag) ||
            !string.Equals(tag, "google_apis_playstore", StringComparison.OrdinalIgnoreCase))
        {
            throw new InvalidDataException("The created AVD is not backed by a Google Play system image.");
        }

        settings["PlayStore.enabled"] = "yes";
        settings["hw.cpu.ncore"] = "2";
        settings["hw.ramSize"] = Math.Max(memoryMb, 2560).ToString(System.Globalization.CultureInfo.InvariantCulture);
        settings["hw.lcd.width"] = kind == DeviceKind.Disposable ? "540" : "720";
        settings["hw.lcd.height"] = kind == DeviceKind.Disposable ? "960" : "1280";
        settings["hw.lcd.density"] = kind == DeviceKind.Disposable ? "240" : "320";
        settings["hw.keyboard"] = "yes";
        settings["hw.keyboard.lid"] = "no";
        settings["hw.camera.back"] = "none";
        settings["hw.camera.front"] = "none";
        settings["hw.audioInput"] = "no";
        settings["hw.audioOutput"] = "no";
        settings["hw.gpu.enabled"] = "yes";
        settings["hw.gpu.mode"] = "auto";
        settings["showDeviceFrame"] = "no";

        var temporaryPath = configPath + ".lightdroid.tmp";
        try
        {
            await File.WriteAllLinesAsync(
                temporaryPath,
                settings.OrderBy(item => item.Key, StringComparer.OrdinalIgnoreCase)
                    .Select(item => $"{item.Key}={item.Value}"),
                new System.Text.UTF8Encoding(encoderShouldEmitUTF8Identifier: false),
                cancellationToken);
            File.Move(temporaryPath, configPath, overwrite: true);
        }
        finally
        {
            try
            {
                if (File.Exists(temporaryPath))
                {
                    File.Delete(temporaryPath);
                }
            }
            catch
            {
            }
        }
    }

    private static void ValidateCreateRequest(CreateDeviceRequest request)
    {
        if (string.IsNullOrWhiteSpace(request.DisplayName) || request.DisplayName.Trim().Length > 80)
        {
            throw new LightDroidException("Display name must contain 1 to 80 characters.");
        }

        if (request.MemoryMb is < 1536 or > 8192)
        {
            throw new LightDroidException("Device memory must be between 1536 and 8192 MB.");
        }

        foreach (var group in request.Groups ?? [])
        {
            if (group is null || !GroupNameRegex().IsMatch(group.Trim()))
            {
                throw new LightDroidException("Group names may contain letters, numbers, spaces, underscore, dot, and hyphen only.");
            }
        }
    }

    private static void ValidateToolIdentifier(string value, string name)
    {
        if (!ToolIdentifierRegex().IsMatch(value))
        {
            throw new LightDroidException($"Configuration value {name} contains unsupported characters.");
        }
    }

    [GeneratedRegex("^[\\p{L}\\p{N} _.-]{1,64}$", RegexOptions.CultureInvariant)]
    private static partial Regex GroupNameRegex();

    [GeneratedRegex("^[A-Za-z0-9_.;-]+$", RegexOptions.CultureInvariant)]
    private static partial Regex ToolIdentifierRegex();
}
