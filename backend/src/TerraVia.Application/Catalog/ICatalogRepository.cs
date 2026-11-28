using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;
using TerraVia.Domain.Routes;

namespace TerraVia.Application.Catalog;

public sealed record HybridMatchCandidate(
    Guid PlaceId,
    string Zone,
    int MaxCapacity,
    double SemanticScore,
    int? WalkMin,
    string? LineId,
    Guid? StopId);

public sealed record InstitutionalStatRow(
    string CityId,
    Guid PlaceId,
    string PlaceNameEs,
    string PlaceNameEn,
    string Zone,
    string Category,
    string Scale,
    DateOnly VisitDate,
    string OriginRegion,
    string GroupType,
    string Status,
    int ReservationCount,
    int TotalVisitors);

public sealed record DemoResetResult(
    int DeletedReservations,
    int DeletedDailyUpdates,
    int DeletedDailyDrafts,
    int DeletedItineraries,
    int PreservedLinkedProducers,
    int PreservedSeedVisits);

public sealed record CatalogLoadResult(
    City City,
    IReadOnlyList<Place> Places,
    IReadOnlyList<TransportLine> TransportLines,
    IReadOnlyList<DailySpecial> DailyUpdates,
    DateTimeOffset LatestModifiedUtc);

public interface ICatalogRepository
{
    bool IsConfigured { get; }
    Task<bool> PingDatabaseAsync(CancellationToken ct = default);
    Task<IReadOnlyList<City>> GetActiveCitiesAsync(CancellationToken ct = default);
    Task<City?> GetCityByIdAsync(string cityId, CancellationToken ct = default);
    Task<CatalogLoadResult?> LoadCityCatalogAsync(string cityId, DateOnly date, CancellationToken ct = default);
    Task<IReadOnlyList<Place>> GetActivePlacesAsync(string? cityId = null, CancellationToken ct = default);
    Task<Place?> GetPlaceByIdAsync(Guid placeId, CancellationToken ct = default);
    Task<IReadOnlyList<TransportLine>> GetTransportLinesByCityAsync(string cityId, CancellationToken ct = default);
    Task<IReadOnlyList<DailySpecial>> GetDailyUpdatesByCityAndDateAsync(string cityId, DateOnly date, CancellationToken ct = default);
    Task<IReadOnlyList<ExistingSlotReservation>> GetActiveReservationsByCityAndDateAsync(string cityId, DateOnly date, CancellationToken ct = default);
    Task<IReadOnlyList<HybridMatchCandidate>> MatchPlacesHybridAsync(
        string cityId,
        float[]? queryEmbedding,
        int maxPricePerPersonCentavos,
        string mobility,
        int minUnitCapacity,
        int maxWalkMinutes,
        int limit,
        DateOnly visitDate,
        CancellationToken ct = default);
    Task<IReadOnlyList<Guid>> GetSimilarPlacesAsync(Guid placeId, int limit = 5, CancellationToken ct = default);
    Task<int> UpdatePlaceEmbeddingAsync(Guid placeId, float[] embedding, string modelName, CancellationToken ct = default);
    Task<IReadOnlyList<InstitutionalStatRow>> GetInstitutionalStatsRowsAsync(string cityId, CancellationToken ct = default);
    Task<DemoResetResult> ResetDemoStateAsync(bool clearItineraries, CancellationToken ct = default);
    Task<bool> UpdateTransportLineStatusAsync(string lineId, string serviceStatus, string? statusMessageEs, string? statusMessageEn, CancellationToken ct = default);
}
