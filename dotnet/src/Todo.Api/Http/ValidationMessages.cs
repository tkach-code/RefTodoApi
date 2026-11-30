namespace Todo.Api.Http;

/// <summary>Exact validation messages from the contract. Every backend uses these strings verbatim.</summary>
public static class ValidationMessages
{
    public const string Required = "is required";
    public const string NotNull = "must not be null";
    public const string MustBeString = "must be a string";
    public const string NotEmpty = "must not be empty";
    public const string TitleTooLong = "must be at most 200 characters";
    public const string DescriptionTooLong = "must be at most 2000 characters";
    public const string PriorityInvalid = "must be one of: low, medium, high";
    public const string MustBeBoolean = "must be a boolean";
    public const string DateInvalid = "must be a valid date in YYYY-MM-DD format";
    public const string UnknownField = "is not a recognized field";
    public const string ReadOnly = "is read-only";
    public const string InvalidUuid = "must be a valid UUID";
    public const string PageInvalid = "must be an integer greater than or equal to 1";
    public const string PageSizeInvalid = "must be an integer between 1 and 100";
}
