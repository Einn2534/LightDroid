using LightDroid;
using Microsoft.AspNetCore.Http.Json;
using Microsoft.AspNetCore.Server.Kestrel.Core;
using System.Net;
using System.Text.Json.Serialization;

var builder = WebApplication.CreateBuilder(new WebApplicationOptions
{
    Args = args,
    ContentRootPath = AppContext.BaseDirectory,
    WebRootPath = "wwwroot"
});

// The dashboard/API and Agent gRPC use separate loopback-only protocol endpoints.
builder.WebHost.ConfigureKestrel(options =>
{
    options.Listen(IPAddress.Loopback, 5077, listen => listen.Protocols = HttpProtocols.Http1);
    options.Listen(IPAddress.Loopback, 5078, listen => listen.Protocols = HttpProtocols.Http2);
});
builder.Services.AddOptions<LightDroidOptions>()
    .Bind(builder.Configuration.GetSection("LightDroid"))
    .ValidateDataAnnotations()
    .ValidateOnStart();
builder.Services.PostConfigure<LightDroidOptions>(options => options.ApplyDefaults());
builder.Services.Configure<JsonOptions>(options =>
{
    options.SerializerOptions.Converters.Add(new JsonStringEnumConverter());
});
builder.Services.AddProblemDetails();
builder.Services.AddSingleton<StateStore>();
builder.Services.AddSingleton<SecretProtector>();
builder.Services.AddSingleton<JsonlAuditLog>();
builder.Services.AddSingleton<JobObjectManager>();
builder.Services.AddSingleton<ProcessRunner>();
builder.Services.AddSingleton<AndroidToolchain>();
builder.Services.AddSingleton<AndroidTargetGuard>();
builder.Services.AddSingleton<PortAllocator>();
builder.Services.AddSingleton<IHostMemoryProbe, WindowsHostMemoryProbe>();
builder.Services.AddSingleton<MemoryAdmission>();
builder.Services.AddSingleton<IHostStorageProbe, WindowsHostStorageProbe>();
builder.Services.AddSingleton<StorageAdmission>();
builder.Services.AddSingleton<DeviceManager>();
builder.Services.AddSingleton<FleetService>();
builder.Services.AddSingleton<EmulatorWindowManager>();
builder.Services.AddSingleton<AutomationService>();
builder.Services.AddSingleton<UiHierarchyService>();
builder.Services.AddSingleton<OcrQueue>();
builder.Services.AddSingleton<RecoveryService>();
builder.Services.AddGrpc(options => options.EnableDetailedErrors = false);
builder.Services.AddHostedService<OcrWorker>();
builder.Services.AddHostedService<QueuedStartWorker>();
builder.Services.AddHostedService<DeviceHealthWorker>();

var app = builder.Build();
app.UseExceptionHandler();

// Enforce port isolation (5077 = Management/UI, 5078 = gRPC), Host/Origin checks (DNS rebinding & CSRF), and security headers.
app.Use(async (context, next) =>
{
    var localPort = context.Connection.LocalPort;
    var host = context.Request.Host.Host;
    var isLoopbackHost = string.Equals(host, "127.0.0.1", StringComparison.OrdinalIgnoreCase) ||
                         string.Equals(host, "localhost", StringComparison.OrdinalIgnoreCase);
    if (!isLoopbackHost)
    {
        context.Response.StatusCode = StatusCodes.Status403Forbidden;
        return;
    }

    var isGrpcRequest = context.Request.ContentType?.StartsWith("application/grpc", StringComparison.OrdinalIgnoreCase) == true;
    if (localPort == 5078 && !isGrpcRequest)
    {
        context.Response.StatusCode = StatusCodes.Status404NotFound;
        return;
    }
    if (localPort == 5077 && isGrpcRequest)
    {
        context.Response.StatusCode = StatusCodes.Status404NotFound;
        return;
    }

    if (localPort == 5077)
    {
        context.Response.Headers["X-Frame-Options"] = "DENY";
        context.Response.Headers["X-Content-Type-Options"] = "nosniff";
        context.Response.Headers["Referrer-Policy"] = "no-referrer";
        context.Response.Headers["Content-Security-Policy"] = "default-src 'self'; img-src 'self' blob:; frame-ancestors 'none'";

        if (HttpMethods.IsPost(context.Request.Method) ||
            HttpMethods.IsPut(context.Request.Method) ||
            HttpMethods.IsDelete(context.Request.Method) ||
            HttpMethods.IsPatch(context.Request.Method))
        {
            var origin = context.Request.Headers.Origin.ToString();
            if (!string.IsNullOrEmpty(origin) &&
                !string.Equals(origin, "http://127.0.0.1:5077", StringComparison.OrdinalIgnoreCase) &&
                !string.Equals(origin, "http://localhost:5077", StringComparison.OrdinalIgnoreCase))
            {
                context.Response.StatusCode = StatusCodes.Status403Forbidden;
                return;
            }

            var fetchSite = context.Request.Headers["Sec-Fetch-Site"].ToString();
            if (!string.IsNullOrEmpty(fetchSite) &&
                !string.Equals(fetchSite, "same-origin", StringComparison.OrdinalIgnoreCase) &&
                !string.Equals(fetchSite, "none", StringComparison.OrdinalIgnoreCase))
            {
                context.Response.StatusCode = StatusCodes.Status403Forbidden;
                return;
            }
        }
    }

    await next();
});

app.UseDefaultFiles();
app.UseStaticFiles();
app.MapGrpcService<DeviceAgentGrpcService>();

app.MapManagementApi();
app.MapFallbackToFile("index.html");
await app.RunAsync();

public partial class Program;
