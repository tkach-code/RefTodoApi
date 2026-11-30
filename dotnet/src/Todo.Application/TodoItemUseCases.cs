using Todo.Domain;

namespace Todo.Application;

/// <summary>Lists todo items one page at a time.</summary>
public sealed class ListTodoItems(ITodoItemRepository repository)
{
    public const int MaxPageSize = 100;

    public async Task<PagedResult<TodoItem>> ExecuteAsync(int page, int pageSize, CancellationToken ct)
    {
        ArgumentOutOfRangeException.ThrowIfLessThan(page, 1);
        ArgumentOutOfRangeException.ThrowIfLessThan(pageSize, 1);
        ArgumentOutOfRangeException.ThrowIfGreaterThan(pageSize, MaxPageSize);

        var offset = (page - 1L) * pageSize;
        var (items, total) = await repository.ListAsync(offset, pageSize, ct);
        return new PagedResult<TodoItem>(items, page, pageSize, total);
    }
}

/// <summary>Gets one todo item.</summary>
public sealed class GetTodoItem(ITodoItemRepository repository)
{
    /// <returns><c>null</c> when there is no such item.</returns>
    public Task<TodoItem?> ExecuteAsync(Guid id, CancellationToken ct) => repository.GetAsync(id, ct);
}

/// <summary>Creates a todo item; the id (UUIDv7) and timestamps are generated here.</summary>
public sealed class CreateTodoItem(ITodoItemRepository repository, TimeProvider clock)
{
    public async Task<TodoItem> ExecuteAsync(TodoItemDetails details, CancellationToken ct)
    {
        var now = TodoItem.ToStoredTimestamp(clock.GetUtcNow());
        var item = TodoItem.Create(Guid.CreateVersion7(now), details, now);
        await repository.AddAsync(item, ct);
        return item;
    }
}

/// <summary>Replaces every consumer-controlled field of an existing todo item. Never creates.</summary>
public sealed class ReplaceTodoItem(ITodoItemRepository repository, TimeProvider clock)
{
    /// <returns><c>null</c> when there is no such item.</returns>
    public async Task<TodoItem?> ExecuteAsync(Guid id, TodoItemDetails details, CancellationToken ct)
    {
        var item = await repository.GetAsync(id, ct);
        if (item is null)
        {
            return null;
        }

        item.Update(details, clock.GetUtcNow());
        await repository.UpdateAsync(item, ct);
        return item;
    }
}

/// <summary>Changes only the fields a patch sets. An empty patch still bumps updatedAt.</summary>
public sealed class PatchTodoItem(ITodoItemRepository repository, TimeProvider clock)
{
    /// <returns><c>null</c> when there is no such item.</returns>
    public async Task<TodoItem?> ExecuteAsync(Guid id, TodoItemPatch patch, CancellationToken ct)
    {
        var item = await repository.GetAsync(id, ct);
        if (item is null)
        {
            return null;
        }

        item.Update(patch.ApplyTo(item.Details), clock.GetUtcNow());
        await repository.UpdateAsync(item, ct);
        return item;
    }
}

/// <summary>Deletes a todo item.</summary>
public sealed class DeleteTodoItem(ITodoItemRepository repository)
{
    /// <returns><c>false</c> when there is no such item.</returns>
    public Task<bool> ExecuteAsync(Guid id, CancellationToken ct) => repository.DeleteAsync(id, ct);
}
