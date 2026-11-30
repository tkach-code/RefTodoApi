namespace Todo.Domain;

/// <summary>The fields of a todo item a consumer controls (everything except id and timestamps).</summary>
public sealed record TodoItemDetails(
    string Title,
    string? Description,
    Priority Priority,
    bool IsCompleted,
    DateOnly? DueDate)
{
    public const Priority DefaultPriority = Priority.Medium;
    public const bool DefaultIsCompleted = false;
}
