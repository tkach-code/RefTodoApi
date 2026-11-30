namespace Todo.Application;

/// <summary>
/// A value that may be left out. Together with a nullable <typeparamref name="T"/> this gives the three
/// states JSON Merge Patch needs: left out (no change), present with a value, present as null (clear).
/// </summary>
public readonly struct Maybe<T>
{
    private readonly T _value;

    internal Maybe(T value)
    {
        _value = value;
        HasValue = true;
    }

    public bool HasValue { get; }

    public T Value => HasValue ? _value : throw new InvalidOperationException("The value is not set.");

    public T GetValueOrDefault(T fallback) => HasValue ? _value : fallback;

    public override string ToString() => HasValue ? $"Some({_value})" : "Unset";
}

/// <summary>Factory methods for <see cref="Maybe{T}"/>.</summary>
public static class Maybe
{
    public static Maybe<T> Of<T>(T value) => new(value);

    public static Maybe<T> Unset<T>() => default;
}
