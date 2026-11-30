using FluentValidation;
using Todo.Application;

namespace Todo.Api.Http;

public static class TodoItemEndpoints
{
    public static IEndpointRouteBuilder MapTodoItemEndpoints(this IEndpointRouteBuilder app)
    {
        // {id} is a plain string on purpose: a {id:guid} constraint would turn a malformed id into a
        // route miss (404), but the contract wants 400 "must be a valid UUID".
        var todos = app.MapGroup("/api/v1/todos").WithTags("Todo items");

        todos.MapGet("", List)
            .WithName("listTodoItems").WithSummary("List todo items, one page at a time")
            .Produces<TodoItemPageResponse>()
            .Produces<ProblemResponse>(StatusCodes.Status400BadRequest, Problems.ContentType);

        todos.MapPost("", Create)
            .WithName("createTodoItem").WithSummary("Create a todo item")
            .Accepts<TodoItemWriteBody>("application/json")
            .Produces<TodoItemResponse>(StatusCodes.Status201Created)
            .Produces<ProblemResponse>(StatusCodes.Status400BadRequest, Problems.ContentType)
            .Produces<ProblemResponse>(StatusCodes.Status415UnsupportedMediaType, Problems.ContentType)
            .Produces<ProblemResponse>(StatusCodes.Status422UnprocessableEntity, Problems.ContentType);

        todos.MapGet("{id}", Get)
            .WithName("getTodoItem").WithSummary("Get one todo item")
            .Produces<TodoItemResponse>()
            .Produces<ProblemResponse>(StatusCodes.Status400BadRequest, Problems.ContentType)
            .Produces<ProblemResponse>(StatusCodes.Status404NotFound, Problems.ContentType);

        todos.MapPut("{id}", Replace)
            .WithName("replaceTodoItem").WithSummary("Replace a todo item")
            .Accepts<TodoItemWriteBody>("application/json")
            .Produces<TodoItemResponse>()
            .Produces<ProblemResponse>(StatusCodes.Status400BadRequest, Problems.ContentType)
            .Produces<ProblemResponse>(StatusCodes.Status404NotFound, Problems.ContentType)
            .Produces<ProblemResponse>(StatusCodes.Status415UnsupportedMediaType, Problems.ContentType)
            .Produces<ProblemResponse>(StatusCodes.Status422UnprocessableEntity, Problems.ContentType);

        todos.MapPatch("{id}", Patch)
            .WithName("patchTodoItem").WithSummary("Partially update a todo item (JSON Merge Patch)")
            .Accepts<TodoItemPatchBody>("application/merge-patch+json", "application/json")
            .Produces<TodoItemResponse>()
            .Produces<ProblemResponse>(StatusCodes.Status400BadRequest, Problems.ContentType)
            .Produces<ProblemResponse>(StatusCodes.Status404NotFound, Problems.ContentType)
            .Produces<ProblemResponse>(StatusCodes.Status415UnsupportedMediaType, Problems.ContentType)
            .Produces<ProblemResponse>(StatusCodes.Status422UnprocessableEntity, Problems.ContentType);

        todos.MapDelete("{id}", Delete)
            .WithName("deleteTodoItem").WithSummary("Delete a todo item")
            .Produces(StatusCodes.Status204NoContent)
            .Produces<ProblemResponse>(StatusCodes.Status400BadRequest, Problems.ContentType)
            .Produces<ProblemResponse>(StatusCodes.Status404NotFound, Problems.ContentType);

        return app;
    }

    private static async Task<IResult> List(HttpContext context, ListTodoItems useCase, CancellationToken ct)
    {
        if (!RequestGuards.TryParsePaging(context, out var page, out var pageSize, out var problem))
        {
            return problem!;
        }

        var result = await useCase.ExecuteAsync(page, pageSize, ct);
        return Results.Json(TodoItemMapping.ToResponse(result));
    }

    private static async Task<IResult> Get(HttpContext context, string id, GetTodoItem useCase, CancellationToken ct)
    {
        if (!RequestGuards.TryParseId(context, id, out var todoId, out var problem))
        {
            return problem!;
        }

        var item = await useCase.ExecuteAsync(todoId, ct);
        return item is null
            ? Problems.TodoItemNotFound(context, todoId)
            : Results.Json(TodoItemMapping.ToResponse(item));
    }

    private static async Task<IResult> Create(
        HttpContext context, CreateTodoItem useCase, IValidator<TodoItemRequest> validator, CancellationToken ct)
    {
        var (request, problem) = await RequestGuards.ReadBodyAsync(
            context, validator, titleRequired: true, allowMergePatch: false, ct);
        if (problem is not null)
        {
            return problem;
        }

        var item = await useCase.ExecuteAsync(TodoItemMapping.ToDetails(request!), ct);
        return Results.Created($"/api/v1/todos/{item.Id:D}", TodoItemMapping.ToResponse(item));
    }

    private static async Task<IResult> Replace(
        HttpContext context, string id, ReplaceTodoItem useCase, IValidator<TodoItemRequest> validator, CancellationToken ct)
    {
        if (!RequestGuards.TryParseId(context, id, out var todoId, out var idProblem))
        {
            return idProblem!;
        }

        var (request, problem) = await RequestGuards.ReadBodyAsync(
            context, validator, titleRequired: true, allowMergePatch: false, ct);
        if (problem is not null)
        {
            return problem;
        }

        var item = await useCase.ExecuteAsync(todoId, TodoItemMapping.ToDetails(request!), ct);
        return item is null
            ? Problems.TodoItemNotFound(context, todoId)
            : Results.Json(TodoItemMapping.ToResponse(item));
    }

    private static async Task<IResult> Patch(
        HttpContext context, string id, PatchTodoItem useCase, IValidator<TodoItemRequest> validator, CancellationToken ct)
    {
        if (!RequestGuards.TryParseId(context, id, out var todoId, out var idProblem))
        {
            return idProblem!;
        }

        var (request, problem) = await RequestGuards.ReadBodyAsync(
            context, validator, titleRequired: false, allowMergePatch: true, ct);
        if (problem is not null)
        {
            return problem;
        }

        var item = await useCase.ExecuteAsync(todoId, TodoItemMapping.ToPatch(request!), ct);
        return item is null
            ? Problems.TodoItemNotFound(context, todoId)
            : Results.Json(TodoItemMapping.ToResponse(item));
    }

    private static async Task<IResult> Delete(HttpContext context, string id, DeleteTodoItem useCase, CancellationToken ct)
    {
        if (!RequestGuards.TryParseId(context, id, out var todoId, out var problem))
        {
            return problem!;
        }

        return await useCase.ExecuteAsync(todoId, ct)
            ? Results.NoContent()
            : Problems.TodoItemNotFound(context, todoId);
    }
}
