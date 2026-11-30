using Todo.Application;
using Todo.Domain;

namespace Todo.UnitTests.Application;

public class TodoItemUseCaseTests
{
    private static readonly DateTimeOffset Start = new(2026, 11, 30, 12, 0, 0, TimeSpan.Zero);
    private readonly FakeTodoItemRepository _repository = new();
    private readonly FakeClock _clock = new(Start);

    private static TodoItemDetails Details(string title = "Buy milk") =>
        new(title, "desc", Priority.High, false, new DateOnly(2026, 12, 24));

    private Task<TodoItem> CreateAsync(string title = "Buy milk") =>
        new CreateTodoItem(_repository, _clock).ExecuteAsync(Details(title), CancellationToken.None);

    [Fact]
    public async Task Create_generates_a_uuid_v7_whose_timestamp_is_createdAt()
    {
        var item = await CreateAsync();

        Assert.Equal(7, item.Id.Version);
        Assert.Equal(Start, item.CreatedAt);
        Assert.Single(_repository.Items);
    }

    [Fact]
    public async Task List_returns_newest_first_with_totals()
    {
        for (var i = 0; i < 5; i++)
        {
            await CreateAsync($"Item {i}");
            _clock.Advance(TimeSpan.FromSeconds(1));
        }

        var page = await new ListTodoItems(_repository).ExecuteAsync(page: 2, pageSize: 2, CancellationToken.None);

        Assert.Equal(["Item 2", "Item 1"], page.Items.Select(x => x.Title));
        Assert.Equal(5, page.TotalItems);
        Assert.Equal(3, page.TotalPages);
    }

    [Fact]
    public async Task List_past_the_last_page_is_empty_not_an_error()
    {
        await CreateAsync();

        var page = await new ListTodoItems(_repository).ExecuteAsync(page: 9, pageSize: 20, CancellationToken.None);

        Assert.Empty(page.Items);
        Assert.Equal(1, page.TotalPages);
    }

    [Fact]
    public void Total_pages_is_zero_without_items()
    {
        Assert.Equal(0, new PagedResult<TodoItem>([], 1, 20, 0).TotalPages);
    }

    [Theory]
    [InlineData(0, 20)]
    [InlineData(1, 0)]
    [InlineData(1, 101)]
    public async Task List_rejects_out_of_range_paging(int page, int pageSize)
    {
        await Assert.ThrowsAsync<ArgumentOutOfRangeException>(
            () => new ListTodoItems(_repository).ExecuteAsync(page, pageSize, CancellationToken.None));
    }

    [Fact]
    public async Task Replace_overwrites_every_field_and_keeps_createdAt()
    {
        var item = await CreateAsync();
        _clock.Advance(TimeSpan.FromMinutes(1));

        var replaced = await new ReplaceTodoItem(_repository, _clock).ExecuteAsync(
            item.Id, new TodoItemDetails("Replaced", null, Priority.Medium, false, null), CancellationToken.None);

        Assert.NotNull(replaced);
        Assert.Equal("Replaced", replaced.Title);
        Assert.Null(replaced.Description);
        Assert.Null(replaced.DueDate);
        Assert.Equal(Start, replaced.CreatedAt);
        Assert.Equal(Start.AddMinutes(1), replaced.UpdatedAt);
    }

    [Fact]
    public async Task Replace_of_an_unknown_id_returns_null_and_creates_nothing()
    {
        var result = await new ReplaceTodoItem(_repository, _clock).ExecuteAsync(
            Guid.NewGuid(), Details(), CancellationToken.None);

        Assert.Null(result);
        Assert.Empty(_repository.Items);
    }

    [Fact]
    public async Task Patch_changes_only_the_fields_that_are_set()
    {
        var item = await CreateAsync();
        var patch = new TodoItemPatch(
            Maybe.Unset<string>(),
            Maybe.Unset<string?>(),
            Maybe.Unset<Priority>(),
            Maybe.Of(true),
            Maybe.Unset<DateOnly?>());

        var patched = await new PatchTodoItem(_repository, _clock).ExecuteAsync(item.Id, patch, CancellationToken.None);

        Assert.NotNull(patched);
        Assert.True(patched.IsCompleted);
        Assert.Equal("Buy milk", patched.Title);
        Assert.Equal("desc", patched.Description);
        Assert.Equal(Priority.High, patched.Priority);
        Assert.Equal(new DateOnly(2026, 12, 24), patched.DueDate);
    }

    [Fact]
    public async Task Patch_with_explicit_null_clears_optional_fields()
    {
        var item = await CreateAsync();
        var patch = new TodoItemPatch(
            Maybe.Unset<string>(),
            Maybe.Of<string?>(null),
            Maybe.Unset<Priority>(),
            Maybe.Unset<bool>(),
            Maybe.Of<DateOnly?>(null));

        var patched = await new PatchTodoItem(_repository, _clock).ExecuteAsync(item.Id, patch, CancellationToken.None);

        Assert.NotNull(patched);
        Assert.Null(patched.Description);
        Assert.Null(patched.DueDate);
        Assert.Equal("Buy milk", patched.Title);
    }

    [Fact]
    public async Task Empty_patch_still_bumps_updatedAt()
    {
        var item = await CreateAsync();
        _clock.Advance(TimeSpan.FromSeconds(3));
        var empty = new TodoItemPatch(
            Maybe.Unset<string>(), Maybe.Unset<string?>(), Maybe.Unset<Priority>(), Maybe.Unset<bool>(), Maybe.Unset<DateOnly?>());

        var patched = await new PatchTodoItem(_repository, _clock).ExecuteAsync(item.Id, empty, CancellationToken.None);

        Assert.NotNull(patched);
        Assert.Equal(Start.AddSeconds(3), patched.UpdatedAt);
        Assert.Equal(Start, patched.CreatedAt);
    }

    [Fact]
    public async Task Delete_reports_whether_the_item_existed()
    {
        var item = await CreateAsync();
        var delete = new DeleteTodoItem(_repository);

        Assert.True(await delete.ExecuteAsync(item.Id, CancellationToken.None));
        Assert.False(await delete.ExecuteAsync(item.Id, CancellationToken.None));
        Assert.Null(await new GetTodoItem(_repository).ExecuteAsync(item.Id, CancellationToken.None));
    }
}
