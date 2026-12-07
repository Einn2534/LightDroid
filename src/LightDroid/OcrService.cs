using Microsoft.Extensions.Options;
using System.Diagnostics;
using System.Text.Json;
using System.Threading.Channels;

namespace LightDroid;

internal sealed record OcrWorkItem(
    string DeviceId,
    DateTimeOffset DeadlineUtc,
    CancellationToken RequestAborted,
    TaskCompletionSource<OcrResult> Completion);

public sealed class OcrQueue
{
    private readonly StateStore _store;
    private readonly LightDroidOptions _options;
    private readonly Channel<OcrWorkItem> _channel;

    public OcrQueue(StateStore store, IOptions<LightDroidOptions> options)
    {
        _store = store;
        _options = options.Value;
        _channel = Channel.CreateBounded<OcrWorkItem>(new BoundedChannelOptions(Math.Max(1, _options.OcrQueueCapacity))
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
        if (request?.Target is null)
        {
            throw new LightDroidException("OCR target selector is required.");
        }

        var state = await _store.ReadAsync(cancellationToken);
        var targets = request.Target.RequireMatches(state);

        var timeoutSeconds = request.TimeoutSeconds > 0 ? request.TimeoutSeconds : _options.OcrTimeoutSeconds;
        var timeout = TimeSpan.FromSeconds(Math.Clamp(timeoutSeconds, 1, 120));
        var tasks = targets.Select(device => EnqueueAsync(device.Id, timeout, cancellationToken)).ToArray();
        return await Task.WhenAll(tasks);
    }

    private async Task<OcrResult> EnqueueAsync(
        string deviceId,
        TimeSpan timeout,
        CancellationToken cancellationToken)
    {
        var completion = new TaskCompletionSource<OcrResult>(TaskCreationOptions.RunContinuationsAsynchronously);
        var deadlineUtc = DateTimeOffset.UtcNow.Add(timeout);
        var item = new OcrWorkItem(deviceId, deadlineUtc, cancellationToken, completion);
        if (!_channel.Writer.TryWrite(item))
        {
            return new OcrResult(deviceId, "failure", 0, null, string.Empty, "OCR queue is full.");
        }

        using var callerWaitCts = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        callerWaitCts.CancelAfter(timeout);
        try
        {
            return await completion.Task.WaitAsync(callerWaitCts.Token);
        }
        catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            return new OcrResult(deviceId, "timeout", (long)timeout.TotalMilliseconds, null, string.Empty, "OCR request timed out.");
        }
    }
}

public sealed class OcrWorker : BackgroundService
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    private readonly OcrQueue _queue;
    private readonly AutomationService _automation;
    private readonly ProcessRunner _processes;
    private readonly JsonlAuditLog _audit;
    private readonly LightDroidOptions _options;
    private readonly ILogger<OcrWorker> _logger;
    private readonly string _scriptPath;

    public OcrWorker(
        OcrQueue queue,
        AutomationService automation,
        ProcessRunner processes,
        JsonlAuditLog audit,
        IOptions<LightDroidOptions> options,
        ILogger<OcrWorker> logger)
    {
        _queue = queue;
        _automation = automation;
        _processes = processes;
        _audit = audit;
        _options = options.Value;
        _logger = logger;
        _scriptPath = Path.Combine(AppContext.BaseDirectory, "tools", "Invoke-WindowsOcr.ps1");
    }

    protected override Task ExecuteAsync(CancellationToken stoppingToken)
    {
        var workerCount = Math.Clamp(_options.OcrWorkerCount, 1, 8);
        return Task.WhenAll(Enumerable.Range(0, workerCount).Select(_ => ConsumeAsync(stoppingToken)));
    }

    private async Task ConsumeAsync(CancellationToken stoppingToken)
    {
        try
        {
            await foreach (var item in _queue.Reader.ReadAllAsync(stoppingToken))
            {
                try
                {
                    if (item.RequestAborted.IsCancellationRequested || DateTimeOffset.UtcNow >= item.DeadlineUtc)
                    {
                        item.Completion.TrySetResult(new OcrResult(item.DeviceId, "timeout", 0, null, string.Empty, "OCR request expired in queue."));
                        continue;
                    }

                    var result = await ExecuteOneAsync(item, stoppingToken);
                    item.Completion.TrySetResult(result);
                }
                catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
                {
                    item.Completion.TrySetResult(new OcrResult(item.DeviceId, "timeout", 0, null, string.Empty, "OCR service is stopping."));
                    break;
                }
                catch (Exception ex)
                {
                    _logger.LogError(ex, "Unhandled error in OcrWorker for device {DeviceId}.", item.DeviceId);
                    item.Completion.TrySetResult(new OcrResult(item.DeviceId, "failure", 0, null, string.Empty, SafeError(ex.Message)));
                }
            }
        }
        catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
        {
        }
    }

    private async Task<OcrResult> ExecuteOneAsync(OcrWorkItem item, CancellationToken stoppingToken)
    {
        var started = Stopwatch.GetTimestamp();
        string? imagePath = null;
        OcrResult result;
        try
        {
            var remaining = item.DeadlineUtc - DateTimeOffset.UtcNow;
            if (remaining <= TimeSpan.Zero)
            {
                result = MakeResult("timeout", null, string.Empty, "OCR request expired before execution.");
            }
            else if (!File.Exists(_scriptPath))
            {
                result = MakeResult("failure", null, string.Empty, "Windows OCR script is missing.");
            }
            else
            {
                var jobRoot = Path.Combine(_options.DataRoot, "ocr", "jobs");
                Directory.CreateDirectory(jobRoot);
                imagePath = Path.Combine(jobRoot, $"{item.DeviceId}-{Guid.NewGuid():N}.png");

                using var linked = CancellationTokenSource.CreateLinkedTokenSource(stoppingToken, item.RequestAborted);
                linked.CancelAfter(remaining);

                var screenshot = await _automation.CaptureScreenshotAsync(item.DeviceId, linked.Token);
                if (screenshot is null)
                {
                    result = MakeResult("failure", null, string.Empty, "Device is not running or screenshot capture failed.");
                }
                else
                {
                    await File.WriteAllBytesAsync(imagePath, screenshot, linked.Token);
                    var processRemaining = item.DeadlineUtc - DateTimeOffset.UtcNow;
                    if (processRemaining <= TimeSpan.Zero)
                    {
                        result = MakeResult("timeout", null, string.Empty, "OCR request timed out before Windows OCR started.");
                    }
                    else
                    {
                        var process = await _processes.RunAsync(
                            "powershell.exe",
                            ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-File", _scriptPath, "-ImagePath", imagePath],
                            null,
                            processRemaining,
                            linked.Token);
                        if (process.TimedOut)
                        {
                            result = MakeResult("timeout", null, string.Empty, "Windows OCR process timed out.");
                        }
                        else if (!process.Success)
                        {
                            var detail = string.IsNullOrWhiteSpace(process.StandardError) ? process.StandardOutput : process.StandardError;
                            result = MakeResult("failure", null, string.Empty, SafeError(detail));
                        }
                        else
                        {
                            var payload = JsonSerializer.Deserialize<OcrPayload>(process.StandardOutput, JsonOptions);
                            result = payload is null
                                ? MakeResult("failure", null, string.Empty, "Windows OCR returned an invalid response.")
                                : MakeResult("success", payload.Language, payload.Text ?? string.Empty, null);
                        }
                    }
                }
            }
        }
        catch (OperationCanceledException)
        {
            result = MakeResult("timeout", null, string.Empty, "OCR request was cancelled or timed out.");
        }
        catch (Exception exception)
        {
            result = MakeResult("failure", null, string.Empty, SafeError(exception.Message));
        }
        finally
        {
            if (imagePath is not null)
            {
                try
                {
                    if (File.Exists(imagePath))
                    {
                        File.Delete(imagePath);
                    }
                }
                catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
                {
                    _logger.LogWarning(ex, "Could not delete temporary OCR image '{ImagePath}'.", imagePath);
                }
            }
        }

        await _audit.WriteAsync("ocr-device-completed", new
        {
            deviceId = item.DeviceId,
            result.Outcome,
            result.DurationMs,
            result.Language,
            characterCount = result.Text.Length,
            result.Error
        }, CancellationToken.None);
        return result;

        OcrResult MakeResult(string outcome, string? language, string text, string? error) =>
            new(
                item.DeviceId,
                outcome,
                (long)Stopwatch.GetElapsedTime(started).TotalMilliseconds,
                language,
                text,
                error);
    }

    private static string SafeError(string value)
    {
        var normalized = value.Replace('\r', ' ').Replace('\n', ' ').Trim();
        return normalized.Length <= 500 ? normalized : normalized[..500];
    }

    private sealed record OcrPayload(string? Language, string? Text);
}
