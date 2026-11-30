using Todo.Domain;

namespace Todo.Application;

/// <summary>A partial update: only fields that are set change.</summary>
public sealed record TodoItemPatch(
    Maybe<string> Title,
    Maybe<string?> Description,
    Maybe<Priority> Priority,
    Maybe<bool> IsCompleted,
    Maybe<DateOnly?> DueDate)
{
    public TodoItemDetails ApplyTo(TodoItemDetails current) => new(
        Title.GetValueOrDefault(current.Title),
        Description.GetValueOrDefault(current.Description),
        Priority.GetValueOrDefault(current.Priority),
        IsCompleted.GetValueOrDefault(current.IsCompleted),
        DueDate.GetValueOrDefault(current.DueDate));
}
