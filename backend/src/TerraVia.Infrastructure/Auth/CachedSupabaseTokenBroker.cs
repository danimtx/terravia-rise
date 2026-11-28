using System.Net.Http.Json;
using System.Text.Json.Serialization;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TerraVia.Application.Common;

namespace TerraVia.Infrastructure.Auth;

public sealed class CachedSupabaseTokenBroker : ISupabaseTokenBroker, IDisposable
{
    private readonly IHttpClientFactory _httpClientFactory;
    private readonly IOptions<SupabaseOptions> _options;
    private readonly ILogger<CachedSupabaseTokenBroker> _logger;
    private readonly SemaphoreSlim _lock = new(1, 1);

    private SupabaseSessionToken? _cached;

    public CachedSupabaseTokenBroker(
        IHttpClientFactory httpClientFactory,
        IOptions<SupabaseOptions> options,
        ILogger<CachedSupabaseTokenBroker> logger)
    {
        _httpClientFactory = httpClientFactory;
        _options = options;
        _logger = logger;
    }

    public bool IsConfigured
    {
        get
        {
            var o = _options.Value;
            return IsRealValue(o.Url) &&
                   IsRealValue(o.PublishableKey) &&
                   IsRealValue(o.AppUserEmail) &&
                   IsRealValue(o.AppUserPassword);
        }
    }

    public async Task<SupabaseSessionToken> GetSessionAsync(CancellationToken ct = default)
    {
        var now = DateTimeOffset.UtcNow;
        var current = _cached;
        if (current is { RealtimeEnabled: true, ExpiresAtUtc: not null } &&
            current.ExpiresAtUtc.Value - now > TimeSpan.FromMinutes(5))
        {
            return current;
        }

        if (!IsConfigured)
            return new SupabaseSessionToken(null, null, null, false);

        await _lock.WaitAsync(ct);
        try
        {
            now = DateTimeOffset.UtcNow;
            if (_cached is { RealtimeEnabled: true, ExpiresAtUtc: not null } &&
                _cached.ExpiresAtUtc.Value - now > TimeSpan.FromMinutes(5))
            {
                return _cached;
            }

            var opts = _options.Value;
            var client = _httpClientFactory.CreateClient("SupabaseAuth");
            var endpoint = $"{opts.Url.TrimEnd('/')}/auth/v1/token?grant_type=password";

            using var req = new HttpRequestMessage(HttpMethod.Post, endpoint);
            req.Headers.Add("apikey", opts.PublishableKey);
            req.Content = JsonContent.Create(new
            {
                email = opts.AppUserEmail,
                password = opts.AppUserPassword
            });

            using var res = await client.SendAsync(req, ct);
            if (!res.IsSuccessStatusCode)
            {
                var body = await res.Content.ReadAsStringAsync(ct);
                _logger.LogWarning("Supabase technical user token refresh failed ({Status}): {Body}", (int)res.StatusCode, body);
                return new SupabaseSessionToken(null, null, null, false);
            }

            var payload = await res.Content.ReadFromJsonAsync<SupabaseTokenResponse>(cancellationToken: ct);
            if (payload is null || string.IsNullOrWhiteSpace(payload.AccessToken))
                return new SupabaseSessionToken(null, null, null, false);

            var expiresAt = now.AddMinutes(45);
            if (payload.ExpiresIn > 360)
            {
                var serverExpiry = now.AddSeconds(payload.ExpiresIn);
                if (serverExpiry < expiresAt)
                    expiresAt = serverExpiry;
            }

            Guid? userId = Guid.TryParse(payload.User?.Id, out var parsed) ? parsed : null;
            _cached = new SupabaseSessionToken(payload.AccessToken, userId, expiresAt, true);
            return _cached;
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "Failed to reach Supabase Auth for technical session token.");
            return new SupabaseSessionToken(null, null, null, false);
        }
        finally
        {
            _lock.Release();
        }
    }

    public void Dispose() => _lock.Dispose();

    private static bool IsRealValue(string? value)
        => !string.IsNullOrWhiteSpace(value) && !value.Contains('<') && !value.Contains('>');

    private sealed class SupabaseTokenResponse
    {
        [JsonPropertyName("access_token")]
        public string? AccessToken { get; set; }

        [JsonPropertyName("expires_in")]
        public int ExpiresIn { get; set; }

        [JsonPropertyName("user")]
        public SupabaseUserRef? User { get; set; }
    }

    private sealed class SupabaseUserRef
    {
        [JsonPropertyName("id")]
        public string? Id { get; set; }
    }
}
