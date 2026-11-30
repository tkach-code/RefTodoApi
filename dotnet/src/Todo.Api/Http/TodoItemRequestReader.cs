using System.Text.Json;
using Todo.Application;

namespace Todo.Api.Http;

/// <summary>
/// Phase 1 of body validation: checks the JSON shape (unknown and read-only fields, nulls, JSON types,
/// required fields) and turns the body into a <see cref="TodoItemRequest"/>. A field that fails here is
/// left unset, so phase 2 (<see cref="TodoItemRequestValidator"/>) does not report it a second time.
/// </summary>
public static class TodoItemRequestReader
{
    private static readonly HashSet<string> ReadOnlyFields = new(StringComparer.Ordinal) { "id", "createdAt", "updatedAt" };

    public static TodoItemRequest Read(JsonElement body, bool titleRequired, FieldErrors errors)
    {
        var title = Maybe.Unset<string>();
        var description = Maybe.Unset<string?>();
        var priority = Maybe.Unset<string>();
        var isCompleted = Maybe.Unset<bool>();
        var dueDate = Maybe.Unset<string?>();
        var titleSeen = false;

        foreach (var property in body.EnumerateObject())
        {
            var value = property.Value;
            switch (property.Name)
            {
                case "title":
                    titleSeen = true;
                    if (value.ValueKind == JsonValueKind.Null)
                    {
                        errors.Add("title", ValidationMessages.NotNull);
                    }
                    else if (value.ValueKind == JsonValueKind.String)
                    {
                        title = Maybe.Of(value.GetString()!);
                    }
                    else
                    {
                        errors.Add("title", ValidationMessages.MustBeString);
                    }

                    break;

                case "description":
                    if (value.ValueKind == JsonValueKind.Null)
                    {
                        description = Maybe.Of<string?>(null);
                    }
                    else if (value.ValueKind == JsonValueKind.String)
                    {
                        description = Maybe.Of<string?>(value.GetString());
                    }
                    else
                    {
                        errors.Add("description", ValidationMessages.MustBeString);
                    }

                    break;

                case "priority":
                    if (value.ValueKind == JsonValueKind.Null)
                    {
                        errors.Add("priority", ValidationMessages.NotNull);
                    }
                    else if (value.ValueKind == JsonValueKind.String)
                    {
                        priority = Maybe.Of(value.GetString()!);
                    }
                    else
                    {
                        errors.Add("priority", ValidationMessages.PriorityInvalid);
                    }

                    break;

                case "isCompleted":
                    if (value.ValueKind == JsonValueKind.Null)
                    {
                        errors.Add("isCompleted", ValidationMessages.NotNull);
                    }
                    else if (value.ValueKind is JsonValueKind.True or JsonValueKind.False)
                    {
                        isCompleted = Maybe.Of(value.GetBoolean());
                    }
                    else
                    {
                        errors.Add("isCompleted", ValidationMessages.MustBeBoolean);
                    }

                    break;

                case "dueDate":
                    if (value.ValueKind == JsonValueKind.Null)
                    {
                        dueDate = Maybe.Of<string?>(null);
                    }
                    else if (value.ValueKind == JsonValueKind.String)
                    {
                        dueDate = Maybe.Of<string?>(value.GetString());
                    }
                    else
                    {
                        errors.Add("dueDate", ValidationMessages.DateInvalid);
                    }

                    break;

                default:
                    errors.Add(
                        property.Name,
                        ReadOnlyFields.Contains(property.Name) ? ValidationMessages.ReadOnly : ValidationMessages.UnknownField);
                    break;
            }
        }

        if (titleRequired && !titleSeen)
        {
            errors.Add("title", ValidationMessages.Required);
        }

        return new TodoItemRequest(title, description, priority, isCompleted, dueDate);
    }
}
