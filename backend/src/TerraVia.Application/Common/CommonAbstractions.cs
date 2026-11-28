namespace TerraVia.Application.Common;

public interface IClock
{
    DateTimeOffset UtcNow { get; }
    DateOnly TodayInTimezone(string timezone);
    TimeOnly NowInTimezone(string timezone);
}

public interface ISupabaseTokenBroker
{
    bool IsConfigured { get; }
    Task<SupabaseSessionToken> GetSessionAsync(CancellationToken ct = default);
}

public sealed record SupabaseSessionToken(
    string? AccessToken,
    Guid? AuthUserId,
    DateTimeOffset? ExpiresAtUtc,
    bool RealtimeEnabled);

public sealed class ClientSessionContext
{
    public Guid? ClientSessionId { get; set; }
    public bool HasClientSessionHeader { get; set; }
    public bool IsClientSessionValid { get; set; }
    public Guid? JwtUserId { get; set; }
}
