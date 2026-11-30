using Todo.Domain;

namespace Todo.Infrastructure.Persistence;

/// <summary>Maps between the database row model and the domain entity.</summary>
internal static class TodoItemRecordMapper
{
    public static TodoItem ToDomain(TodoItemRecord record) => TodoItem.Restore(
        record.Id,
        new TodoItemDetails(
            record.Title,
            record.Description,
            ParsePriority(record.Priority),
            record.IsCompleted,
            record.DueDate),
        record.CreatedAt,
        record.UpdatedAt);

    public static TodoItemRecord ToRecord(TodoItem item) => new()
    {
        Id = item.Id,
        Title = item.Title,
        Description = item.Description,
        Priority = FormatPriority(item.Priority),
        IsCompleted = item.IsCompleted,
        DueDate = item.DueDate,
        CreatedAt = item.CreatedAt,
        UpdatedAt = item.UpdatedAt,
    };

    public static string FormatPriority(Priority priority) => priority switch
    {
        Priority.Low => "low",
        Priority.Medium => "medium",
        Priority.High => "high",
        _ => throw new ArgumentOutOfRangeException(nameof(priority), priority, null),
    };

    private static Priority ParsePriority(string value) => value switch
    {
        "low" => Priority.Low,
        "medium" => Priority.Medium,
        "high" => Priority.High,
        _ => throw new InvalidOperationException($"Unknown priority '{value}' in the database."),
    };
}
