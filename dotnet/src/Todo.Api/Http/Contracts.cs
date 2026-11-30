using Todo.Application;

namespace Todo.Api.Http;

// Response DTOs. Timestamps and dates are pre-formatted strings so the wire format is exactly the
// contract's (3 decimal places for milliseconds, 'Z'), independent of serializer defaults.

public sealed record TodoItemResponse(
    string Id,
    string Title,
    string? Description,
    string Priority,
    bool IsCompleted,
    string? DueDate,
    string CreatedAt,
    string UpdatedAt);

public sealed record TodoItemPageResponse(
    IReadOnlyList<TodoItemResponse> Items,
    int Page,
    int PageSize,
    int TotalItems,
    int TotalPages);

public sealed record HealthResponse(string Status);

/// <summary>
/// A request body after its JSON shape has been checked: every field is either left out or holds a
/// value of the right JSON type. Value rules (length, allowed values, date format) are checked by
/// <see cref="TodoItemRequestValidator"/>.
/// </summary>
public sealed record TodoItemRequest(
    Maybe<string> Title,
    Maybe<string?> Description,
    Maybe<string> Priority,
    Maybe<bool> IsCompleted,
    Maybe<string?> DueDate);

// Documentation-only shapes for the generated OpenAPI document. Bodies are not bound to these types:
// they are read as raw JSON first (see TodoItemRequestReader) so type errors, unknown fields and
// "left out vs null" can be reported exactly as the contract requires.

/// <summary>Body for create (POST) and replace (PUT).</summary>
public sealed record TodoItemWriteBody(
    string Title,
    string? Description = null,
    string Priority = "medium",
    bool IsCompleted = false,
    string? DueDate = null);

/// <summary>JSON Merge Patch body: every field is optional; null clears description and dueDate.</summary>
public sealed record TodoItemPatchBody(
    string? Title,
    string? Description,
    string? Priority,
    bool? IsCompleted,
    string? DueDate);
