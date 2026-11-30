using System.Globalization;
using System.Text.RegularExpressions;
using FluentValidation;
using Todo.Domain;

namespace Todo.Api.Http;

/// <summary>
/// Phase 2 of body validation: value rules for fields whose JSON shape was already accepted by
/// <see cref="TodoItemRequestReader"/>. One message per field: each rule chain stops at the first failure.
/// </summary>
public sealed partial class TodoItemRequestValidator : AbstractValidator<TodoItemRequest>
{
    public TodoItemRequestValidator()
    {
        When(x => x.Title.HasValue, () =>
            RuleFor(x => x.Title.Value)
                .Cascade(CascadeMode.Stop)
                .Must(title => TodoText.Trim(title).Length > 0).WithMessage(ValidationMessages.NotEmpty)
                .Must(title => TodoText.Length(TodoText.Trim(title)) <= TodoItem.TitleMaxLength)
                .WithMessage(ValidationMessages.TitleTooLong)
                .OverridePropertyName("title"));

        When(x => x.Description.HasValue && x.Description.Value is not null, () =>
            RuleFor(x => x.Description.Value!)
                .Must(description => TodoText.Length(description) <= TodoItem.DescriptionMaxLength)
                .WithMessage(ValidationMessages.DescriptionTooLong)
                .OverridePropertyName("description"));

        When(x => x.Priority.HasValue, () =>
            RuleFor(x => x.Priority.Value)
                .Must(priority => TodoItemMapping.TryParsePriority(priority, out _))
                .WithMessage(ValidationMessages.PriorityInvalid)
                .OverridePropertyName("priority"));

        When(x => x.DueDate.HasValue && x.DueDate.Value is not null, () =>
            RuleFor(x => x.DueDate.Value!)
                .Must(date => TryParseDate(date, out _))
                .WithMessage(ValidationMessages.DateInvalid)
                .OverridePropertyName("dueDate"));
    }

    /// <summary>Strictly <c>YYYY-MM-DD</c>: zero-padded, no time part, a real calendar date.</summary>
    public static bool TryParseDate(string value, out DateOnly date)
    {
        date = default;
        return DatePattern().IsMatch(value)
            && DateOnly.TryParseExact(value, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out date);
    }

    [GeneratedRegex(@"^\d{4}-\d{2}-\d{2}$", RegexOptions.CultureInvariant)]
    private static partial Regex DatePattern();
}
