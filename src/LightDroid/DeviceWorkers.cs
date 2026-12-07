using Microsoft.Extensions.Options;
using System.Collections.Concurrent;

namespace LightDroid;

public sealed class QueuedStartWorker : BackgroundService
{
    private readonly DeviceManager _devices;
    private readonly StateStore _store;
    private readonly LightDroidOptions _options;
    private readonly ILogger<QueuedStartWorker> _logger;

    public QueuedStartWorker(
        DeviceManager devices,
        StateStore store,
        IOptions<LightDroidOptions> options,
        ILogger<QueuedStartWorker> logger)
    {
        _devices = devices;
        _store = store;
        _options = options.Value;
        _logger = logger;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                var state = await _store.ReadAsync(stoppingToken);
                var queued = state.Runtimes.Values
                    .Where(item => item.Status == DeviceStatus.Queued && item.RequestedMode.HasValue)
                    .OrderBy(item => item.UpdatedAt)
                    .ToArray();
                foreach (var runtime in queued)
                {
                    var result = await _devices.StartIfQueuedAsync(
                        runtime.DeviceId,
                        runtime.RequestedMode!.Value,
                        stoppingToken);
                    if (result.Outcome == "rejected")
                    {
                        break;
                    }
                }
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "QueuedStartWorker iteration failed; will retry on next poll interval.");
            }

            try
            {
                await Task.Delay(TimeSpan.FromSeconds(Math.Max(1, _options.QueuePollSeconds)), stoppingToken);
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
        }
    }
}

public sealed class DeviceHealthWorker : BackgroundService
{
    private const int MaxConsecutiveRecoveryFailures = 3;
    private static readonly TimeSpan[] BackoffSchedule =
    [
        TimeSpan.FromSeconds(5),
        TimeSpan.FromSeconds(15),
        TimeSpan.FromSeconds(60)
    ];

    private readonly StateStore _store;
    private readonly AndroidTargetGuard _targets;
    private readonly RecoveryService _recovery;
    private readonly ILogger<DeviceHealthWorker> _logger;
    private readonly ConcurrentDictionary<string, (int Failures, DateTimeOffset NextAttemptAt)> _backoff =
        new(StringComparer.OrdinalIgnoreCase);

    public DeviceHealthWorker(
        StateStore store,
        AndroidTargetGuard targets,
        RecoveryService recovery,
        ILogger<DeviceHealthWorker> logger)
    {
        _store = store;
        _targets = targets;
        _recovery = recovery;
        _logger = logger;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                var state = await _store.ReadAsync(stoppingToken);
                var runningRuntimes = state.Runtimes.Values
                    .Where(item => item.Status == DeviceStatus.Running)
                    .ToArray();

                foreach (var runtime in runningRuntimes)
                {
                    if (_targets.IsExpectedHostProcess(runtime))
                    {
                        _backoff.TryRemove(runtime.DeviceId, out _);
                        continue;
                    }

                    if (_backoff.TryGetValue(runtime.DeviceId, out var tracker))
                    {
                        if (tracker.Failures >= MaxConsecutiveRecoveryFailures)
                        {
                            continue;
                        }
                        if (DateTimeOffset.UtcNow < tracker.NextAttemptAt)
                        {
                            continue;
                        }
                    }

                    try
                    {
                        var result = await _recovery.RecoverAsync(
                            runtime.DeviceId,
                            "process-exited",
                            stoppingToken,
                            runtime.ProcessId,
                            runtime.ProcessStartedAt);
                        if (result.Success)
                        {
                            _backoff.TryRemove(runtime.DeviceId, out _);
                        }
                        else
                        {
                            RecordFailure(runtime.DeviceId);
                            _logger.LogWarning("Auto-recovery failed for device {DeviceId}: {Outcome} - {Message}",
                                runtime.DeviceId, result.Outcome, result.Message);
                        }
                    }
                    catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
                    {
                        throw;
                    }
                    catch (Exception ex)
                    {
                        RecordFailure(runtime.DeviceId);
                        _logger.LogError(ex, "Auto-recovery threw an exception for device {DeviceId}.", runtime.DeviceId);
                    }
                }
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "DeviceHealthWorker poll cycle failed.");
            }

            try
            {
                await Task.Delay(TimeSpan.FromSeconds(1), stoppingToken);
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
        }
    }

    private void RecordFailure(string deviceId)
    {
        _backoff.AddOrUpdate(
            deviceId,
            _ => (1, DateTimeOffset.UtcNow.Add(BackoffSchedule[0])),
            (_, prev) =>
            {
                var nextFailures = prev.Failures + 1;
                var delay = BackoffSchedule[Math.Min(nextFailures - 1, BackoffSchedule.Length - 1)];
                return (nextFailures, DateTimeOffset.UtcNow.Add(delay));
            });
    }
}
