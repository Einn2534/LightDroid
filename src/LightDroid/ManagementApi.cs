using Microsoft.Extensions.Options;
using System.Diagnostics;

namespace LightDroid;

internal static class ManagementApi
{
    internal static void MapManagementApi(this IEndpointRouteBuilder endpoints)
    {
        var api = endpoints.MapGroup("/api")
            .AddEndpointFilter(ToProblemDetailsAsync);
        var managed = api.MapGroup("")
            .AddEndpointFilter(RequireManagementAuthIfEnabledAsync);

        api.MapGet("/health", GetHealthAsync);
        managed.MapGet("/toolchain", (AndroidToolchain toolchain) => Results.Ok(toolchain.GetStatus()));
        managed.MapGet("/devices", async (DeviceManager devices, CancellationToken ct) =>
            Results.Ok(await devices.ListAsync(ct)));

        managed.MapPost("/devices", async (CreateDeviceRequest request, DeviceManager devices, CancellationToken ct) =>
        {
            var created = await devices.CreateAsync(request, ct);
            return Results.Created($"/api/devices/{created.Device.Id}", created);
        });
        managed.MapPost("/devices/{id}/start", async (string id, StartDeviceRequest request, DeviceManager devices, CancellationToken ct) =>
        {
            var result = await devices.StartAsync(id, request, ct);
            return result.Outcome == "not-found" ? Results.NotFound(result)
                : result.Success ? Results.Ok(result)
                : Results.Json(result, statusCode: StatusCodes.Status409Conflict);
        });
        managed.MapPost("/devices/{id}/stop", async (string id, DeviceManager devices, CancellationToken ct) =>
            FoundOrNotFound(await devices.StopAsync(id, ct)));
        managed.MapPost("/devices/{id}/recover", async (string id, RecoveryService recovery, CancellationToken ct) =>
        {
            var result = await recovery.RecoverAsync(id, "manual", ct);
            return result.Outcome == "not-found" ? Results.NotFound(result)
                : result.Success ? Results.Ok(result)
                : result.Outcome == "timeout" ? Results.Json(result, statusCode: StatusCodes.Status504GatewayTimeout)
                : Results.Json(result, statusCode: StatusCodes.Status409Conflict);
        });

        managed.MapPost("/fleet/start", async (FleetStartRequest request, FleetService fleet, CancellationToken ct) =>
            Results.Ok(await fleet.StartAsync(request, ct)));
        managed.MapPost("/fleet/stop", async (FleetStopRequest request, FleetService fleet, CancellationToken ct) =>
            Results.Ok(await fleet.StopAsync(request, ct)));
        managed.MapPost("/windows/tile", async (EmulatorWindowManager windows, CancellationToken ct) =>
            Results.Ok(await windows.TileRunningGuiAsync(ct)));

        managed.MapPost("/automation", async (BatchAutomationRequest request, AutomationService automation, CancellationToken ct) =>
        {
            if (request is null)
            {
                throw new LightDroidException("Automation request body is required.");
            }
            return Results.Ok(await automation.ExecuteAsync(request.Target, request.Action, ct));
        });
        managed.MapPost("/ocr", async (OcrBatchRequest request, OcrQueue ocr, CancellationToken ct) =>
            Results.Ok(await ocr.RecognizeAsync(request, ct)));

        // Per-device Bearer token endpoint (inherits ToProblemDetailsAsync from /api).
        api.MapPost("/devices/{id}/agent/actions", ExecuteAgentActionAsync);

        managed.MapGet("/devices/{id}/screenshot", async (string id, AutomationService automation, CancellationToken ct) =>
        {
            var screenshot = await automation.CaptureScreenshotAsync(id, ct);
            return screenshot is null ? Results.NotFound() : Results.File(screenshot, "image/png");
        });
        managed.MapGet("/devices/{id}/ui", async (string id, UiHierarchyService ui, CancellationToken ct) =>
            Results.Ok(await ui.CaptureAsync(id, ct)));
        managed.MapPost("/devices/{id}/ui/tap", async (string id, UiTapRequest request, UiHierarchyService ui, CancellationToken ct) =>
            Results.Ok(await ui.TapAsync(id, request, ct)));
    }

    private static IResult FoundOrNotFound(OperationResult result) =>
        result.Outcome == "not-found" ? Results.NotFound(result) : Results.Ok(result);

    private static async ValueTask<object?> RequireManagementAuthIfEnabledAsync(
        EndpointFilterInvocationContext context,
        EndpointFilterDelegate next)
    {
        var options = context.HttpContext.RequestServices.GetRequiredService<IOptions<LightDroidOptions>>().Value;
        if (options.RequireManagementAuth)
        {
            var secrets = context.HttpContext.RequestServices.GetRequiredService<SecretProtector>();
            var authHeader = context.HttpContext.Request.Headers.Authorization.ToString();
            if (!await secrets.AuthorizeManagementAsync(authHeader, context.HttpContext.RequestAborted))
            {
                return Results.Unauthorized();
            }
        }

        return await next(context);
    }

    private static async ValueTask<object?> ToProblemDetailsAsync(EndpointFilterInvocationContext context, EndpointFilterDelegate next)
    {
        try
        {
            return await next(context);
        }
        catch (LightDroidException exception)
        {
            return Results.Problem(exception.Message, statusCode: exception.StatusCode);
        }
    }

    private static async Task<IResult> ExecuteAgentActionAsync(string id, AutomationAction action, HttpRequest request,
        SecretProtector secrets, AutomationService automation, CancellationToken ct)
    {
        if (!await secrets.AuthorizeAsync(id, request.Headers.Authorization.ToString(), ct))
        {
            return Results.Unauthorized();
        }

        var results = await automation.ExecuteAsync(new TargetSelector([id]), action, ct);
        return Results.Ok(results.Single());
    }

    private static async Task<IResult> GetHealthAsync(StateStore store, AndroidToolchain toolchain,
        IHostMemoryProbe memory, CancellationToken ct)
    {
        var status = "responsive";
        LightDroidState state;
        try
        {
            state = await store.ReadAsync(ct);
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine($"[ManagementApi] Health check state read failed: {ex.Message}");
            status = "degraded";
            state = new LightDroidState();
        }

        using var process = Process.GetCurrentProcess();
        var hostMemory = memory.GetSnapshot();
        return Results.Ok(new HealthSnapshot(
            status,
            DateTimeOffset.UtcNow,
            process.WorkingSet64,
            hostMemory.AvailablePhysicalBytes,
            state.Runtimes.Values.Count(item => item.Status is DeviceStatus.Running or DeviceStatus.Starting or DeviceStatus.Recovering),
            state.Runtimes.Values.Count(item => item.Status == DeviceStatus.Queued),
            toolchain.GetStatus().Ready,
            hostMemory.CommitUsedBytes,
            hostMemory.CommitLimitBytes,
            hostMemory.CommitUsedPercent,
            hostMemory.IsAvailable));
    }
}
