namespace Todo.Domain;

/// <summary>Text rules shared by every todo item field.</summary>
public static class TodoText
{
    /// <summary>
    /// Removes leading and trailing Unicode White_Space. <see cref="string.Trim()"/> uses
    /// <see cref="char.IsWhiteSpace(char)"/>, which covers exactly that set (all of it is in the BMP).
    /// </summary>
    public static string Trim(string value) => value.Trim();

    /// <summary>
    /// Length in Unicode code points. <see cref="string.Length"/> counts UTF-16 code units, so an
    /// emoji would count as 2 and the contract's limits would be wrong.
    /// </summary>
    public static int Length(string value)
    {
        var count = 0;
        foreach (var _ in value.EnumerateRunes())
        {
            count++;
        }

        return count;
    }
}
