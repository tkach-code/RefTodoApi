using Microsoft.EntityFrameworkCore;

namespace Todo.Infrastructure.Persistence;

/// <summary>
/// Maps the existing <c>todo_items</c> table. There are no EF migrations: the schema lives in
/// db/init/01-schema.sql and must be kept in sync by hand (ADR-0003).
/// </summary>
public sealed class TodoDbContext(DbContextOptions<TodoDbContext> options) : DbContext(options)
{
    public DbSet<TodoItemRecord> TodoItems => Set<TodoItemRecord>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        var item = modelBuilder.Entity<TodoItemRecord>();
        item.ToTable("todo_items");
        item.HasKey(x => x.Id);
        item.Property(x => x.Id).HasColumnName("id").ValueGeneratedNever();
        item.Property(x => x.Title).HasColumnName("title");
        item.Property(x => x.Description).HasColumnName("description");
        item.Property(x => x.Priority).HasColumnName("priority");
        item.Property(x => x.IsCompleted).HasColumnName("is_completed");
        item.Property(x => x.DueDate).HasColumnName("due_date");
        item.Property(x => x.CreatedAt).HasColumnName("created_at");
        item.Property(x => x.UpdatedAt).HasColumnName("updated_at");
    }
}
