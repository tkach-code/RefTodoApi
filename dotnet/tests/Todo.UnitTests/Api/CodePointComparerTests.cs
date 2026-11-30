using Todo.Api.Http;

namespace Todo.UnitTests.Api;

public class CodePointComparerTests
{
    [Fact]
    public void Orders_by_code_point_not_utf16_unit()
    {
        // U+FF5E < U+1F600, but in UTF-16 the emoji starts with 0xD83D < 0xFF5E.
        Assert.True(StringComparer.Ordinal.Compare("\U0001F600", "～") < 0);
        Assert.True(CodePointComparer.Instance.Compare("～", "\U0001F600") < 0);
    }

    [Theory]
    [InlineData("Zeta", "done")]
    [InlineData("isCompleted", "priority")]
    [InlineData("page", "pageSize")]
    public void Orders_ascii_like_ordinal(string smaller, string larger)
    {
        Assert.True(CodePointComparer.Instance.Compare(smaller, larger) < 0);
        Assert.True(CodePointComparer.Instance.Compare(larger, smaller) > 0);
        Assert.Equal(0, CodePointComparer.Instance.Compare(smaller, smaller));
    }
}
