using TerraVia.Application.Common;
using TerraVia.Domain.Common;

namespace TerraVia.Application.Catalog;

public sealed record OriginStatDto(string OriginRegion, int Visits, int Visitors);
public sealed record GroupTypeStatDto(string GroupType, int Visits, int Visitors);
public sealed record ZoneStatDto(string Zone, int Visits, int Visitors);
public sealed record TopPlaceStatDto(
    Guid PlaceId,
    string NameEs,
    string NameEn,
    string Scale,
    string Zone,
    int ConfirmedVisitors);

public sealed record CityStatsResponse(
    string CityId,
    DateTimeOffset GeneratedAtUtc,
    int TotalConfirmedVisits,
    int TotalConfirmedVisitors,
    int PendingRequestsCount,
    int SmallProducerVisitorShareBp,
    IReadOnlyList<OriginStatDto> ByOriginRegion,
    IReadOnlyList<GroupTypeStatDto> ByGroupType,
    IReadOnlyList<ZoneStatDto> ByZone,
    IReadOnlyList<TopPlaceStatDto> TopPlaces);

public sealed class GetCityStatsUseCase
{
    private readonly ICatalogRepository _catalogRepository;
    private readonly IClock _clock;

    public GetCityStatsUseCase(ICatalogRepository catalogRepository, IClock clock)
    {
        _catalogRepository = catalogRepository;
        _clock = clock;
    }

    public async Task<CityStatsResponse> ExecuteAsync(string cityId, CancellationToken ct = default)
    {
        var city = await _catalogRepository.GetCityByIdAsync(cityId, ct);
        if (city is null || !city.IsActive)
            throw new DomainException(404, ErrorCodes.CityNotFound, "City not found", $"City '{cityId}' does not exist or is inactive.");

        var rows = await _catalogRepository.GetInstitutionalStatsRowsAsync(cityId, ct);
        return AggregateStats(cityId, _clock.UtcNow, rows);
    }

    public static CityStatsResponse AggregateStats(
        string cityId,
        DateTimeOffset generatedAtUtc,
        IReadOnlyList<InstitutionalStatRow> rows)
    {
        var confirmed = rows.Where(r => r.Status == "confirmed").ToList();
        var pendingCount = rows.Where(r => r.Status == "pending").Sum(r => r.ReservationCount);

        var totalConfirmedVisits = confirmed.Sum(r => r.ReservationCount);
        var totalConfirmedVisitors = confirmed.Sum(r => r.TotalVisitors);

        var smallProducerConfirmedVisitors = confirmed
            .Where(r => DomainConstants.SmallProducerScales.Contains(r.Scale))
            .Sum(r => r.TotalVisitors);

        var smallProducerShareBp = totalConfirmedVisitors == 0
            ? 0
            : (int)Math.Round(smallProducerConfirmedVisitors * 10000.0 / totalConfirmedVisitors, MidpointRounding.AwayFromZero);

        var byOriginRegion = confirmed
            .GroupBy(r => r.OriginRegion, StringComparer.Ordinal)
            .Select(g => new OriginStatDto(g.Key, g.Sum(x => x.ReservationCount), g.Sum(x => x.TotalVisitors)))
            .OrderByDescending(x => x.Visitors)
            .ThenBy(x => x.OriginRegion, StringComparer.Ordinal)
            .ToList();

        var byGroupType = confirmed
            .GroupBy(r => r.GroupType, StringComparer.Ordinal)
            .Select(g => new GroupTypeStatDto(g.Key, g.Sum(x => x.ReservationCount), g.Sum(x => x.TotalVisitors)))
            .OrderByDescending(x => x.Visitors)
            .ThenBy(x => x.GroupType, StringComparer.Ordinal)
            .ToList();

        var byZone = confirmed
            .GroupBy(r => r.Zone, StringComparer.Ordinal)
            .Select(g => new ZoneStatDto(g.Key, g.Sum(x => x.ReservationCount), g.Sum(x => x.TotalVisitors)))
            .OrderByDescending(x => x.Visitors)
            .ThenBy(x => x.Zone, StringComparer.Ordinal)
            .ToList();

        var topPlaces = confirmed
            .GroupBy(r => new { r.PlaceId, r.PlaceNameEs, r.PlaceNameEn, r.Scale, r.Zone })
            .Select(g => new TopPlaceStatDto(
                g.Key.PlaceId,
                g.Key.PlaceNameEs,
                g.Key.PlaceNameEn,
                g.Key.Scale,
                g.Key.Zone,
                g.Sum(x => x.TotalVisitors)))
            .OrderByDescending(x => x.ConfirmedVisitors)
            .ThenBy(x => x.NameEs, StringComparer.Ordinal)
            .Take(10)
            .ToList();

        return new CityStatsResponse(
            cityId,
            generatedAtUtc,
            totalConfirmedVisits,
            totalConfirmedVisitors,
            pendingCount,
            Math.Clamp(smallProducerShareBp, 0, 10000),
            byOriginRegion,
            byGroupType,
            byZone,
            topPlaces);
    }
}

public sealed record ResetDemoRequest(bool ClearItineraries = false);

public sealed class ResetDemoStateUseCase
{
    private readonly ICatalogRepository _catalogRepository;

    public ResetDemoStateUseCase(ICatalogRepository catalogRepository)
    {
        _catalogRepository = catalogRepository;
    }

    public Task<DemoResetResult> ExecuteAsync(bool clearItineraries, CancellationToken ct = default)
        => _catalogRepository.ResetDemoStateAsync(clearItineraries, ct);
}
