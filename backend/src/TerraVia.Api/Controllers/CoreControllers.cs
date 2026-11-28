using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.Options;
using Microsoft.AspNetCore.Mvc;
using TerraVia.Application.Auth;
using TerraVia.Application.Catalog;
using TerraVia.Application.Common;
using TerraVia.Domain.Common;

namespace TerraVia.Api.Controllers;

[ApiController]
public sealed class HealthController : ControllerBase
{
    private readonly ICatalogRepository _catalogRepository;
    private readonly ISupabaseTokenBroker _tokenBroker;
    private readonly IOptions<GeminiOptions> _geminiOptions;
    private readonly IOptions<TelegramOptions> _telegramOptions;

    public HealthController(
        ICatalogRepository catalogRepository,
        ISupabaseTokenBroker tokenBroker,
        IOptions<GeminiOptions> geminiOptions,
        IOptions<TelegramOptions> telegramOptions)
    {
        _catalogRepository = catalogRepository;
        _tokenBroker = tokenBroker;
        _geminiOptions = geminiOptions;
        _telegramOptions = telegramOptions;
    }

    [HttpGet("/health")]
    public async Task<IActionResult> GetHealth(CancellationToken ct)
    {
        var dbConnected = await _catalogRepository.PingDatabaseAsync(ct);
        var aiKey = _geminiOptions.Value.ApiKey;
        var aiConfigured = !string.IsNullOrWhiteSpace(aiKey) && !aiKey.Contains('<');

        var payload = new
        {
            status = dbConnected ? "healthy" : "unhealthy",
            database = dbConnected ? "connected" : "unavailable",
            aiConfigured,
            authBrokerConfigured = _tokenBroker.IsConfigured,
            telegramMode = _telegramOptions.Value.Mode,
            serverTimeUtc = DateTimeOffset.UtcNow
        };

        if (!dbConnected)
        {
            return StatusCode(503, new ProblemDetails
            {
                Status = 503,
                Title = "Database unavailable",
                Detail = "PostgreSQL did not respond to health check.",
                Instance = HttpContext.Request.Path,
                Extensions =
                {
                    ["code"] = ErrorCodes.DatabaseUnavailable,
                    ["traceId"] = HttpContext.TraceIdentifier,
                    ["health"] = payload
                }
            });
        }

        return Ok(payload);
    }
}

[ApiController]
[Route("api/v1/auth")]
public sealed class AuthController : ControllerBase
{
    private readonly GetAppSessionUseCase _useCase;

    public AuthController(GetAppSessionUseCase useCase)
    {
        _useCase = useCase;
    }

    [HttpPost("session")]
    public async Task<ActionResult<AppSessionResponse>> CreateSession(CancellationToken ct)
    {
        var session = await _useCase.ExecuteAsync(ct);
        return Ok(session);
    }
}

[ApiController]
[Route("api/v1/cities")]
public sealed class CitiesController : ControllerBase
{
    private readonly GetCitiesUseCase _getCities;
    private readonly GetCityCatalogUseCase _getCatalog;
    private readonly GetCityStatsUseCase _getStats;

    public CitiesController(
        GetCitiesUseCase getCities,
        GetCityCatalogUseCase getCatalog,
        GetCityStatsUseCase getStats)
    {
        _getCities = getCities;
        _getCatalog = getCatalog;
        _getStats = getStats;
    }

    [HttpGet]
    public async Task<ActionResult<IReadOnlyList<CityDto>>> GetCities(CancellationToken ct)
        => Ok(await _getCities.ExecuteAsync(ct));

    [HttpGet("{cityId}/catalog")]
    public async Task<IActionResult> GetCatalog(string cityId, CancellationToken ct)
    {
        var catalog = await _getCatalog.ExecuteAsync(cityId, ct);
        var etag = $"\"{catalog.Version}\"";
        Response.Headers.ETag = etag;

        if (Request.Headers.IfNoneMatch.Any(v =>
            string.Equals(v?.Trim(), etag, StringComparison.Ordinal) ||
            string.Equals(v?.Trim(), $"W/{etag}", StringComparison.Ordinal)))
        {
            return StatusCode(304);
        }

        return Ok(catalog);
    }

    [HttpGet("{cityId}/stats")]
    public async Task<ActionResult<CityStatsResponse>> GetStats(string cityId, CancellationToken ct)
        => Ok(await _getStats.ExecuteAsync(cityId, ct));
}

internal static class SecurityHeaderHelper
{
    public static bool ConstantTimeEquals(string? provided, string? expected)
    {
        if (string.IsNullOrEmpty(provided) || string.IsNullOrEmpty(expected) || expected.Contains('<'))
            return false;

        var a = Encoding.UTF8.GetBytes(provided);
        var b = Encoding.UTF8.GetBytes(expected);
        return a.Length == b.Length && CryptographicOperations.FixedTimeEquals(a, b);
    }
}
