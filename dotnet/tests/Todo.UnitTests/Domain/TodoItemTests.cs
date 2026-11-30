using Todo.Domain;

namespace Todo.UnitTests.Domain;

public class TodoItemTests
{
    private static readonly DateTimeOffset Now = new(2026, 11, 30, 12, 0, 0, 123, TimeSpan.Zero);

    private static TodoItemDetails Details(string title = "Buy milk") =>
        new(title, null, Priority.Medium, false, null);

    [Fact]
    public void Create_trims_the_title()
    {
        var item = TodoItem.Create(Guid.NewGuid(), Details("  \t Buy milk \n "), Now);

        Assert.Equal("Buy milk", item.Title);
    }

    [Fact]
    public void Create_keeps_the_description_as_given()
    {
        var item = TodoItem.Create(Guid.NewGuid(), Details() with { Description = "  spaced  " }, Now);

        Assert.Equal("  spaced  ", item.Description);
    }

    [Fact]
    public void Create_sets_both_timestamps_truncated_to_milliseconds_in_utc()
    {
        var precise = new DateTimeOffset(2026, 11, 30, 14, 0, 0, TimeSpan.FromHours(2)).AddTicks(1_239_999);

        var item = TodoItem.Create(Guid.NewGuid(), Details(), precise);

        var expected = new DateTimeOffset(2026, 11, 30, 12, 0, 0, 123, TimeSpan.Zero);
        Assert.Equal(expected, item.CreatedAt);
        Assert.Equal(TimeSpan.Zero, item.CreatedAt.Offset);
        Assert.Equal(item.CreatedAt, item.UpdatedAt);
    }

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    [InlineData("  ")] // no-break space, em space: Unicode White_Space
    public void Create_rejects_a_title_that_is_empty_after_trimming(string title)
    {
        Assert.Throws<DomainValidationException>(() => TodoItem.Create(Guid.NewGuid(), Details(title), Now));
    }

    [Fact]
    public void Title_length_counts_code_points_not_utf16_units()
    {
        var twoHundredEmoji = string.Concat(Enumerable.Repeat("\U0001F600", 200));
        Assert.Equal(400, twoHundredEmoji.Length);

        var item = TodoItem.Create(Guid.NewGuid(), Details(twoHundredEmoji), Now);

        Assert.Equal(twoHundredEmoji, item.Title);
        Assert.Throws<DomainValidationException>(
            () => TodoItem.Create(Guid.NewGuid(), Details(twoHundredEmoji + "\U0001F600"), Now));
    }

    [Fact]
    public void Description_longer_than_2000_code_points_is_rejected()
    {
        var details = Details() with { Description = new string('d', 2001) };

        Assert.Throws<DomainValidationException>(() => TodoItem.Create(Guid.NewGuid(), details, Now));
    }

    [Fact]
    public void Update_replaces_fields_and_bumps_only_updatedAt()
    {
        var item = TodoItem.Create(Guid.NewGuid(), Details(), Now);
        var later = Now.AddMinutes(5);

        item.Update(new TodoItemDetails(" New ", "desc", Priority.High, true, new DateOnly(2027, 1, 1)), later);

        Assert.Equal("New", item.Title);
        Assert.Equal("desc", item.Description);
        Assert.Equal(Priority.High, item.Priority);
        Assert.True(item.IsCompleted);
        Assert.Equal(new DateOnly(2027, 1, 1), item.DueDate);
        Assert.Equal(Now, item.CreatedAt);
        Assert.Equal(later, item.UpdatedAt);
    }

    [Fact]
    public void Update_with_invalid_details_changes_nothing()
    {
        var item = TodoItem.Create(Guid.NewGuid(), Details(), Now);

        Assert.Throws<DomainValidationException>(() => item.Update(Details(""), Now.AddMinutes(1)));

        Assert.Equal("Buy milk", item.Title);
        Assert.Equal(Now, item.UpdatedAt);
    }
}
