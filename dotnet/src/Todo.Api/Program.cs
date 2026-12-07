using System.Text.Encodings.Web;
using FluentValidation;
using Microsoft.AspNetCore.Diagnostics;
using Microsoft.AspNetCore.Rewrite;
using Todo.Api.Http;
using Todo.Application;
using Todo.Infrastructure;

var builder = WebApplication.CreateBuilder(args);

var databaseUrl = builder.Configuration["DATABASE_URL"]
    ?? throw new InvalidOperationException("DATABASE_URL is not set, e.g. postgres://todo:todo@localhost:5432/todo");
var port = builder.Configuration["PORT"] ?? "8080";
builder.WebHost.UseUrls($"http://0.0.0.0:{port}");

builder.Logging.ClearProviders();
// No scopes: ASP.NET's hosting scope carries its own connection-based "RequestId", which would
// conflict with the X-Request-Id we log explicitly (see RequestContextMiddleware).
builder.Logging.AddJsonConsole(options =>
{
    options.IncludeScopes = false;
    options.UseUtcTimestamp = true;
    options.TimestampFormat = "yyyy-MM-dd'T'HH:mm:ss.fff'Z'";
});

builder.Services.ConfigureHttpJsonOptions(options =>
{
    // Keep non-ASCII text (e.g. emoji) and apostrophes as-is instead of \uXXXX escapes.
    options.SerializerOptions.Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping;
});
builder.Services.AddOpenApi(options => options.AddDocumentTransformer((document, _, _) =>
{
    document.Info.Title = "Todo API (dotnet backend)";
    document.Info.Version = "1.0.0";
    // No servers, like the other three backends: Swagger UI then calls the address the page was
    // opened from. The generated one is built from the request, which reaches this backend as
    // plain http behind the gateway and a TLS proxy, so an https page could not call it.
    document.Servers?.Clear();
    return Task.CompletedTask;
}));
builder.Services.AddSingleton<IValidator<TodoItemRequest>, TodoItemRequestValidator>();
builder.Services.AddApplication();
builder.Services.AddInfrastructure(databaseUrl);

var app = builder.Build();

app.UseMiddleware<RequestContextMiddleware>();
app.UseExceptionHandler(new ExceptionHandlerOptions
{
    ExceptionHandler = context =>
    {
        var error = context.Features.Get<IExceptionHandlerFeature>()?.Error;
        RequestContextMiddleware.LogUnhandled(
            context.RequestServices.GetRequiredService<ILogger<RequestContextMiddleware>>(), context, error);
        var result = error is BadHttpRequestException
            ? Problems.BadRequest(context, new FieldErrors())
            : Problems.Internal(context);
        return result.ExecuteAsync(context);
    },
});

// Bodyless error responses from routing (unknown route, wrong method) become Problem Details.
app.UseStatusCodePages(statusContext =>
{
    var context = statusContext.HttpContext;
    IResult? result = context.Response.StatusCode switch
    {
        StatusCodes.Status404NotFound => Problems.RouteNotFound(context),
        StatusCodes.Status405MethodNotAllowed => Problems.MethodNotAllowed(context),
        StatusCodes.Status415UnsupportedMediaType => Problems.UnsupportedMediaType(context),
        _ => null,
    };
    return result?.ExecuteAsync(context) ?? Task.CompletedTask;
});

// ASP.NET routing ignores a trailing slash ("/api/v1/todos/" matches "/api/v1/todos"); the contract
// treats it as a different, unknown route, like the other backends' routers do.
app.Use((context, next) =>
{
    var path = context.Request.Path.Value;
    return path is { Length: > 1 } && path.EndsWith('/')
        ? Problems.RouteNotFound(context).ExecuteAsync(context)
        : next(context);
});

// The contract serves the generated document at /openapi.json; ASP.NET Core's endpoint needs a
// {documentName} route value, so rewrite (not redirect: Kong proxies this path) to /openapi/v1.json.
app.UseRewriter(new RewriteOptions().AddRewrite("^openapi\\.json$", "openapi/v1.json", skipRemainingRules: true));
app.UseRouting();

app.MapOpenApi();
app.MapGet("/health", async (IHealthProbe probe, CancellationToken ct) =>
        await probe.IsHealthyAsync(ct)
            ? Results.Json(new HealthResponse("ok"))
            : Results.Json(new HealthResponse("unavailable"), statusCode: StatusCodes.Status503ServiceUnavailable))
    .WithTags("Operations")
    .ExcludeFromDescription();
app.MapTodoItemEndpoints();

var logApiUrl = LoggerMessage.Define<string>(LogLevel.Information, new EventId(1, "ApiUrl"),
    "API requests: {ApiUrl} (localhost is local to this host or container; published ports may differ)");
app.Lifetime.ApplicationStarted.Register(() =>
{
    foreach (var address in app.Urls)
    {
        var url = new UriBuilder(address) { Host = "localhost", Path = "/api/v1/todos" };
        logApiUrl(app.Logger, url.Uri.ToString(), null);
    }
});

app.Run();
