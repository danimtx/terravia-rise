using TerraVia.Application.Catalog;
using TerraVia.Domain.Common;
using TerraVia.Domain.Routes;

namespace TerraVia.Application.Routes;

public sealed record RouteRequest(
    string CityId,
    DateOnly Date,
    TimeOnly StartTime,
    TimeOnly EndTime,
    int BudgetCentavos,
    int PartySize,
    string? GroupType,
    string? OriginRegion,
    string Mobility,
    string? Intent,
    string Language,
    IReadOnlyList<Guid>? ExcludePlaceIds);

public sealed record ValidatedRouteRequest(
    string CityId,
    DateOnly Date,
    TimeOnly StartTime,
    TimeOnly EndTime,
    int BudgetCentavos,
    int PartySize,
    string GroupType,
    string OriginRegion,
    string Mobility,
    string? Intent,
    string Language,
    IReadOnlySet<Guid> ExcludePlaceIds);

public sealed record TransportLegDto(
    string Mode,
    string? LineId,
    int CostCentavos,
    int DurationMin,
    int WalkMin);

public sealed record DailySpecialSummaryDto(
    string? SpecialEs,
    string? SpecialEn,
    int? PriceCentavos,
    TimeOnly? AvailableUntil);

public sealed record ItineraryStopDto(
    int Order,
    Guid PlaceId,
    string Zone,
    string NameEs,
    string NameEn,
    string Category,
    string Scale,
    int MaxCapacity,
    int AvailableSpotsAtArrival,
    int AssignedPartySize,
    string? SubgroupLabel,
    LatLngDto Location,
    TimeOnly ArrivalTime,
    TimeOnly DepartureTime,
    int ActivityCostCentavos,
    TransportLegDto TransportToHere,
    string ReasonEs,
    string ReasonEn,
    IReadOnlyList<string> MatchedIntentTags,
    DailySpecialSummaryDto? DailySpecial);

public sealed record ReturnTripDto(
    string Mode,
    string? LineId,
    Guid? BoardingStopId,
    TimeOnly DepartureTime,
    TimeOnly? LastDepartureTime,
    int CostCentavos);

public sealed record BudgetDto(
    int LimitCentavos,
    int TransportCentavos,
    int ActivitiesCentavos,
    int TotalCentavos,
    int RemainingCentavos,
    int LocalEconomyShareBp,
    int TaxiEstimateCentavos,
    int SavedVsTaxiCentavos);

public sealed record GuaranteesDto(
    bool WithinBudget,
    bool AllOpenAtArrival,
    bool CapacityVerified,
    bool ReturnGuaranteed);

public sealed record RouteMetricsDto(
    int TotalLatencyMs,
    int LlmLatencyMs,
    int EmbeddingLatencyMs,
    int PromptTokens,
    int OutputTokens,
    int EstimatedCostUsdMicros,
    string? Model,
    int CandidatesConsidered,
    int ValidationRepairs);

public sealed record ItineraryResponse(
    Guid ItineraryId,
    string Engine,
    string CityId,
    DateOnly Date,
    int PartySize,
    string GroupType,
    string OriginRegion,
    bool HasSubgroupRotation,
    int ReplanCount,
    string? LastReplanBannerEs,
    string? LastReplanBannerEn,
    IReadOnlyList<ItineraryStopDto> Stops,
    ReturnTripDto ReturnTrip,
    BudgetDto Budget,
    GuaranteesDto Guarantees,
    IReadOnlyList<LatLngDto> Polyline,
    string SummaryEs,
    string SummaryEn,
    RouteMetricsDto Metrics,
    IReadOnlyList<string> Warnings,
    string? AssistantMessageEs = null,
    string? AssistantMessageEn = null);

public sealed record ReplanStopRequest(
    Guid RejectedPlaceId,
    string? SubgroupLabel = null,
    string? Reason = null,
    bool AutoDispatchNotification = false);

public sealed record ReplanStopResponse(
    Guid ItineraryId,
    int ReplanCount,
    int StopOrder,
    string? SubgroupLabel,
    Guid PreviousPlaceId,
    Guid ReplacementPlaceId,
    string BannerEs,
    string BannerEn,
    Guid? NewReservationId,
    ItineraryResponse UpdatedItinerary);

public sealed record RawLlmStopDto(
    int Order,
    string PlaceName,
    string Category,
    int AssignedPartySize,
    int EstimatedPricePerPersonCentavos,
    TimeOnly ArrivalTime,
    TimeOnly DepartureTime,
    string Reason);

public sealed record RawLlmMetricsDto(
    int TotalLatencyMs,
    int LlmLatencyMs,
    int PromptTokens,
    int OutputTokens,
    int EstimatedCostUsdMicros);

public sealed record RawLlmRouteResponse(
    string CityId,
    string Model,
    IReadOnlyList<RawLlmStopDto> Stops,
    int EstimatedTotalCentavos,
    RawLlmMetricsDto Metrics);

public sealed record RebuildEmbeddingsResponse(
    string Model,
    int Dimensions,
    int ProcessedPlaces,
    int UpdatedPlaces,
    int DurationMs);

public static class ItineraryMapper
{
    public static ItineraryResponse ToDto(ScheduledItinerary s, RouteMetricsDto metrics) => new(
        s.ItineraryId,
        s.Engine,
        s.CityId,
        s.Date,
        s.PartySize,
        s.GroupType,
        s.OriginRegion,
        s.HasSubgroupRotation,
        s.ReplanCount,
        s.LastReplanBannerEs,
        s.LastReplanBannerEn,
        s.Stops.Select(stop => new ItineraryStopDto(
            stop.Order,
            stop.PlaceId,
            stop.Zone,
            stop.NameEs,
            stop.NameEn,
            stop.Category,
            stop.Scale,
            stop.MaxCapacity,
            stop.AvailableSpotsAtArrival,
            stop.AssignedPartySize,
            stop.SubgroupLabel,
            LatLngDto.FromDomain(stop.Location),
            stop.ArrivalTime,
            stop.DepartureTime,
            stop.ActivityCostCentavos,
            new TransportLegDto(
                stop.TransportToHere.Mode,
                stop.TransportToHere.LineId,
                stop.TransportToHere.CostCentavos,
                stop.TransportToHere.DurationMin,
                stop.TransportToHere.WalkMin),
            stop.ReasonEs,
            stop.ReasonEn,
            stop.MatchedIntentTags,
            stop.DailySpecial is null
                ? null
                : new DailySpecialSummaryDto(
                    stop.DailySpecial.SpecialEs,
                    stop.DailySpecial.SpecialEn,
                    stop.DailySpecial.PriceCentavos,
                    stop.DailySpecial.AvailableUntil))).ToList(),
        new ReturnTripDto(
            s.ReturnTrip.Mode,
            s.ReturnTrip.LineId,
            s.ReturnTrip.BoardingStopId,
            s.ReturnTrip.DepartureTime,
            s.ReturnTrip.LastDepartureTime,
            s.ReturnTrip.CostCentavos),
        new BudgetDto(
            s.Budget.LimitCentavos,
            s.Budget.TransportCentavos,
            s.Budget.ActivitiesCentavos,
            s.Budget.TotalCentavos,
            s.Budget.RemainingCentavos,
            s.Budget.LocalEconomyShareBp,
            s.Budget.TaxiEstimateCentavos,
            s.Budget.SavedVsTaxiCentavos),
        new GuaranteesDto(
            s.Guarantees.WithinBudget,
            s.Guarantees.AllOpenAtArrival,
            s.Guarantees.CapacityVerified,
            s.Guarantees.ReturnGuaranteed),
        s.Polyline.Select(LatLngDto.FromDomain).ToList(),
        s.SummaryEs,
        s.SummaryEn,
        metrics,
        s.Warnings,
        s.AssistantMessageEs,
        s.AssistantMessageEn);

    public static ScheduledItinerary ToDomain(ItineraryResponse dto, string mobility)
    {
        var stops = new List<PlannedStop>(dto.Stops.Count);
        for (var i = 0; i < dto.Stops.Count; i++)
        {
            var s = dto.Stops[i];
            var isParallelB = s.SubgroupLabel == "B" && i > 0 && dto.Stops[i - 1].SubgroupLabel == "A";
            stops.Add(new PlannedStop(
                s.Order,
                s.PlaceId,
                s.Zone,
                s.NameEs,
                s.NameEn,
                s.Category,
                s.Scale,
                s.MaxCapacity,
                s.AvailableSpotsAtArrival,
                s.AssignedPartySize,
                s.SubgroupLabel,
                new LatLng(s.Location.Lat, s.Location.Lng),
                s.ArrivalTime,
                s.DepartureTime,
                s.ActivityCostCentavos,
                new PlannedTransportLeg(
                    s.TransportToHere.Mode,
                    s.TransportToHere.LineId,
                    s.TransportToHere.CostCentavos,
                    s.TransportToHere.DurationMin,
                    s.TransportToHere.WalkMin),
                s.ReasonEs,
                s.ReasonEn,
                s.MatchedIntentTags,
                s.DailySpecial is null
                    ? null
                    : new PlannedDailySpecialSummary(
                        s.DailySpecial.SpecialEs,
                        s.DailySpecial.SpecialEn,
                        s.DailySpecial.PriceCentavos,
                        s.DailySpecial.AvailableUntil),
                isParallelB));
        }

        _ = mobility;
        return new ScheduledItinerary(
            dto.ItineraryId,
            dto.Engine,
            dto.CityId,
            dto.Date,
            dto.PartySize,
            dto.GroupType,
            dto.OriginRegion,
            dto.HasSubgroupRotation,
            dto.ReplanCount,
            dto.LastReplanBannerEs,
            dto.LastReplanBannerEn,
            stops,
            new PlannedReturnTrip(
                dto.ReturnTrip.Mode,
                dto.ReturnTrip.LineId,
                dto.ReturnTrip.BoardingStopId,
                dto.ReturnTrip.DepartureTime,
                dto.ReturnTrip.LastDepartureTime,
                dto.ReturnTrip.CostCentavos),
            new PlannedBudget(
                dto.Budget.LimitCentavos,
                dto.Budget.TransportCentavos,
                dto.Budget.ActivitiesCentavos,
                dto.Budget.TotalCentavos,
                dto.Budget.RemainingCentavos,
                dto.Budget.LocalEconomyShareBp,
                dto.Budget.TaxiEstimateCentavos,
                dto.Budget.SavedVsTaxiCentavos),
            new PlannedGuarantees(
                dto.Guarantees.WithinBudget,
                dto.Guarantees.AllOpenAtArrival,
                dto.Guarantees.CapacityVerified,
                dto.Guarantees.ReturnGuaranteed),
            dto.Polyline.Select(p => new LatLng(p.Lat, p.Lng)).ToList(),
            dto.SummaryEs,
            dto.SummaryEn,
            dto.Metrics.CandidatesConsidered,
            dto.Metrics.ValidationRepairs,
            dto.Warnings,
            dto.AssistantMessageEs,
            dto.AssistantMessageEn);
    }
}
