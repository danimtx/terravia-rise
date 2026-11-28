using TerraVia.Domain.Common;

namespace TerraVia.Domain.Catalog;

public sealed record TransportStop(
    Guid Id,
    string LineId,
    string Name,
    int Sequence,
    int MinutesFromOrigin,
    LatLng Location);

public sealed record TransportLine(
    string Id,
    string CityId,
    string NameEs,
    string NameEn,
    string OriginName,
    LatLng OriginLocation,
    int FareCentavos,
    int FrequencyMin,
    TimeOnly FirstDeparture,
    TimeOnly LastDeparture,
    TimeOnly LastReturnDeparture,
    int AvgDurationMin,
    IReadOnlyList<LatLng> Path,
    IReadOnlyList<TransportStop> Stops,
    string ServiceStatus = "normal",
    string? StatusMessageEs = null,
    string? StatusMessageEn = null)
{
    public bool IsOperational => string.Equals(ServiceStatus, "normal", StringComparison.OrdinalIgnoreCase);
}
