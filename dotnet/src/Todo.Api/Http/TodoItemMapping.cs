using System.Globalization;
using Todo.Application;
using Todo.Domain;

namespace Todo.Api.Http;

/// <summary>Maps between API DTOs and the domain/application models.</summary>
public static class TodoItemMapping
{
    public static TodoItemResponse ToResponse(TodoItem item) => new(
        item.Id.ToString("D"),
        item.Title,
        item.Description,
        FormatPriority(item.Priority),
        item.IsCompleted,
        item.DueDate?.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
        FormatTimestamp(item.CreatedAt),
        FormatTimestamp(item.UpdatedAt));

    public static TodoItemPageResponse ToResponse(PagedResult<TodoItem> page) => new(
        page.Items.Select(ToResponse).ToList(),
        page.Page,
        page.PageSize,
        page.TotalItems,
        page.TotalPages);

    /// <summary>A validated create/replace body. Left-out fields take their defaults.</summary>
    public static TodoItemDetails ToDetails(TodoItemRequest request) => new(
        request.Title.Value,
        request.Description.GetValueOrDefault(null),
        request.Priority.HasValue ? ParsePriority(request.Priority.Value) : TodoItemDetails.DefaultPriority,
        request.IsCompleted.GetValueOrDefault(TodoItemDetails.DefaultIsCompleted),
        ParseDate(request.DueDate.GetValueOrDefault(null)));

    /// <summary>A validated merge-patch body. Left-out fields stay unset.</summary>
    public static TodoItemPatch ToPatch(TodoItemRequest request) => new(
        request.Title,
        request.Description,
        request.Priority.HasValue ? Maybe.Of(ParsePriority(request.Priority.Value)) : Maybe.Unset<Priority>(),
        request.IsCompleted,
        request.DueDate.HasValue ? Maybe.Of(ParseDate(request.DueDate.Value)) : Maybe.Unset<DateOnly?>());

    public static bool TryParsePriority(string value, out Priority priority)
    {
        (var ok, priority) = value switch
        {
            "low" => (true, Priority.Low),
            "medium" => (true, Priority.Medium),
            "high" => (true, Priority.High),
            _ => (false, default),
        };
        return ok;
    }

    private static Priority ParsePriority(string value) =>
        TryParsePriority(value, out var priority) ? priority : throw new ArgumentException($"Invalid priority '{value}'.", nameof(value));

    private static DateOnly? ParseDate(string? value) =>
        value is null ? null
        : TodoItemRequestValidator.TryParseDate(value, out var date) ? date
        : throw new ArgumentException($"Invalid date '{value}'.", nameof(value));

    private static string FormatPriority(Priority priority) => priority switch
    {
        Priority.Low => "low",
        Priority.Medium => "medium",
        Priority.High => "high",
        _ => throw new ArgumentOutOfRangeException(nameof(priority), priority, null),
    };

    /// <summary>UTC, exactly 3 decimal places for milliseconds, 'Z' suffix.</summary>
    private static string FormatTimestamp(DateTimeOffset value) =>
        value.UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", CultureInfo.InvariantCulture);
}
