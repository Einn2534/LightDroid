using Grpc.Core;
using LightDroid.Grpc;
using System.Net;

namespace LightDroid;

public sealed class DeviceAgentGrpcService : DeviceAgent.DeviceAgentBase
{
    private readonly StateStore _store;
    private readonly SecretProtector _secrets;
    private readonly AutomationService _automation;

    public DeviceAgentGrpcService(
        StateStore store,
        SecretProtector secrets,
        AutomationService automation)
    {
        _store = store;
        _secrets = secrets;
        _automation = automation;
    }

    public override async Task<AgentHealthReply> Health(
        AgentHealthRequest request,
        ServerCallContext context)
    {
        await AuthorizeAsync(request.DeviceId, context);
        var state = await _store.ReadAsync(context.CancellationToken);
        var device = state.Devices.FirstOrDefault(item =>
            string.Equals(item.Id, request.DeviceId, StringComparison.OrdinalIgnoreCase));
        if (device is null)
        {
            throw new RpcException(new Status(StatusCode.NotFound, "Device not found."));
        }

        var runtime = state.Runtimes.TryGetValue(device.Id, out var current)
            ? current
            : new DeviceRuntime { DeviceId = device.Id };
        return new AgentHealthReply
        {
            DeviceId = device.Id,
            DeviceStatus = runtime.Status.ToString(),
            Serial = runtime.Serial ?? string.Empty,
            TimestampUnixMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()
        };
    }

    public override async Task<AgentExecuteReply> Execute(
        AgentExecuteRequest request,
        ServerCallContext context)
    {
        await AuthorizeAsync(request.DeviceId, context);
        var action = new AutomationAction
        {
            Kind = request.Kind,
            X = request.HasX ? request.X : null,
            Y = request.HasY ? request.Y : null,
            X2 = request.HasX2 ? request.X2 : null,
            Y2 = request.HasY2 ? request.Y2 : null,
            DurationMs = request.HasDurationMs ? request.DurationMs : null,
            Value = string.IsNullOrEmpty(request.Value) ? null : request.Value,
            Arguments = request.Arguments.Count == 0 ? null : request.Arguments.ToArray(),
            TimeoutSeconds = request.TimeoutSeconds <= 0 ? null : request.TimeoutSeconds
        };

        try
        {
            var results = await _automation.ExecuteAsync(
                new TargetSelector(DeviceIds: [request.DeviceId]),
                action,
                context.CancellationToken);
            var result = results.Single();
            return new AgentExecuteReply
            {
                DeviceId = result.DeviceId,
                Serial = result.Serial ?? string.Empty,
                Outcome = result.Outcome,
                ExitCode = result.ExitCode,
                DurationMs = result.DurationMs,
                StandardOutput = result.StandardOutput,
                StandardError = result.StandardError
            };
        }
        catch (LightDroidException exception)
        {
            var status = exception.StatusCode switch
            {
                StatusCodes.Status400BadRequest => StatusCode.InvalidArgument,
                StatusCodes.Status404NotFound => StatusCode.NotFound,
                StatusCodes.Status409Conflict => StatusCode.FailedPrecondition,
                StatusCodes.Status503ServiceUnavailable => StatusCode.Unavailable,
                StatusCodes.Status504GatewayTimeout => StatusCode.DeadlineExceeded,
                _ => StatusCode.FailedPrecondition
            };
            throw new RpcException(new Status(status, exception.Message));
        }
    }

    private async Task AuthorizeAsync(string deviceId, ServerCallContext context)
    {
        var connection = context.GetHttpContext().Connection;
        if (connection.RemoteIpAddress is null ||
            connection.LocalIpAddress is null ||
            !IPAddress.IsLoopback(connection.RemoteIpAddress) ||
            !IPAddress.IsLoopback(connection.LocalIpAddress))
        {
            throw new RpcException(new Status(StatusCode.PermissionDenied, "Agent gRPC is loopback-only."));
        }

        if (string.IsNullOrWhiteSpace(deviceId))
        {
            throw new RpcException(new Status(StatusCode.InvalidArgument, "Device ID is required."));
        }

        var authorization = context.RequestHeaders
            .FirstOrDefault(item => string.Equals(item.Key, "authorization", StringComparison.OrdinalIgnoreCase))
            ?.Value ?? string.Empty;
        if (!await _secrets.AuthorizeAsync(deviceId, authorization, context.CancellationToken))
        {
            throw new RpcException(new Status(StatusCode.Unauthenticated, "Invalid device token."));
        }
    }
}
