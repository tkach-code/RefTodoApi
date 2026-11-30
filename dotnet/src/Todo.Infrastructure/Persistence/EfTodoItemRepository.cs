using Microsoft.EntityFrameworkCore;
using Todo.Application;
using Todo.Domain;

namespace Todo.Infrastructure.Persistence;

internal sealed class EfTodoItemRepository(TodoDbContext db) : ITodoItemRepository
{
    public async Task<(IReadOnlyList<TodoItem> Items, int TotalItems)> ListAsync(
        long offset, int limit, CancellationToken cancellationToken)
    {
        var total = await db.TodoItems.CountAsync(cancellationToken);
        if (offset >= total)
        {
            return ([], total);
        }

        var records = await db.TodoItems
            .AsNoTracking()
            .OrderByDescending(x => x.CreatedAt)
            .ThenByDescending(x => x.Id)
            .Skip((int)offset)
            .Take(limit)
            .ToListAsync(cancellationToken);

        return (records.Select(TodoItemRecordMapper.ToDomain).ToList(), total);
    }

    public async Task<TodoItem?> GetAsync(Guid id, CancellationToken cancellationToken)
    {
        var record = await db.TodoItems.AsNoTracking().SingleOrDefaultAsync(x => x.Id == id, cancellationToken);
        return record is null ? null : TodoItemRecordMapper.ToDomain(record);
    }

    public async Task AddAsync(TodoItem item, CancellationToken cancellationToken)
    {
        db.TodoItems.Add(TodoItemRecordMapper.ToRecord(item));
        await db.SaveChangesAsync(cancellationToken);
    }

    public async Task UpdateAsync(TodoItem item, CancellationToken cancellationToken)
    {
        var record = TodoItemRecordMapper.ToRecord(item);
        await db.TodoItems
            .Where(x => x.Id == item.Id)
            .ExecuteUpdateAsync(
                setters => setters
                    .SetProperty(x => x.Title, record.Title)
                    .SetProperty(x => x.Description, record.Description)
                    .SetProperty(x => x.Priority, record.Priority)
                    .SetProperty(x => x.IsCompleted, record.IsCompleted)
                    .SetProperty(x => x.DueDate, record.DueDate)
                    .SetProperty(x => x.UpdatedAt, record.UpdatedAt),
                cancellationToken);
    }

    public async Task<bool> DeleteAsync(Guid id, CancellationToken cancellationToken) =>
        await db.TodoItems.Where(x => x.Id == id).ExecuteDeleteAsync(cancellationToken) > 0;
}
