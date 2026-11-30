using System.Text;

namespace Todo.Api.Http;

/// <summary>
/// Orders strings by Unicode code point, as the contract requires for <c>errors</c> keys.
/// <see cref="StringComparer.Ordinal"/> compares UTF-16 code units instead, which puts characters
/// above U+FFFF (surrogate pairs, e.g. emoji) before U+E000–U+FFFF.
/// </summary>
public sealed class CodePointComparer : IComparer<string>
{
    public static readonly CodePointComparer Instance = new();

    public int Compare(string? x, string? y)
    {
        if (ReferenceEquals(x, y))
        {
            return 0;
        }

        if (x is null)
        {
            return -1;
        }

        if (y is null)
        {
            return 1;
        }

        var left = x.EnumerateRunes();
        var right = y.EnumerateRunes();
        while (true)
        {
            var hasLeft = left.MoveNext();
            var hasRight = right.MoveNext();
            if (!hasLeft || !hasRight)
            {
                return hasLeft.CompareTo(hasRight);
            }

            var result = left.Current.Value.CompareTo(right.Current.Value);
            if (result != 0)
            {
                return result;
            }
        }
    }
}
