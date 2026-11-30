using System.Text.Json;
using FluentValidation;
using Microsoft.Net.Http.Headers;

namespace Todo.Api.Http;

/// <summary>
/// Request checks in the contract's order: path id (400) → Content-Type (415) → JSON object (400)
/// → body rules (422). The handler checks existence (404) last.
/// </summary>
public static class RequestGuards
{
    private const string JsonMediaType = "application/json";
    private const string MergePatchMediaType = "application/merge-patch+json";

    public static bool TryParseId(HttpContext context, string raw, out Guid id, out IResult? problem)
    {
        problem = null;
        if (Guid.TryParseExact(raw, "D", out id))
        {
            return true;
        }

        var errors = new FieldErrors();
        errors.Add("id", ValidationMessages.InvalidUuid);
        problem = Problems.BadRequest(context, errors);
        return false;
    }

    public static bool TryParsePaging(HttpContext context, out int page, out int pageSize, out IResult? problem)
    {
        var errors = new FieldErrors();
        page = 1;
        pageSize = 20;

        var query = context.Request.Query;
        if (query.TryGetValue("page", out var rawPage) && !(TryParseInt(rawPage.ToString(), out page) && page >= 1))
        {
            errors.Add("page", ValidationMessages.PageInvalid);
        }

        if (query.TryGetValue("pageSize", out var rawPageSize)
            && !(TryParseInt(rawPageSize.ToString(), out pageSize) && pageSize is >= 1 and <= 100))
        {
            errors.Add("pageSize", ValidationMessages.PageSizeInvalid);
        }

        problem = errors.IsEmpty ? null : Problems.BadRequest(context, errors);
        return problem is null;
    }

    /// <summary>
    /// Checks the content type, parses the body as a JSON object, then runs both validation phases.
    /// </summary>
    public static async Task<(TodoItemRequest? Request, IResult? Problem)> ReadBodyAsync(
        HttpContext context,
        IValidator<TodoItemRequest> validator,
        bool titleRequired,
        bool allowMergePatch,
        CancellationToken cancellationToken)
    {
        if (!IsSupportedContentType(context.Request.ContentType, allowMergePatch))
        {
            return (null, Problems.UnsupportedMediaType(context));
        }

        JsonDocument document;
        try
        {
            document = await JsonDocument.ParseAsync(context.Request.Body, default, cancellationToken);
        }
        catch (JsonException)
        {
            return (null, Problems.InvalidJson(context));
        }

        using (document)
        {
            if (document.RootElement.ValueKind != JsonValueKind.Object)
            {
                return (null, Problems.NotAnObject(context));
            }

            var errors = new FieldErrors();
            var request = TodoItemRequestReader.Read(document.RootElement, titleRequired, errors);
            var result = await validator.ValidateAsync(request, cancellationToken);
            foreach (var failure in result.Errors)
            {
                errors.Add(failure.PropertyName, failure.ErrorMessage);
            }

            return errors.IsEmpty ? (request, null) : (null, Problems.Validation(context, errors));
        }
    }

    private static bool IsSupportedContentType(string? contentType, bool allowMergePatch)
    {
        if (!MediaTypeHeaderValue.TryParse(contentType, out var mediaType))
        {
            return false;
        }

        var type = mediaType.MediaType.Value;
        return string.Equals(type, JsonMediaType, StringComparison.OrdinalIgnoreCase)
            || (allowMergePatch && string.Equals(type, MergePatchMediaType, StringComparison.OrdinalIgnoreCase));
    }

    /// <summary>ASCII digits only: no sign, no whitespace, no decimal point.</summary>
    private static bool TryParseInt(string raw, out int value)
    {
        value = 0;
        return raw.Length > 0 && raw.All(char.IsAsciiDigit) && int.TryParse(raw, out value);
    }
}
