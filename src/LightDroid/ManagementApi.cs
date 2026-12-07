using System.Diagnostics;

namespace LightDroid;

internal static class ManagementApi
{
    internal static void MapManagementApi(this IEndpointRouteBuilder endpoints)
    {
        var api = endpoints.MapGroup("/api");
        var withProblemDetails = api.MapGroup("").AddEndpointFilter(ToProblemDetailsAsync);

        api.MapGet("/health", GetHealthAsync);
        api.MapGet("/toolchain", (AndroidToolchain toolchain) => Results.Ok(toolchain.GetStatus()));
        api.MapGet("/devices", async (DeviceManager devices, CancellationToken ct) =>
            Results.Ok(await devices.ListAsync(ct)));

        withProblemDetails.MapPost("/devices", async (CreateDeviceRequest request, DeviceManager devices, CancellationToken ct) =>
        {
            var created = await devices.CreateAsync(request, ct);
            return Results.Created($"/api/devices/{created.Device.Id}", created);
        });
        withProblemDetails.MapPost("/devices/{id}/start", async (string id, StartDeviceRequest request, DeviceManager devices, CancellationToken ct) =>
        {
            var result = await devices.StartAsync(id, request, ct);
            return result.Outcome == "not-found" ? Results.NotFound(result)
                : result.Success ? Results.Ok(result)
                : Results.Json(result, statusCode: StatusCodes.Status409Conflict);
        });
        api.MapPost("/devices/{id}/stop", async (string id, DeviceManager devices, CancellationToken ct) =>
            FoundOrNotFound(await devices.StopAsync(id, ct)));
        api.MapPost("/devices/{id}/recover", async (string id, RecoveryService recovery, CancellationToken ct) =>
            FoundOrNotFound(await recovery.RecoverAsync(id, "manual", ct)));

        withProblemDetails.MapPost("/fleet/start", async (FleetStartRequest request, FleetService fleet, CancellationToken ct) =>
            Results.Ok(await fleet.StartAsync(request, ct)));
        withProblemDetails.MapPost("/fleet/stop", async (FleetStopRequest request, FleetService fleet, CancellationToken ct) =>
            Results.Ok(await fleet.StopAsync(request, ct)));
        withProblemDetails.MapPost("/windows/tile", async (EmulatorWindowManager windows, CancellationToken ct) =>
            Results.Ok(await windows.TileRunningGuiAsync(ct)));

        withProblemDetails.MapPost("/automation", async (BatchAutomationRequest request, AutomationService automation, CancellationToken ct) =>
            Results.Ok(await automation.ExecuteAsync(request.Target, request.Action, ct)));
        withProblemDetails.MapPost("/ocr", async (OcrBatchRequest request, OcrQueue ocr, CancellationToken ct) =>
            Results.Ok(await ocr.RecognizeAsync(request, ct)));
        api.MapPost("/devices/{id}/agent/actions", ExecuteAgentActionAsync);

        api.MapGet("/devices/{id}/screenshot", async (string id, AutomationService automation, CancellationToken ct) =>
        {
            var screenshot = await automation.CaptureScreenshotAsync(id, ct);
            return screenshot is null ? Results.NotFound() : Results.File(screenshot, "image/png");
        });
        withProblemDetails.MapGet("/devices/{id}/ui", async (string id, UiHierarchyService ui, CancellationToken ct) =>
            Results.Ok(await ui.CaptureAsync(id, ct)));
        withProblemDetails.MapPost("/devices/{id}/ui/tap", async (string id, UiTapRequest request, UiHierarchyService ui, CancellationToken ct) =>
            Results.Ok(await ui.TapAsync(id, request, ct)));
    }

    private static IResult FoundOrNotFound(OperationResult result) =>
        result.Outcome == "not-found" ? Results.NotFound(result) : Results.Ok(result);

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
        var state = await store.ReadAsync(ct);
        using var process = Process.GetCurrentProcess();
        var hostMemory = memory.GetSnapshot();
        return Results.Ok(new HealthSnapshot(
            "responsive",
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
