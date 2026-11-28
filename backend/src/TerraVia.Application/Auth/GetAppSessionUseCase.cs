using TerraVia.Application.Common;

namespace TerraVia.Application.Auth;

public sealed record AppSessionResponse(
    string? AccessToken,
    Guid? AuthUserId,
    DateTimeOffset? ExpiresAtUtc,
    bool RealtimeEnabled);

public sealed class GetAppSessionUseCase
{
    private readonly ISupabaseTokenBroker _tokenBroker;

    public GetAppSessionUseCase(ISupabaseTokenBroker tokenBroker)
    {
        _tokenBroker = tokenBroker;
    }

    public async Task<AppSessionResponse> ExecuteAsync(CancellationToken ct = default)
    {
        var token = await _tokenBroker.GetSessionAsync(ct);
        return new AppSessionResponse(
            token.AccessToken,
            token.AuthUserId,
            token.ExpiresAtUtc,
            token.RealtimeEnabled);
    }
}
