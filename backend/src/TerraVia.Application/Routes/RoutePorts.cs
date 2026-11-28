using TerraVia.Domain.Catalog;
using TerraVia.Domain.Routes;

namespace TerraVia.Application.Routes;

public sealed record PersistedItinerary(
    Guid Id,
    Guid? ClientSessionId,
    Guid? AuthUserId,
    string CityId,
    string Engine,
    int ReplanCount,
    RouteRequest Request,
    ItineraryResponse Response);

public interface IItineraryRepository
{
    Task SaveItineraryAsync(
        Guid? clientSessionId,
        Guid? authUserId,
        RouteRequest request,
        ItineraryResponse response,
        CancellationToken ct = default);

    Task<PersistedItinerary?> GetItineraryAsync(Guid itineraryId, CancellationToken ct = default);

    Task<int> UpdateItineraryAfterReplanAsync(
        Guid itineraryId,
        ItineraryResponse updatedResponse,
        CancellationToken ct = default);

    Task<IReadOnlySet<Guid>> GetRejectedPlaceIdsForItineraryAsync(Guid itineraryId, CancellationToken ct = default);
}

public interface IEmbeddingProvider
{
    bool IsConfigured { get; }
    string ModelName { get; }
    Task<float[]> EmbedAsync(string text, CancellationToken ct = default);
}

public sealed record AiPlannerCandidate(
    Place Place,
    int AvailableSpots,
    int EffectivePricePerPersonCentavos,
    double CombinedScore,
    double SemanticScore);

public sealed record AiSelectionResult(
    string SummaryEs,
    string SummaryEn,
    IReadOnlyList<AiStopChoice> Stops,
    int PromptTokens,
    int OutputTokens,
    int EstimatedCostUsdMicros,
    int LlmLatencyMs,
    string Model,
    string? AssistantMessageEs = null,
    string? AssistantMessageEn = null);

public interface IItineraryPlannerAi
{
    bool IsConfigured { get; }
    Task<AiSelectionResult> SelectStopsAsync(
        ValidatedRouteRequest request,
        IReadOnlyList<AiPlannerCandidate> topCandidates,
        CancellationToken ct = default);

    Task<(string ReasonEs, string ReasonEn)?> GenerateReplanReasonAsync(
        string previousPlaceNameEs,
        string previousPlaceNameEn,
        Place replacementPlace,
        TimeOnly arrivalTime,
        int savedCentavos,
        CancellationToken ct = default);

    Task<RawLlmRouteResponse> GenerateRawLlmRouteAsync(
        ValidatedRouteRequest request,
        CancellationToken ct = default);
}

public interface IReplanStopUseCase
{
    Task<ReplanStopResponse> ExecuteAsync(
        Guid itineraryId,
        ReplanStopRequest request,
        Guid? clientSessionId,
        CancellationToken ct = default);
}
