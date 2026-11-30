using System.Text.Json.Serialization;

namespace Todo.Api.Http;

/// <summary>RFC 9457 Problem Details body. Field order matches the contract.</summary>
public sealed record ProblemResponse(
    string Type,
    string Title,
    int Status,
    string Detail,
    string Instance,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    IReadOnlyDictionary<string, string[]>? Errors = null);

/// <summary>Field errors keyed by field name, kept in code point order with one message per field.</summary>
public sealed class FieldErrors
{
    private readonly SortedDictionary<string, string[]> _errors = new(CodePointComparer.Instance);

    public bool IsEmpty => _errors.Count == 0;

    public bool Has(string field) => _errors.ContainsKey(field);

    /// <summary>Records the first failure for a field; later ones for the same field are ignored.</summary>
    public void Add(string field, string message) => _errors.TryAdd(field, [message]);

    public IReadOnlyDictionary<string, string[]> ToDictionary() => _errors;
}

/// <summary>Every Problem Details response the backend can produce, with the contract's exact wording.</summary>
public static class Problems
{
    public const string ContentType = "application/problem+json";
    private const string TypeBase = "https://todo.example/problems/";

    public static IResult BadRequest(HttpContext context, FieldErrors errors) =>
        Create(context, StatusCodes.Status400BadRequest, "bad-request", "Bad Request",
            "The request is malformed.", errors);

    public static IResult InvalidJson(HttpContext context) =>
        Create(context, StatusCodes.Status400BadRequest, "bad-request", "Bad Request",
            "The request body is not valid JSON.", new FieldErrors());

    public static IResult NotAnObject(HttpContext context) =>
        Create(context, StatusCodes.Status400BadRequest, "bad-request", "Bad Request",
            "The request body must be a JSON object.", new FieldErrors());

    public static IResult TodoItemNotFound(HttpContext context, Guid id) =>
        Create(context, StatusCodes.Status404NotFound, "not-found", "Not Found",
            $"Todo item '{id}' was not found.");

    public static IResult RouteNotFound(HttpContext context) =>
        Create(context, StatusCodes.Status404NotFound, "not-found", "Not Found",
            "The requested resource was not found.");

    public static IResult MethodNotAllowed(HttpContext context) =>
        Create(context, StatusCodes.Status405MethodNotAllowed, "method-not-allowed", "Method Not Allowed",
            "The method is not allowed for this resource.");

    public static IResult UnsupportedMediaType(HttpContext context) =>
        Create(context, StatusCodes.Status415UnsupportedMediaType, "unsupported-media-type",
            "Unsupported Media Type", "The content type is not supported.");

    public static IResult Validation(HttpContext context, FieldErrors errors) =>
        Create(context, StatusCodes.Status422UnprocessableEntity, "validation", "Validation Failed",
            "One or more fields are invalid.", errors);

    public static IResult Internal(HttpContext context) =>
        Create(context, StatusCodes.Status500InternalServerError, "internal", "Internal Server Error",
            "An unexpected error occurred.");

    private static IResult Create(
        HttpContext context, int status, string type, string title, string detail, FieldErrors? errors = null)
    {
        var problem = new ProblemResponse(
            TypeBase + type,
            title,
            status,
            detail,
            Instance: (context.Request.PathBase + context.Request.Path).ToString(),
            Errors: errors?.ToDictionary());
        return Results.Json(problem, contentType: ContentType, statusCode: status);
    }
}
