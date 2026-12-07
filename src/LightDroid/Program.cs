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
app.UseDefaultFiles();
app.UseStaticFiles();
app.MapGrpcService<DeviceAgentGrpcService>();

app.MapManagementApi();
app.MapFallbackToFile("index.html");
await app.RunAsync();

public partial class Program;
