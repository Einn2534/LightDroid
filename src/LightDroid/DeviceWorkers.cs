using Microsoft.Extensions.Options;

namespace LightDroid;

public sealed class QueuedStartWorker : BackgroundService
{
    private readonly DeviceManager _devices;
    private readonly StateStore _store;
    private readonly LightDroidOptions _options;

    public QueuedStartWorker(DeviceManager devices, StateStore store, IOptions<LightDroidOptions> options)
    {
        _devices = devices;
        _store = store;
        _options = options.Value;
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
                    var result = await _devices.StartAsync(
                        runtime.DeviceId,
                        new StartDeviceRequest(runtime.RequestedMode!.Value, QueueIfInsufficientMemory: false),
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
            catch (Exception)
            {
                // Health remains available; retry the durable queue on the next interval.
            }

            await Task.Delay(TimeSpan.FromSeconds(_options.QueuePollSeconds), stoppingToken);
        }
    }
}

public sealed class DeviceHealthWorker : BackgroundService
{
    private readonly StateStore _store;
    private readonly AndroidTargetGuard _targets;
    private readonly RecoveryService _recovery;

    public DeviceHealthWorker(StateStore store, AndroidTargetGuard targets, RecoveryService recovery)
    {
        _store = store;
        _targets = targets;
        _recovery = recovery;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                var state = await _store.ReadAsync(stoppingToken);
                foreach (var runtime in state.Runtimes.Values.Where(item => item.Status == DeviceStatus.Running))
                {
                    if (_targets.IsExpectedHostProcess(runtime))
                    {
                        continue;
                    }

                    // Host process has exited or identity mismatched; start recovery immediately
                    await _recovery.RecoverAsync(runtime.DeviceId, "process-exited", stoppingToken);
                }
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
            catch (Exception)
            {
                // A worker failure must not take down the local control plane.
            }

            await Task.Delay(TimeSpan.FromSeconds(1), stoppingToken);
        }
    }
}
