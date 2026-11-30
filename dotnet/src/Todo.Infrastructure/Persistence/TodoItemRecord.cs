namespace Todo.Infrastructure.Persistence;

/// <summary>Database row model for the <c>todo_items</c> table (schema owned by db/init, see ADR-0003).</summary>
public sealed class TodoItemRecord
{
    public Guid Id { get; set; }

    public required string Title { get; set; }

    public string? Description { get; set; }

    /// <summary>Stored as text: 'low' | 'medium' | 'high' (CHECK constraint in the schema).</summary>
    public required string Priority { get; set; }

    public bool IsCompleted { get; set; }

    public DateOnly? DueDate { get; set; }

    public DateTimeOffset CreatedAt { get; set; }

    public DateTimeOffset UpdatedAt { get; set; }
}
