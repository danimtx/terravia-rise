using TerraVia.Domain.Common;

namespace TerraVia.Domain.Routes;

public sealed record PlannedTransportLeg(
    string Mode,
    string? LineId,
    int CostCentavos,
    int DurationMin,
    int WalkMin);

public sealed record PlannedStop(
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
    LatLng Location,
    TimeOnly ArrivalTime,
    TimeOnly DepartureTime,
    int ActivityCostCentavos,
    PlannedTransportLeg TransportToHere,
    string ReasonEs,
    string ReasonEn,
    IReadOnlyList<string> MatchedIntentTags,
    PlannedDailySpecialSummary? DailySpecial,
    bool IsParallelSecondSubgroup = false);

public sealed record PlannedDailySpecialSummary(
    string? SpecialEs,
    string? SpecialEn,
    int? PriceCentavos,
    TimeOnly? AvailableUntil);

public sealed record PlannedReturnTrip(
    string Mode,
    string? LineId,
    Guid? BoardingStopId,
    TimeOnly DepartureTime,
    TimeOnly? LastDepartureTime,
    int CostCentavos);

public sealed record PlannedBudget(
    int LimitCentavos,
    int TransportCentavos,
    int ActivitiesCentavos,
    int TotalCentavos,
    int RemainingCentavos,
    int LocalEconomyShareBp,
    int TaxiEstimateCentavos,
    int SavedVsTaxiCentavos);

public sealed record PlannedGuarantees(
    bool WithinBudget,
    bool AllOpenAtArrival,
    bool CapacityVerified,
    bool ReturnGuaranteed);

public sealed record ScheduledItinerary(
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
    IReadOnlyList<PlannedStop> Stops,
    PlannedReturnTrip ReturnTrip,
    PlannedBudget Budget,
    PlannedGuarantees Guarantees,
    IReadOnlyList<LatLng> Polyline,
    string SummaryEs,
    string SummaryEn,
    int CandidatesConsidered,
    int ValidationRepairs,
    IReadOnlyList<string> Warnings,
    string? AssistantMessageEs = null,
    string? AssistantMessageEn = null);

public static class ImpactCalculator
{
    public static int CalculateLocalEconomyShareBp(
        IReadOnlyList<PlannedStop> stops,
        string mobility,
        int transportCentavos,
        int totalCentavos)
    {
        if (totalCentavos <= 0)
            return 10000;

        var smallProducerActivities = 0;
        foreach (var stop in stops)
        {
            if (DomainConstants.SmallProducerScales.Contains(stop.Scale))
                smallProducerActivities += stop.ActivityCostCentavos;
        }

        var localTransport = mobility is "transit" or "charter" ? transportCentavos : 0;
        var share = (int)Math.Round((smallProducerActivities + localTransport) * 10000.0 / totalCentavos, MidpointRounding.AwayFromZero);
        return Math.Clamp(share, 0, 10000);
    }
}

public static class BudgetCalculator
{
    public static (IReadOnlyList<PlannedStop> UpdatedStops, PlannedReturnTrip UpdatedReturn, PlannedBudget Budget) RecomputeBudget(
        LatLng cityCenter,
        IReadOnlyList<PlannedStop> stops,
        PlannedReturnTrip returnTrip,
        string mobility,
        int partySize,
        int limitCentavos,
        RoutingConfig config)
    {
        if (stops.Count == 0)
        {
            var emptyBudget = new PlannedBudget(limitCentavos, 0, 0, 0, limitCentavos, 10000, 0, 0);
            return (stops, returnTrip with { CostCentavos = 0 }, emptyBudget);
        }

        var legDistances = ComputeBillingLegs(cityCenter, stops);
        var totalDistKm = legDistances.TotalDistKm;
        var activitiesCentavos = stops.Sum(s => s.ActivityCostCentavos);

        List<PlannedStop> updatedStops;
        PlannedReturnTrip updatedReturn;
        int transportCentavos;

        if (mobility == "charter")
        {
            transportCentavos = TravelTimeModel.CalculateCharterTotalCentavos(partySize, totalDistKm, config);
            var legWeights = legDistances.NonParallelStopLegDists;
            var totalWeight = legWeights.Sum(x => x.DistKm) + legDistances.ReturnDistKm;
            if (totalWeight <= 0.0) totalWeight = 1.0;

            var allocated = new Dictionary<int, int>();
            var sumAllocated = 0;
            foreach (var (stopIndex, dist) in legWeights)
            {
                var share = (int)Math.Round(transportCentavos * (dist / totalWeight), MidpointRounding.AwayFromZero);
                allocated[stopIndex] = share;
                sumAllocated += share;
            }

            // Ensure rounding remainder is absorbed cleanly by returnTrip.CostCentavos so SUM == transportCentavos
            var returnCost = transportCentavos - sumAllocated;
            if (returnCost < 0)
            {
                // Adjust last non-parallel stop down if rounding overshot
                if (legWeights.Count > 0)
                {
                    var lastIdx = legWeights[^1].StopIndex;
                    allocated[lastIdx] = Math.Max(0, allocated[lastIdx] + returnCost);
                    returnCost = transportCentavos - allocated.Values.Sum();
                }
                else
                {
                    returnCost = 0;
                }
            }

            updatedStops = new List<PlannedStop>(stops.Count);
            for (var i = 0; i < stops.Count; i++)
            {
                var s = stops[i];
                if (s.IsParallelSecondSubgroup)
                {
                    updatedStops.Add(s with { TransportToHere = s.TransportToHere with { CostCentavos = 0 } });
                }
                else
                {
                    var cost = allocated.GetValueOrDefault(i, 0);
                    updatedStops.Add(s with { TransportToHere = s.TransportToHere with { CostCentavos = cost } });
                }
            }

            updatedReturn = returnTrip with { CostCentavos = returnCost };
        }
        else if (mobility == "transit")
        {
            updatedStops = stops.ToList();
            updatedReturn = returnTrip;
            transportCentavos = updatedStops.Sum(s => s.TransportToHere.CostCentavos) + updatedReturn.CostCentavos;
        }
        else
        {
            // car
            updatedStops = stops.Select(s => s with { TransportToHere = s.TransportToHere with { CostCentavos = 0 } }).ToList();
            updatedReturn = returnTrip with { CostCentavos = 0 };
            transportCentavos = 0;
        }

        var totalCentavos = activitiesCentavos + transportCentavos;
        var remaining = limitCentavos - totalCentavos;
        var localEconomyBp = ImpactCalculator.CalculateLocalEconomyShareBp(updatedStops, mobility, transportCentavos, totalCentavos);
        var taxiEst = TravelTimeModel.CalculateTaxiEstimateCentavos(partySize, totalDistKm, config);
        var savedVsTaxi = Math.Max(0, taxiEst - transportCentavos);

        var budget = new PlannedBudget(
            limitCentavos,
            transportCentavos,
            activitiesCentavos,
            totalCentavos,
            remaining,
            localEconomyBp,
            taxiEst,
            savedVsTaxi);

        return (updatedStops, updatedReturn, budget);
    }

    private sealed record BillingLegs(
        List<(int StopIndex, double DistKm)> NonParallelStopLegDists,
        double ReturnDistKm,
        double TotalDistKm);

    private static BillingLegs ComputeBillingLegs(LatLng cityCenter, IReadOnlyList<PlannedStop> stops)
    {
        var legs = new List<(int StopIndex, double DistKm)>();
        var currentAnchor = cityCenter;
        var totalKm = 0.0;

        for (var i = 0; i < stops.Count; i++)
        {
            var s = stops[i];
            if (s.IsParallelSecondSubgroup)
                continue;

            // Check if next stop is parallel subgroup B paired with this stop
            LatLng targetAnchor;
            if (i + 1 < stops.Count && stops[i + 1].IsParallelSecondSubgroup)
            {
                targetAnchor = LatLng.Centroid(s.Location, stops[i + 1].Location);
            }
            else
            {
                targetAnchor = s.Location;
            }

            var dist = Math.Max(0.2, currentAnchor.DistanceKmTo(targetAnchor));
            legs.Add((i, dist));
            totalKm += dist;
            currentAnchor = targetAnchor;
        }

        var returnDist = Math.Max(0.2, currentAnchor.DistanceKmTo(cityCenter));
        totalKm += returnDist;

        return new BillingLegs(legs, returnDist, totalKm);
    }
}
