using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Npgsql;
using Todo.Application;
using Todo.Infrastructure.Persistence;

namespace Todo.Infrastructure;

public static class DependencyInjection
{
    /// <param name="databaseUrl">A URL like <c>postgres://user:password@host:5432/database</c>.</param>
    public static IServiceCollection AddInfrastructure(this IServiceCollection services, string databaseUrl)
    {
        var connectionString = ToNpgsqlConnectionString(databaseUrl);
        services.AddDbContext<TodoDbContext>(options => options.UseNpgsql(connectionString));
        services.AddScoped<ITodoItemRepository, EfTodoItemRepository>();
        services.AddScoped<IHealthProbe, DatabaseHealthProbe>();
        return services;
    }

    /// <summary>
    /// Npgsql takes key=value connection strings, not the postgres:// URLs every other stack in this
    /// repo uses for DATABASE_URL, so the URL is translated here.
    /// </summary>
    public static string ToNpgsqlConnectionString(string databaseUrl)
    {
        var uri = new Uri(databaseUrl);
        if (uri.Scheme is not ("postgres" or "postgresql"))
        {
            throw new ArgumentException("DATABASE_URL must start with postgres:// or postgresql://.", nameof(databaseUrl));
        }

        var userInfo = uri.UserInfo.Split(':', 2);
        var builder = new NpgsqlConnectionStringBuilder
        {
            Host = uri.Host,
            Port = uri.IsDefaultPort || uri.Port <= 0 ? 5432 : uri.Port,
            Database = Uri.UnescapeDataString(uri.AbsolutePath.TrimStart('/')),
            Username = Uri.UnescapeDataString(userInfo[0]),
            Password = userInfo.Length > 1 ? Uri.UnescapeDataString(userInfo[1]) : null,
        };
        return builder.ConnectionString;
    }
}
