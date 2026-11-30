using Microsoft.Extensions.DependencyInjection;

namespace Todo.Application;

public static class DependencyInjection
{
    public static IServiceCollection AddApplication(this IServiceCollection services)
    {
        services.AddSingleton(TimeProvider.System);
        services.AddScoped<ListTodoItems>();
        services.AddScoped<GetTodoItem>();
        services.AddScoped<CreateTodoItem>();
        services.AddScoped<ReplaceTodoItem>();
        services.AddScoped<PatchTodoItem>();
        services.AddScoped<DeleteTodoItem>();
        return services;
    }
}
