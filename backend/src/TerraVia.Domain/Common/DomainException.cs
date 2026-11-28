namespace TerraVia.Domain.Common;

public sealed class DomainException : Exception
{
    public int StatusCode { get; }
    public string Code { get; }
    public string Title { get; }

    public DomainException(int statusCode, string code, string title, string? detail = null)
        : base(detail ?? title)
    {
        StatusCode = statusCode;
        Code = code;
        Title = title;
    }
}
