using Microsoft.Extensions.Options;
using System.Diagnostics;
using System.Text.Json;
using System.Threading.Channels;

namespace LightDroid;

internal sealed record OcrWorkItem(
    string DeviceId,
    TimeSpan Timeout,
    CancellationToken CancellationToken,
    TaskCompletionSource<OcrResult> Completion);

public sealed class OcrQueue
{
    private readonly StateStore _store;
    private readonly Channel<OcrWorkItem> _channel;

    public OcrQueue(StateStore store, IOptions<LightDroidOptions> options)
    {
        _store = store;
        _channel = Channel.CreateBounded<OcrWorkItem>(new BoundedChannelOptions(Math.Max(1, options.Value.OcrQueueCapacity))
        {
            FullMode = BoundedChannelFullMode.Wait,
            SingleReader = false,
            SingleWriter = false,
            AllowSynchronousContinuations = false
        });
    }

    internal ChannelReader<OcrWorkItem> Reader => _channel.Reader;

    public async Task<IReadOnlyList<OcrResult>> RecognizeAsync(
        OcrBatchRequest request,
        CancellationToken cancellationToken)
    {
        var state = await _store.ReadAsync(cancellationToken);
        var targets = request.Target.RequireMatches(state);

        var timeout = TimeSpan.FromSeconds(Math.Clamp(request.TimeoutSeconds, 1, 120));
        var tasks = targets.Select(device => EnqueueAsync(device.Id, timeout, cancellationToken)).ToArray();
        return await Task.WhenAll(tasks);
    }

    private async Task<OcrResult> EnqueueAsync(
        string deviceId,
        TimeSpan timeout,
        CancellationToken cancellationToken)
    {
        var completion = new TaskCompletionSource<OcrResult>(TaskCreationOptions.RunContinuationsAsynchronously);
        using var deadline = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        deadline.CancelAfter(timeout);
        var item = new OcrWorkItem(deviceId, timeout, deadline.Token, completion);
        if (!_channel.Writer.TryWrite(item))
        {
            return new OcrResult(deviceId, "failure", 0, null, string.Empty, "OCR queue is full.");
        }

        try
        {
            return await completion.Task.WaitAsync(deadline.Token);
        }
        catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            return new OcrResult(deviceId, "timeout", (long)timeout.TotalMilliseconds, null, string.Empty, "OCR request timed out.");
        }
    }
}

public sealed class OcrWorker : BackgroundService
{
    private readonly OcrQueue _queue;
    private readonly AutomationService _automation;
    private readonly ProcessRunner _processes;
    private readonly JsonlAuditLog _audit;
    private readonly LightDroidOptions _options;
    private readonly string _scriptPath;

    public OcrWorker(
        OcrQueue queue,
        AutomationService automation,
        ProcessRunner processes,
        JsonlAuditLog audit,
        IOptions<LightDroidOptions> options)
    {
        _queue = queue;
        _automation = automation;
        _processes = processes;
        _audit = audit;
        _options = options.Value;
        _scriptPath = Path.Combine(AppContext.BaseDirectory, "tools", "Invoke-WindowsOcr.ps1");
    }

    protected override Task ExecuteAsync(CancellationToken stoppingToken)
    {
        var workerCount = Math.Clamp(_options.OcrWorkerCount, 1, 8);
        return Task.WhenAll(Enumerable.Range(0, workerCount).Select(_ => ConsumeAsync(stoppingToken)));
    }

    private async Task ConsumeAsync(CancellationToken stoppingToken)
    {
        await foreach (var item in _queue.Reader.ReadAllAsync(stoppingToken))
        {
            if (item.CancellationToken.IsCancellationRequested)
            {
                item.Completion.TrySetResult(new OcrResult(item.DeviceId, "timeout", 0, null, string.Empty, "OCR request expired in queue."));
                continue;
            }

            var result = await ExecuteOneAsync(item, stoppingToken);
            item.Completion.TrySetResult(result);
        }
    }

    private async Task<OcrResult> ExecuteOneAsync(OcrWorkItem item, CancellationToken stoppingToken)
    {
        var started = Stopwatch.GetTimestamp();
        var jobRoot = Path.Combine(_options.DataRoot, "ocr", "jobs");
        Directory.CreateDirectory(jobRoot);
        var imagePath = Path.Combine(jobRoot, $"{item.DeviceId}-{Guid.NewGuid():N}.png");
        using var linked = CancellationTokenSource.CreateLinkedTokenSource(stoppingToken, item.CancellationToken);
        try
        {
            if (!File.Exists(_scriptPath))
            {
                return Result("failure", null, string.Empty, "Windows OCR script is missing.");
            }

            var screenshot = await _automation.CaptureScreenshotAsync(item.DeviceId, linked.Token);
            if (screenshot is null)
            {
                return Result("failure", null, string.Empty, "Device is not running or screenshot capture failed.");
            }
            await File.WriteAllBytesAsync(imagePath, screenshot, linked.Token);
            var process = await _processes.RunAsync(
                "powershell.exe",
                ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", _scriptPath, "-ImagePath", imagePath],
                null,
                item.Timeout,
                linked.Token);
            if (process.TimedOut)
            {
                return Result("timeout", null, string.Empty, "Windows OCR process timed out.");
            }
            if (!process.Success)
            {
                return Result("failure", null, string.Empty, SafeError(process.StandardError));
            }

            var payload = JsonSerializer.Deserialize<OcrPayload>(process.StandardOutput, new JsonSerializerOptions(JsonSerializerDefaults.Web));
            if (payload is null)
            {
                return Result("failure", null, string.Empty, "Windows OCR returned an invalid response.");
            }
            return Result("success", payload.Language, payload.Text ?? string.Empty, null);
        }
        catch (OperationCanceledException)
        {
            return Result("timeout", null, string.Empty, "OCR request was cancelled or timed out.");
        }
        catch (Exception exception)
        {
            return Result("failure", null, string.Empty, SafeError(exception.Message));
        }
        finally
        {
            if (File.Exists(imagePath))
            {
                File.Delete(imagePath);
            }
        }

        OcrResult Result(string outcome, string? language, string text, string? error)
        {
            var result = new OcrResult(
                item.DeviceId,
                outcome,
                (long)Stopwatch.GetElapsedTime(started).TotalMilliseconds,
                language,
                text,
                error);
            _ = _audit.WriteAsync("ocr-device-completed", new
            {
                deviceId = item.DeviceId,
                outcome,
                result.DurationMs,
                language,
                characterCount = text.Length,
                error
            }, CancellationToken.None);
            return result;
        }
    }

    private static string SafeError(string value)
    {
        var normalized = value.Replace('\r', ' ').Replace('\n', ' ').Trim();
        return normalized.Length <= 500 ? normalized : normalized[..500];
    }

    private sealed record OcrPayload(string? Language, string? Text);
}
