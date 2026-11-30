namespace Todo.Application;

/// <summary>One page of results plus the totals needed to page through the rest.</summary>
public sealed record PagedResult<T>(IReadOnlyList<T> Items, int Page, int PageSize, int TotalItems)
{
    /// <summary>ceil(TotalItems / PageSize); 0 when there are no items.</summary>
    public int TotalPages => (int)((TotalItems + (long)PageSize - 1) / PageSize);
}
