namespace Todo.Domain;

/// <summary>A single task a consumer wants to track.</summary>
public sealed class TodoItem
{
    public const int TitleMaxLength = 200;
    public const int DescriptionMaxLength = 2000;

    private TodoItem(
        Guid id,
        TodoItemDetails details,
        DateTimeOffset createdAt,
        DateTimeOffset updatedAt)
    {
        Id = id;
        Title = details.Title;
        Description = details.Description;
        Priority = details.Priority;
        IsCompleted = details.IsCompleted;
        DueDate = details.DueDate;
        CreatedAt = createdAt;
        UpdatedAt = updatedAt;
    }

    public Guid Id { get; }

    public string Title { get; private set; }

    public string? Description { get; private set; }

    public Priority Priority { get; private set; }

    public bool IsCompleted { get; private set; }

    public DateOnly? DueDate { get; private set; }

    public DateTimeOffset CreatedAt { get; }

    public DateTimeOffset UpdatedAt { get; private set; }

    public TodoItemDetails Details => new(Title, Description, Priority, IsCompleted, DueDate);

    /// <summary>Creates a new todo item. Timestamps are truncated to milliseconds and stored as UTC.</summary>
    public static TodoItem Create(Guid id, TodoItemDetails details, DateTimeOffset now)
    {
        var timestamp = ToStoredTimestamp(now);
        return new TodoItem(id, Normalize(details), timestamp, timestamp);
    }

    /// <summary>Rebuilds a todo item that was already stored. No rules are re-applied.</summary>
    public static TodoItem Restore(
        Guid id,
        TodoItemDetails details,
        DateTimeOffset createdAt,
        DateTimeOffset updatedAt) => new(id, details, createdAt, updatedAt);

    /// <summary>Replaces every consumer-controlled field and bumps <see cref="UpdatedAt"/>.</summary>
    public void Update(TodoItemDetails details, DateTimeOffset now)
    {
        var normalized = Normalize(details);
        Title = normalized.Title;
        Description = normalized.Description;
        Priority = normalized.Priority;
        IsCompleted = normalized.IsCompleted;
        DueDate = normalized.DueDate;
        UpdatedAt = ToStoredTimestamp(now);
    }

    /// <summary>
    /// The contract exposes milliseconds only. Truncating before saving means a value read back
    /// from the database is identical to the one returned when it was written.
    /// </summary>
    public static DateTimeOffset ToStoredTimestamp(DateTimeOffset value)
    {
        var utc = value.ToUniversalTime();
        return new DateTimeOffset(utc.Ticks - (utc.Ticks % TimeSpan.TicksPerMillisecond), TimeSpan.Zero);
    }

    private static TodoItemDetails Normalize(TodoItemDetails details)
    {
        var title = TodoText.Trim(details.Title);
        if (title.Length == 0)
        {
            throw new DomainValidationException("Title must not be empty.");
        }

        if (TodoText.Length(title) > TitleMaxLength)
        {
            throw new DomainValidationException($"Title must be at most {TitleMaxLength} characters.");
        }

        if (details.Description is not null && TodoText.Length(details.Description) > DescriptionMaxLength)
        {
            throw new DomainValidationException(
                $"Description must be at most {DescriptionMaxLength} characters.");
        }

        if (!Enum.IsDefined(details.Priority))
        {
            throw new DomainValidationException("Priority is not defined.");
        }

        return details with { Title = title };
    }
}
