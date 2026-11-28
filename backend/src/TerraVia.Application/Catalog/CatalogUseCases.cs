using System.Security.Cryptography;
using System.Text;
using TerraVia.Application.Common;
using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;

namespace TerraVia.Application.Catalog;

public sealed record LatLngDto(double Lat, double Lng)
{
    public static LatLngDto FromDomain(LatLng loc) => new(loc.Lat, loc.Lng);
}

public sealed record CityDto(
    string Id,
    string NameEs,
    string NameEn,
    LatLngDto Center,
    int DefaultZoom,
    string Timezone,
    bool IsActive);

public sealed record NearestStopDto(Guid StopId, string LineId, int WalkMin);

public sealed record PlaceCatalogDto(
    Guid Id,
    string Slug,
    string Zone,
    string NameEs,
    string NameEn,
    string Category,
    string Scale,
    int MaxCapacity,
    string DescriptionEs,
    string DescriptionEn,
    IReadOnlyList<string> Tags,
    LatLngDto Location,
    int PricePerPersonCentavos,
    int AvgVisitMin,
    IReadOnlyDictionary<string, IReadOnlyList<string[]>> OpeningHours,
    bool AcceptsReservations,
    NearestStopDto? NearestStop,
    IReadOnlyList<Guid> SimilarPlaceIds,
    double RatingAvg = 4.8,
    int RatingCount = 0,
    int ConfirmedVisitorsCount = 0);

public sealed record TransportStopDto(
    Guid Id,
    string Name,
    int Sequence,
    int MinutesFromOrigin,
    LatLngDto Location);

public sealed record TransportLineDto(
    string Id,
    string NameEs,
    string NameEn,
    string OriginName,
    LatLngDto OriginLocation,
    int FareCentavos,
    int FrequencyMin,
    TimeOnly FirstDeparture,
    TimeOnly LastDeparture,
    TimeOnly LastReturnDeparture,
    int AvgDurationMin,
    IReadOnlyList<LatLngDto> Path,
    IReadOnlyList<TransportStopDto> Stops,
    string ServiceStatus = "normal",
    string? StatusMessageEs = null,
    string? StatusMessageEn = null);

public sealed record DailyUpdateDto(
    Guid Id,
    Guid PlaceId,
    DateOnly ValidDate,
    bool IsOpenToday,
    int? CapacityOverride,
    string? SpecialEs,
    string? SpecialEn,
    int? PriceCentavos,
    TimeOnly? AvailableUntil)
{
    public bool IsFlashOffer => AvailableUntil.HasValue || PriceCentavos.HasValue;
}

public sealed record CityCatalogResponse(
    string CityId,
    string Version,
    DateTimeOffset GeneratedAt,
    IReadOnlyList<PlaceCatalogDto> Places,
    IReadOnlyList<TransportLineDto> TransportLines,
    IReadOnlyList<DailyUpdateDto> DailyUpdates);

public sealed class GetCitiesUseCase
{
    private readonly ICatalogRepository _catalogRepository;

    public GetCitiesUseCase(ICatalogRepository catalogRepository)
    {
        _catalogRepository = catalogRepository;
    }

    public async Task<IReadOnlyList<CityDto>> ExecuteAsync(CancellationToken ct = default)
    {
        var cities = await _catalogRepository.GetActiveCitiesAsync(ct);
        return cities
            .Select(c => new CityDto(
                c.Id,
                c.NameEs,
                c.NameEn,
                LatLngDto.FromDomain(c.Center),
                c.DefaultZoom,
                c.Timezone,
                c.IsActive))
            .ToList();
    }
}

public sealed class GetCityCatalogUseCase
{
    private readonly ICatalogRepository _catalogRepository;
    private readonly IClock _clock;

    public GetCityCatalogUseCase(ICatalogRepository catalogRepository, IClock clock)
    {
        _catalogRepository = catalogRepository;
        _clock = clock;
    }

    public async Task<CityCatalogResponse> ExecuteAsync(string cityId, CancellationToken ct = default)
    {
        var city = await _catalogRepository.GetCityByIdAsync(cityId, ct);
        if (city is null || !city.IsActive)
            throw new DomainException(404, ErrorCodes.CityNotFound, "City not found", $"City '{cityId}' does not exist or is inactive.");

        var today = _clock.TodayInTimezone(city.Timezone);
        var loaded = await _catalogRepository.LoadCityCatalogAsync(cityId, today, ct)
            ?? throw new DomainException(404, ErrorCodes.CityNotFound, "City not found", $"City '{cityId}' does not exist.");

        var version = ComputeShortVersion(cityId, today, loaded);

        var places = loaded.Places.Select(p => new PlaceCatalogDto(
            p.Id,
            p.Slug,
            p.Zone,
            p.NameEs,
            p.NameEn,
            p.Category,
            p.Scale,
            p.MaxCapacity,
            p.DescriptionEs,
            p.DescriptionEn,
            p.Tags,
            LatLngDto.FromDomain(p.Location),
            p.PricePerPersonCentavos,
            p.AvgVisitMin,
            p.OpeningHours.ToRawDictionary(),
            p.AcceptsReservations,
            p.NearestStop is null ? null : new NearestStopDto(p.NearestStop.StopId, p.NearestStop.LineId, p.NearestStop.WalkMin),
            p.SimilarPlaceIds,
            p.RatingAvg,
            p.RatingCount,
            p.ConfirmedVisitorsCount)).ToList();

        var lines = loaded.TransportLines.Select(l => new TransportLineDto(
            l.Id,
            l.NameEs,
            l.NameEn,
            l.OriginName,
            LatLngDto.FromDomain(l.OriginLocation),
            l.FareCentavos,
            l.FrequencyMin,
            l.FirstDeparture,
            l.LastDeparture,
            l.LastReturnDeparture,
            l.AvgDurationMin,
            l.Path.Select(LatLngDto.FromDomain).ToList(),
            l.Stops.Select(s => new TransportStopDto(s.Id, s.Name, s.Sequence, s.MinutesFromOrigin, LatLngDto.FromDomain(s.Location))).ToList(),
            l.ServiceStatus,
            l.StatusMessageEs,
            l.StatusMessageEn))
            .ToList();

        var daily = loaded.DailyUpdates.Select(d => new DailyUpdateDto(
            d.Id,
            d.PlaceId,
            d.ValidDate,
            d.IsOpenToday,
            d.CapacityOverride,
            d.SpecialEs,
            d.SpecialEn,
            d.PriceCentavos,
            d.AvailableUntil)).ToList();

        return new CityCatalogResponse(cityId, version, _clock.UtcNow, places, lines, daily);
    }

    public static string ComputeShortVersion(string cityId, DateOnly date, CatalogLoadResult loaded)
    {
        var lineStatusSig = string.Join(",", loaded.TransportLines.Select(l => $"{l.Id}:{l.ServiceStatus}:{l.StatusMessageEs}"));
        var ratingsSum = loaded.Places.Sum(p => p.RatingCount);
        var visitorsSum = loaded.Places.Sum(p => p.ConfirmedVisitorsCount);
        var raw = $"{cityId}:{date:yyyy-MM-dd}:{loaded.Places.Count}:{loaded.TransportLines.Count}:{loaded.DailyUpdates.Count}:{loaded.LatestModifiedUtc.ToUnixTimeMilliseconds()}:{lineStatusSig}:{ratingsSum}:{visitorsSum}";
        var hash = SHA256.HashData(Encoding.UTF8.GetBytes(raw));
        return Convert.ToHexString(hash[..4]).ToLowerInvariant();
    }
}

public sealed record UpdateTransportStatusRequest(
    string ServiceStatus,
    string? StatusMessageEs = null,
    string? StatusMessageEn = null);

public sealed record UpdateTransportStatusResponse(
    string LineId,
    string ServiceStatus,
    string? StatusMessageEs,
    string? StatusMessageEn,
    DateTimeOffset UpdatedAtUtc);

public sealed class SetTransportLineStatusUseCase
{
    private readonly ICatalogRepository _catalogRepository;
    private readonly IClock _clock;

    public SetTransportLineStatusUseCase(ICatalogRepository catalogRepository, IClock clock)
    {
        _catalogRepository = catalogRepository;
        _clock = clock;
    }

    public async Task<UpdateTransportStatusResponse> ExecuteAsync(
        string lineId,
        UpdateTransportStatusRequest request,
        CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(lineId))
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid lineId", "lineId is required.");

        if (request.ServiceStatus is not ("normal" or "suspended"))
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid serviceStatus", "serviceStatus must be 'normal' or 'suspended'.");

        if (request.StatusMessageEs is { Length: > 160 } || request.StatusMessageEn is { Length: > 160 })
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Status message too long", "Status messages must be <= 160 characters.");

        var updated = await _catalogRepository.UpdateTransportLineStatusAsync(
            lineId.Trim(),
            request.ServiceStatus,
            request.StatusMessageEs?.Trim(),
            request.StatusMessageEn?.Trim(),
            ct);

        if (!updated)
            throw new DomainException(404, ErrorCodes.TransportLineNotFound, "Transport line not found", $"Transport line '{lineId}' does not exist.");

        return new UpdateTransportStatusResponse(
            lineId.Trim(),
            request.ServiceStatus,
            request.StatusMessageEs?.Trim(),
            request.StatusMessageEn?.Trim(),
            _clock.UtcNow);
    }
}
