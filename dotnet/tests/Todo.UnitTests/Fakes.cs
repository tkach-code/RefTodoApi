using Todo.Application;
using Todo.Domain;

namespace Todo.UnitTests;

/// <summary>A clock that only moves when told to.</summary>
internal sealed class FakeClock(DateTimeOffset now) : TimeProvider
{
    public DateTimeOffset Now { get; set; } = now;

    public override DateTimeOffset GetUtcNow() => Now;

    public void Advance(TimeSpan by) => Now += by;
}

/// <summary>In-memory repository with the same ordering rules as the real one.</summary>
internal sealed class FakeTodoItemRepository : ITodoItemRepository
{
    private readonly Dictionary<Guid, TodoItem> _items = [];

    public IReadOnlyCollection<TodoItem> Items => _items.Values;

    public Task<(IReadOnlyList<TodoItem> Items, int TotalItems)> ListAsync(
        long offset, int limit, CancellationToken cancellationToken)
    {
        var page = _items.Values
            .OrderByDescending(x => x.CreatedAt)
            .ThenByDescending(x => x.Id)
            .Skip((int)Math.Min(offset, int.MaxValue))
            .Take(limit)
            .ToList();
        return Task.FromResult<(IReadOnlyList<TodoItem>, int)>((page, _items.Count));
    }

    public Task<TodoItem?> GetAsync(Guid id, CancellationToken cancellationToken) =>
        Task.FromResult(_items.GetValueOrDefault(id));

    public Task AddAsync(TodoItem item, CancellationToken cancellationToken)
    {
        _items.Add(item.Id, item);
        return Task.CompletedTask;
    }

    public Task UpdateAsync(TodoItem item, CancellationToken cancellationToken)
    {
        _items[item.Id] = item;
        return Task.CompletedTask;
    }

    public Task<bool> DeleteAsync(Guid id, CancellationToken cancellationToken) =>
        Task.FromResult(_items.Remove(id));
}
