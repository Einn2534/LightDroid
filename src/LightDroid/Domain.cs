using System.ComponentModel.DataAnnotations;
using System.Text.Json.Serialization;

namespace LightDroid;

public enum DeviceKind
{
    Persistent,
    Disposable
}

public enum EmulatorMode
{
    Gui,
    Headless
}

public enum DeviceStatus
{
    Stopped,
    Queued,
    Starting,
    Running,
    Stopping,
    Unhealthy,
    Recovering,
    Failed
}

public sealed record DeviceDefinition
{
    public required string Id { get; init; }
    public required string DisplayName { get; init; }
    public required string AvdName { get; init; }
    public required string AvdPath { get; init; }
    public required DeviceKind Kind { get; init; }
    public required int MemoryMb { get; init; }
    // The installed official API 35 Play image enforces a 2560 MiB guest floor.
    [JsonIgnore]
    public int EffectiveMemoryMb => Math.Max(MemoryMb, 2560);
    public required IReadOnlyList<string> Groups { get; init; }
    public required string ProtectedAgentToken { get; init; }
    public required DateTimeOffset CreatedAt { get; init; }
    public int? ExpectedApiLevel { get; init; }
    public bool PreferColdBoot { get; init; }
}

public sealed record DeviceRuntime
{
    public required string DeviceId { get; init; }
    public DeviceStatus Status { get; init; } = DeviceStatus.Stopped;
    public EmulatorMode? RequestedMode { get; init; }
    public string? Serial { get; init; }
    public int? ConsolePort { get; init; }
    public int? ProcessId { get; init; }
    public DateTimeOffset? ProcessStartedAt { get; init; }
    public DateTimeOffset? StartedAt { get; init; }
    public DateTimeOffset? UpdatedAt { get; init; }
    public string? LastError { get; init; }

    internal DeviceRuntime WithoutProcess(DeviceStatus status, string? lastError) => this with
    {
        Status = status,
        Serial = null,
        ConsolePort = null,
        ProcessId = null,
        ProcessStartedAt = null,
        StartedAt = null,
        LastError = lastError,
        UpdatedAt = DateTimeOffset.UtcNow
    };
}

public sealed record LightDroidState
{
    public const int CurrentSchemaVersion = 1;
    public int SchemaVersion { get; init; } = CurrentSchemaVersion;
    public IReadOnlyList<DeviceDefinition> Devices { get; init; } = [];
    public IReadOnlyDictionary<string, DeviceRuntime> Runtimes { get; init; } =
        new Dictionary<string, DeviceRuntime>(StringComparer.OrdinalIgnoreCase);
}

public sealed record CreateDeviceRequest(
    [property: Required, StringLength(80, MinimumLength = 1)] string DisplayName,
    DeviceKind Kind = DeviceKind.Persistent,
    int? MemoryMb = null,
    IReadOnlyList<string>? Groups = null);

public sealed record CreateDeviceResult(DeviceView Device, string AgentToken);

public sealed record StartDeviceRequest(EmulatorMode Mode = EmulatorMode.Gui, bool QueueIfInsufficientMemory = true);

public sealed record FleetStartRequest(
    TargetSelector Target,
    EmulatorMode Mode = EmulatorMode.Headless,
    bool QueueIfInsufficientMemory = true);

public sealed record FleetStopRequest(TargetSelector Target);

public sealed record DeviceView(
    string Id,
    string DisplayName,
    DeviceKind Kind,
    int MemoryMb,
    IReadOnlyList<string> Groups,
    DeviceStatus Status,
    EmulatorMode? RequestedMode,
    string? Serial,
    int? ConsolePort,
    int? ProcessId,
    DateTimeOffset? ProcessStartedAt,
    DateTimeOffset? StartedAt,
    string? LastError,
    int EffectiveMemoryMb);

public sealed record TargetSelector(IReadOnlyList<string>? DeviceIds = null, string? Group = null, bool All = false)
{
    internal IReadOnlyList<DeviceDefinition> Match(LightDroidState state)
    {
        var ids = (DeviceIds ?? [])
            .Where(id => !string.IsNullOrWhiteSpace(id))
            .Select(id => id.Trim())
            .ToHashSet(StringComparer.OrdinalIgnoreCase);
        var hasGroup = !string.IsNullOrWhiteSpace(Group);
        if ((All && hasGroup) || (ids.Count > 0 && (All || hasGroup)))
        {
            throw new LightDroidException("Use exactly one target selector: device IDs, group, or all.");
        }

        var devices = All ? state.Devices : hasGroup
            ? state.Devices.Where(device => device.Groups.Contains(Group!, StringComparer.OrdinalIgnoreCase))
            : state.Devices.Where(device => ids.Contains(device.Id));
        return devices.DistinctBy(device => device.Id, StringComparer.OrdinalIgnoreCase).ToArray();
    }

    internal IReadOnlyList<DeviceDefinition> RequireMatches(LightDroidState state)
    {
        var devices = Match(state);
        if (devices.Count == 0)
        {
            throw new LightDroidException("The target selector did not match any device.", StatusCodes.Status404NotFound);
        }
        return devices;
    }
}

public sealed record AutomationAction
{
    [Required]
    public required string Kind { get; init; }
    public int? X { get; init; }
    public int? Y { get; init; }
    public int? X2 { get; init; }
    public int? Y2 { get; init; }
    public int? DurationMs { get; init; }
    public string? Value { get; init; }
    public IReadOnlyList<string>? Arguments { get; init; }
    public int? TimeoutSeconds { get; init; }
}

public sealed record BatchAutomationRequest(TargetSelector Target, AutomationAction Action);

public sealed record OcrBatchRequest(TargetSelector Target, int TimeoutSeconds = 30);

public sealed record OcrResult(
    string DeviceId,
    string Outcome,
    long DurationMs,
    string? Language,
    string Text,
    string? Error);

public sealed record AutomationResult(
    string DeviceId,
    string? Serial,
    string Outcome,
    int ExitCode,
    long DurationMs,
    string StandardOutput,
    string StandardError);

public sealed record OperationResult(bool Success, string Outcome, string Message, DeviceView? Device = null);

public sealed record ToolchainStatus(
    bool Ready,
    bool SdkReady,
    bool AccelerationReady,
    string SdkRoot,
    string AdbPath,
    string EmulatorPath,
    string AvdManagerPath,
    IReadOnlyList<string> Missing,
    IReadOnlyList<string> Blockers,
    string? AccelerationMessage,
    int? AccelerationExitCode);

public sealed record HealthSnapshot(
    string Status,
    DateTimeOffset Timestamp,
    long WorkingSetBytes,
    ulong AvailablePhysicalBytes,
    int RunningDevices,
    int QueuedDevices,
    bool ToolchainReady,
    ulong CommitUsedBytes,
    ulong CommitLimitBytes,
    double? CommitUsedPercent,
    bool MemoryMetricsAvailable);

public sealed class LightDroidOptions
{
    public string SdkRoot { get; set; } = string.Empty;
    public string DataRoot { get; set; } = string.Empty;
    public string SystemImagePackage { get; set; } = "system-images;android-35;google_apis_playstore;x86_64";
    public string HardwareProfile { get; set; } = "pixel_6";
    [Range(2048, int.MaxValue)]
    public int MinimumHostReserveMb { get; set; } = 2048;
    [Range(0, int.MaxValue)]
    public int EmulatorOverheadMb { get; set; } = 768;
    [Range(2048, int.MaxValue)]
    public int MinimumCommitReserveMb { get; set; } = 2048;
    [Range(1536, 8192)]
    public int DefaultDeviceMemoryMb { get; set; } = 2048;
    [Range(1, 3600)]
    public int QueuePollSeconds { get; set; } = 5;
    [Range(10, 3600)]
    public int BootTimeoutSeconds { get; set; } = 360;
    [Range(1, 600)]
    public int CommandTimeoutSeconds { get; set; } = 30;
    [Range(10, 3600)]
    public int RecoveryDeadlineSeconds { get; set; } = 180;
    [Range(1, 32)]
    public int AutomationParallelism { get; set; } = 4;
    [Range(1, 8)]
    public int OcrWorkerCount { get; set; } = 2;
    [Range(1, 1024)]
    public int OcrQueueCapacity { get; set; } = 32;
    [Range(1, 120)]
    public int OcrTimeoutSeconds { get; set; } = 20;
    public bool RequireManagementAuth { get; set; }

    public void ApplyDefaults()
    {
        if (string.IsNullOrWhiteSpace(SdkRoot))
        {
            SdkRoot = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "LightDroid",
                "android-sdk");
        }

        if (string.IsNullOrWhiteSpace(DataRoot))
        {
            DataRoot = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "LightDroid",
                "data");
        }
    }
}
