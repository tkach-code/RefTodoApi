namespace Todo.Domain;

/// <summary>A domain rule was broken. The API validates first, so reaching this is a bug.</summary>
public sealed class DomainValidationException(string message) : Exception(message);
