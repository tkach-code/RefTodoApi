using Microsoft.EntityFrameworkCore;
using Todo.Application;

namespace Todo.Infrastructure.Persistence;

internal sealed class DatabaseHealthProbe(TodoDbContext db) : IHealthProbe
{
    public async Task<bool> IsHealthyAsync(CancellationToken cancellationToken)
    {
        try
        {
            return await db.Database.CanConnectAsync(cancellationToken);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            return false;
        }
    }
}
