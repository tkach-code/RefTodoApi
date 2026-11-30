using Todo.Domain;

namespace Todo.Application;

/// <summary>Storage for todo items. Implemented by the infrastructure layer.</summary>
public interface ITodoItemRepository
{
    /// <summary>Items ordered newest first (createdAt desc, then id desc), plus the total count.</summary>
    Task<(IReadOnlyList<TodoItem> Items, int TotalItems)> ListAsync(
        long offset, int limit, CancellationToken cancellationToken);

    Task<TodoItem?> GetAsync(Guid id, CancellationToken cancellationToken);

    Task AddAsync(TodoItem item, CancellationToken cancellationToken);

    Task UpdateAsync(TodoItem item, CancellationToken cancellationToken);

    /// <returns><c>false</c> when no item had that id.</returns>
    Task<bool> DeleteAsync(Guid id, CancellationToken cancellationToken);
}

/// <summary>Whether the storage behind the application is reachable.</summary>
public interface IHealthProbe
{
    Task<bool> IsHealthyAsync(CancellationToken cancellationToken);
}
