namespace LightDroid;

public sealed class FleetService
{
    private readonly StateStore _store;
    private readonly DeviceManager _devices;

    public FleetService(StateStore store, DeviceManager devices)
    {
        _store = store;
        _devices = devices;
    }

    public async Task<IReadOnlyList<OperationResult>> StartAsync(
        FleetStartRequest request,
        CancellationToken cancellationToken)
    {
        if (request?.Target is null)
        {
            throw new LightDroidException("Fleet start target selector is required.");
        }

        var targets = await ResolveAsync(request.Target, cancellationToken);
        var tasks = targets.Select(device => _devices.StartAsync(
            device.Id,
            new StartDeviceRequest(request.Mode, request.QueueIfInsufficientMemory),
            cancellationToken));
        return await Task.WhenAll(tasks);
    }

    public async Task<IReadOnlyList<OperationResult>> StopAsync(
        FleetStopRequest request,
        CancellationToken cancellationToken)
    {
        if (request?.Target is null)
        {
            throw new LightDroidException("Fleet stop target selector is required.");
        }

        var targets = await ResolveAsync(request.Target, cancellationToken);
        return await Task.WhenAll(targets.Select(device => _devices.StopAsync(device.Id, cancellationToken)));
    }

    private async Task<IReadOnlyList<DeviceDefinition>> ResolveAsync(
        TargetSelector selector,
        CancellationToken cancellationToken)
    {
        var state = await _store.ReadAsync(cancellationToken);
        return selector.RequireMatches(state);
    }
}
