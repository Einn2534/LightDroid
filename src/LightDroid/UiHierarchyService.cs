using System.Collections.Concurrent;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Xml;
using System.Xml.Linq;

namespace LightDroid;

public sealed record UiBounds(int Left, int Top, int Right, int Bottom)
{
    public int CenterX => Left + (Right - Left) / 2;
    public int CenterY => Top + (Bottom - Top) / 2;
}
public sealed record UiElement(string NodeId, string? ParentId, string Text, string ResourceId, string ClassName,
    string PackageName, string ContentDescription, bool Clickable, bool Enabled, bool Scrollable, bool Password, UiBounds? Bounds);
public sealed record UiHierarchy(string DeviceId, string SnapshotId, DateTimeOffset CapturedAt, int Rotation,
    string Source, string? Limitation, IReadOnlyList<UiElement> Elements);
public sealed record UiTapRequest(string SnapshotId, string NodeId);

public sealed class UiHierarchyService(StateStore store, AndroidToolchain tools, ProcessRunner processes,
    AndroidTargetGuard guard, AutomationService automation)
{
    private readonly ConcurrentDictionary<string, SemaphoreSlim> _gates = new(StringComparer.OrdinalIgnoreCase);

    public async Task<UiHierarchy> CaptureAsync(string id, CancellationToken cancellationToken)
    {
        var canonicalId = await ResolveRegisteredDeviceIdAsync(id, cancellationToken);
        var gate = _gates.GetOrAdd(canonicalId, _ => new SemaphoreSlim(1, 1));
        await gate.WaitAsync(cancellationToken);
        try { return await CaptureCoreAsync(canonicalId, cancellationToken); }
        finally { gate.Release(); }
    }

    public async Task<AutomationResult> TapAsync(string id, UiTapRequest request, CancellationToken cancellationToken)
    {
        if (request is null || string.IsNullOrWhiteSpace(request.SnapshotId) || string.IsNullOrWhiteSpace(request.NodeId))
        {
            throw new LightDroidException("SnapshotId and NodeId are required.");
        }

        var canonicalId = await ResolveRegisteredDeviceIdAsync(id, cancellationToken);
        var gate = _gates.GetOrAdd(canonicalId, _ => new SemaphoreSlim(1, 1));
        await gate.WaitAsync(cancellationToken);
        try
        {
            // Re-read immediately before input. Never reuse coordinates from an old snapshot.
            var current = await CaptureCoreAsync(canonicalId, cancellationToken);
            var element = ResolveTap(current, request);
            var results = await automation.ExecuteAsync(new TargetSelector([canonicalId]), new AutomationAction
            {
                Kind = "tap", X = element.Bounds!.CenterX, Y = element.Bounds.CenterY
            }, cancellationToken);
            return results.Single();
        }
        finally { gate.Release(); }
    }

    private async Task<string> ResolveRegisteredDeviceIdAsync(string id, CancellationToken cancellationToken)
    {
        var state = await store.ReadAsync(cancellationToken);
        var device = state.Devices.SingleOrDefault(item => string.Equals(item.Id, id, StringComparison.OrdinalIgnoreCase));
        if (device is null)
        {
            throw new LightDroidException("Device not registered.", 404);
        }
        return device.Id;
    }

    public static UiElement ResolveTap(UiHierarchy current, UiTapRequest request)
    {
        if (current.SnapshotId != request.SnapshotId)
            throw new LightDroidException("UI changed. Capture a new hierarchy before tapping.", 409);
        var node = current.Elements.SingleOrDefault(item => item.NodeId == request.NodeId);
        if (node is null) throw new LightDroidException("UI element not found.", 404);
        if (!node.Enabled || !node.Clickable || node.Bounds is null ||
            node.Bounds.Right <= node.Bounds.Left || node.Bounds.Bottom <= node.Bounds.Top)
            throw new LightDroidException("UI element is not enabled/clickable or has no usable bounds.", 409);
        return node;
    }

    private async Task<UiHierarchy> CaptureCoreAsync(string id, CancellationToken cancellationToken)
    {
        tools.RequireSdkReady();
        var state = await store.ReadAsync(cancellationToken);
        var device = state.Devices.SingleOrDefault(item => string.Equals(item.Id, id, StringComparison.OrdinalIgnoreCase));
        if (device is null) throw new LightDroidException("Device not registered.", 404);
        if (!state.Runtimes.TryGetValue(device.Id, out var runtime) || runtime.Status != DeviceStatus.Running)
            throw new LightDroidException("Device is not running.", 409);
        var identity = await guard.VerifyAsync(device, runtime, cancellationToken);
        if (!identity.Matches) throw new LightDroidException(identity.Reason, 409);

        var remote = $"/data/local/tmp/lightdroid-ui-{Guid.NewGuid():N}.xml";
        try
        {
            var dump = await RunAsync(runtime, ["shell", "uiautomator", "dump", remote], cancellationToken);
            if (!dump.Success) throw new LightDroidException(
                dump.TimedOut ? "UI hierarchy capture timed out." : "Android could not capture the UI hierarchy.", dump.TimedOut ? 504 : 502);
            // Check identity again before reading from this serial.
            if (!(await guard.VerifyAsync(device, runtime, cancellationToken)).Matches)
                throw new LightDroidException("Device identity changed during UI capture.", 409);
            var xml = await RunAsync(runtime, ["exec-out", "cat", remote], cancellationToken);
            if (!xml.Success) throw new LightDroidException("UI hierarchy could not be read.", xml.TimedOut ? 504 : 502);
            try { return Parse(device.Id, xml.StandardOutput, $"{runtime.ProcessId}:{runtime.ProcessStartedAt:O}:{runtime.Serial}"); }
            catch (Exception ex) when (ex is XmlException or InvalidDataException or FormatException or OverflowException)
            { throw new LightDroidException("Android returned an invalid UI hierarchy.", 502); }
        }
        finally
        {
            // Delete only the generated temporary file, and only on the original device.
            try
            {
                using var cleanup = new CancellationTokenSource(TimeSpan.FromSeconds(8));
                if ((await guard.VerifyAsync(device, runtime, cleanup.Token)).Matches)
                    await RunAsync(runtime, ["shell", "rm", remote], cleanup.Token);
            }
            catch (Exception) { /* Device loss must not hide the original capture result. */ }
        }
    }

    private Task<ProcessResult> RunAsync(DeviceRuntime runtime, string[] arguments, CancellationToken token) =>
        processes.RunAsync(tools.AdbPath, AdbCommandFactory.ForSerial(runtime.Serial!, arguments),
            tools.EnvironmentVariables(), TimeSpan.FromSeconds(15), token);

    public static UiHierarchy Parse(string id, string xml, string runtimeIdentity = "")
    {
        using var reader = XmlReader.Create(new StringReader(xml), new XmlReaderSettings
        { DtdProcessing = DtdProcessing.Prohibit, XmlResolver = null, MaxCharactersInDocument = 4 * 1024 * 1024 });
        var doc = XDocument.Load(reader);
        if (doc.Root?.Name != "hierarchy") throw new InvalidDataException("Missing hierarchy root.");
        var elements = new List<UiElement>();
        var nodeIds = new Dictionary<XElement, string>();
        foreach (var node in doc.Root.Descendants("node"))
        {
            if (elements.Count >= 10000) throw new InvalidDataException("Too many UI nodes.");
            var nodeId = elements.Count.ToString(System.Globalization.CultureInfo.InvariantCulture);
            nodeIds[node] = nodeId;
            string Value(string name) => (string?)node.Attribute(name) ?? "";
            bool Flag(string name) => Value(name) == "true";
            var match = Regex.Match(Value("bounds"), @"^\[(\d+),(\d+)\]\[(\d+),(\d+)\]$");
            UiBounds? bounds = match.Success ? new(int.Parse(match.Groups[1].Value), int.Parse(match.Groups[2].Value),
                int.Parse(match.Groups[3].Value), int.Parse(match.Groups[4].Value)) : null;
            if (bounds is not null && (bounds.Right > 100000 || bounds.Bottom > 100000 || bounds.Left > bounds.Right || bounds.Top > bounds.Bottom))
                bounds = null;
            var secret = Flag("password");
            elements.Add(new(nodeId, node.Parent is not null && nodeIds.TryGetValue(node.Parent, out var parent) ? parent : null,
                secret ? "" : Value("text"), Value("resource-id"), Value("class"), Value("package"),
                secret ? "" : Value("content-desc"), Flag("clickable"), Flag("enabled"), Flag("scrollable"), secret, bounds));
        }
        var surface = elements.Any(item => item.ClassName is "android.view.SurfaceView" or "android.view.TextureView");
        var actionable = elements.Any(item => item.Clickable && item.Enabled);
        var limitation = surface && !actionable
            ? "custom-rendered-surface: Android exposes the game surface, but no clickable game buttons. This is not a complete game UI tree."
            : surface ? "contains-custom-rendered-surface: some visible controls may be absent from this hierarchy." : null;
        var hash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(id + "\n" + runtimeIdentity + "\n" + xml)));
        return new(id, hash, DateTimeOffset.UtcNow, (int?)doc.Root.Attribute("rotation") ?? 0,
            "android-uiautomator", limitation, elements);
    }
}
