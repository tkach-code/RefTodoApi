using System.Diagnostics;

namespace Todo.Api.Http;

/// <summary>
/// Outermost middleware. Adds <c>X-Backend</c> and <c>X-Request-Id</c> to every response (errors
/// included) and writes one JSON access-log line per request, carrying the request id.
/// </summary>
public sealed partial class RequestContextMiddleware(RequestDelegate next, ILogger<RequestContextMiddleware> logger)
{
    public const string BackendName = "dotnet";
    private const string RequestIdHeader = "X-Request-Id";

    public async Task InvokeAsync(HttpContext context)
    {
        var incoming = context.Request.Headers[RequestIdHeader].ToString();
        var requestId = string.IsNullOrWhiteSpace(incoming) ? Guid.NewGuid().ToString("D") : incoming;
        context.TraceIdentifier = requestId;

        // OnStarting runs however the response is produced, including by the exception handler,
        // which clears headers set earlier.
        context.Response.OnStarting(() =>
        {
            context.Response.Headers["X-Backend"] = BackendName;
            context.Response.Headers[RequestIdHeader] = requestId;
            return Task.CompletedTask;
        });

        var started = Stopwatch.GetTimestamp();
        await next(context);

        if (logger.IsEnabled(LogLevel.Information))
        {
            var path = context.Request.Path.ToString();
            var elapsedMs = Stopwatch.GetElapsedTime(started).TotalMilliseconds;
            LogRequest(logger, context.Request.Method, path, context.Response.StatusCode, elapsedMs, requestId);
        }
    }

    /// <summary>Called by the exception handler so the error line carries the same request id.</summary>
    public static void LogUnhandled(ILogger logger, HttpContext context, Exception? error) =>
        LogUnhandledError(logger, error, context.TraceIdentifier);

    [LoggerMessage(Level = LogLevel.Information,
        Message = "{Method} {Path} responded {StatusCode} in {ElapsedMs:0.0} ms (request {RequestId})")]
    private static partial void LogRequest(
        ILogger logger, string method, string path, int statusCode, double elapsedMs, string requestId);

    [LoggerMessage(Level = LogLevel.Error, Message = "Unhandled exception (request {RequestId})")]
    private static partial void LogUnhandledError(ILogger logger, Exception? error, string requestId);
}
