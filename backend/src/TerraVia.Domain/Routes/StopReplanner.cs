using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;

namespace TerraVia.Domain.Routes;

public sealed record ReplanOutcome(
    ScheduledItinerary UpdatedItinerary,
    int StopOrder,
    string? SubgroupLabel,
    Place PreviousPlace,
    Place ReplacementPlace,
    string BannerEs,
    string BannerEn);

public static class StopReplanner
{
    public static ReplanOutcome Replan(
        ScheduledItinerary itinerary,
        City city,
        Guid rejectedPlaceId,
        string? subgroupLabel,
        string mobility,
        IReadOnlyList<Place> cityPlaces,
        IReadOnlyDictionary<string, TransportLine> transportLines,
        IReadOnlyDictionary<Guid, DailySpecial> dailyUpdates,
        IReadOnlyList<ExistingSlotReservation> activeReservations,
        IReadOnlySet<Guid> previouslyRejectedPlaceIds,
        IReadOnlyList<Guid> similarPlaceIds,
        RoutingConfig config,
        string? reason = null)
    {
        var targetIndex = -1;
        for (var i = 0; i < itinerary.Stops.Count; i++)
        {
            var s = itinerary.Stops[i];
            if (s.PlaceId == rejectedPlaceId &&
                (subgroupLabel is null || string.Equals(s.SubgroupLabel, subgroupLabel, StringComparison.OrdinalIgnoreCase)))
            {
                targetIndex = i;
                break;
            }
        }

        if (targetIndex < 0)
        {
            throw new DomainException(
                404,
                ErrorCodes.StopNotInItinerary,
                "Stop not in itinerary",
                $"Place '{rejectedPlaceId}' is not part of the current itinerary stops.");
        }

        var oldStop = itinerary.Stops[targetIndex];
        var placeMap = cityPlaces.ToDictionary(p => p.Id);
        placeMap.TryGetValue(rejectedPlaceId, out var oldPlace);

        var excludedIds = new HashSet<Guid>(previouslyRejectedPlaceIds) { rejectedPlaceId };
        foreach (var s in itinerary.Stops)
            excludedIds.Add(s.PlaceId);

        // Determine partner stop if replacing Subgroup A or B
        PlannedStop? partnerStop = null;
        if (oldStop.SubgroupLabel is "A" or "B")
        {
            partnerStop = itinerary.Stops.FirstOrDefault(s =>
                s.PlaceId != oldStop.PlaceId &&
                s.SubgroupLabel is "A" or "B" &&
                !string.Equals(s.SubgroupLabel, oldStop.SubgroupLabel, StringComparison.OrdinalIgnoreCase));
        }

        var day = itinerary.Date.DayOfWeek;
        var simRank = new Dictionary<Guid, int>();
        for (var i = 0; i < similarPlaceIds.Count; i++)
            simRank[similarPlaceIds[i]] = i;

        // Window bounds for non-subgroup stops
        var prevEnd = GetPreviousBlockEnd(itinerary.Stops, targetIndex);
        var nextStart = GetNextBlockStart(itinerary.Stops, targetIndex);

        var candidates = cityPlaces
            .Where(p => !excludedIds.Contains(p.Id))
            .Where(p => !dailyUpdates.TryGetValue(p.Id, out var du) || du.IsOpenToday)
            .OrderBy(p => string.Equals(p.Category, oldStop.Category, StringComparison.Ordinal) ? 0 : 1)
            .ThenBy(p => string.Equals(p.Zone, oldStop.Zone, StringComparison.Ordinal) ? 0 : 1)
            .ThenBy(p => simRank.TryGetValue(p.Id, out var r) ? r : 999)
            .ThenBy(p => p.Location.DistanceKmTo(oldStop.Location))
            .ToList();

        foreach (var candidate in candidates)
        {
            if (partnerStop is not null &&
                candidate.Location.DistanceKmTo(partnerStop.Location) > config.ReplanSubgroupClusterMaxKm)
            {
                continue;
            }

            if (mobility == "transit")
            {
                if (candidate.NearestStop is null || candidate.NearestStop.WalkMin > config.MaxTransitWalkMinutes)
                    continue;

                if (!transportLines.TryGetValue(candidate.NearestStop.LineId, out var line) || !line.IsOperational)
                    continue;

                var depCheck = partnerStop is not null ? oldStop.DepartureTime : oldStop.ArrivalTime.AddMinutes(candidate.AvgVisitMin);
                if (!ItineraryScheduler.TryAddMinutesSafe(depCheck, candidate.NearestStop.WalkMin, out var boarding) ||
                    !TravelTimeModel.IsSafeReturn(boarding, line.LastReturnDeparture))
                {
                    continue;
                }
            }

            TimeOnly newArrival;
            TimeOnly newDeparture;
            if (partnerStop is not null)
            {
                // Anchor strictly to partner block so partner subgroup stays untouched
                newArrival = partnerStop.ArrivalTime;
                if (!ItineraryScheduler.TryAddMinutesSafe(newArrival, candidate.AvgVisitMin, out newDeparture))
                    continue;

                var maxAllowedEnd = nextStart ?? new TimeOnly(23, 30);
                if (newDeparture > maxAllowedEnd)
                {
                    // Cap visit duration to partner departure if needed and valid
                    if (partnerStop.DepartureTime > newArrival)
                        newDeparture = partnerStop.DepartureTime;
                    else
                        continue;
                }
            }
            else
            {
                newArrival = oldStop.ArrivalTime;
                if (prevEnd.HasValue && newArrival < prevEnd.Value)
                    newArrival = prevEnd.Value;

                if (!ItineraryScheduler.TryAddMinutesSafe(newArrival, candidate.AvgVisitMin, out newDeparture))
                    continue;

                if (nextStart.HasValue && newDeparture > nextStart.Value)
                {
                    if (oldStop.DepartureTime > newArrival && oldStop.DepartureTime <= nextStart.Value)
                        newDeparture = oldStop.DepartureTime;
                    else
                        continue;
                }
            }

            dailyUpdates.TryGetValue(candidate.Id, out var du);
            if (!candidate.OpeningHours.IsOpenDuring(day, newArrival, newDeparture, du))
                continue;

            var avail = CapacityChecker.GetAvailableSpots(candidate, du, newArrival, newDeparture, activeReservations);
            if (avail < oldStop.AssignedPartySize)
                continue;

            var newActivityCost = candidate.EffectivePricePerPersonCentavos(du) * oldStop.AssignedPartySize;
            var diffCentavos = oldStop.ActivityCostCentavos - newActivityCost;
            var reasonEs = BuildReplacementReasonEs(oldStop, candidate, newArrival, diffCentavos, reason);
            var reasonEn = BuildReplacementReasonEn(oldStop, candidate, newArrival, diffCentavos, reason);

            var replacementStop = oldStop with
            {
                PlaceId = candidate.Id,
                Zone = candidate.Zone,
                NameEs = candidate.NameEs,
                NameEn = candidate.NameEn,
                Category = candidate.Category,
                Scale = candidate.Scale,
                MaxCapacity = candidate.EffectiveMaxCapacity(du),
                AvailableSpotsAtArrival = avail,
                Location = candidate.Location,
                ArrivalTime = newArrival,
                DepartureTime = newDeparture,
                ActivityCostCentavos = newActivityCost,
                ReasonEs = reasonEs,
                ReasonEn = reasonEn,
                MatchedIntentTags = candidate.Tags.Take(3).ToList(),
                DailySpecial = du is not null && (!string.IsNullOrWhiteSpace(du.SpecialEs) || du.PriceCentavos is not null)
                    ? new PlannedDailySpecialSummary(du.SpecialEs, du.SpecialEn, du.PriceCentavos, du.AvailableUntil)
                    : null
            };

            var updatedStops = itinerary.Stops.ToList();
            updatedStops[targetIndex] = replacementStop;

            var (rebudgetedStops, rebudgetedReturn, newBudget) = BudgetCalculator.RecomputeBudget(
                city.Center,
                updatedStops,
                itinerary.ReturnTrip,
                mobility,
                itinerary.PartySize,
                itinerary.Budget.LimitCentavos,
                config);

            if (newBudget.TotalCentavos > itinerary.Budget.LimitCentavos)
                continue;

            var newReplanCount = itinerary.ReplanCount + 1;
            var timeRange = $"{newArrival:HH\\:mm}–{newDeparture:HH\\:mm}";
            var subPrefixEs = oldStop.SubgroupLabel is not null ? $"Subgrupo {oldStop.SubgroupLabel} reasignado" : "Parada reasignada";
            var subPrefixEn = oldStop.SubgroupLabel is not null ? $"Subgroup {oldStop.SubgroupLabel} reassigned" : "Stop reassigned";

            var (bannerEs, bannerEn) = BuildReplacementBanners(oldStop, candidate, subPrefixEs, subPrefixEn, timeRange, reason);

            var updatedItinerary = itinerary with
            {
                ReplanCount = newReplanCount,
                LastReplanBannerEs = bannerEs,
                LastReplanBannerEn = bannerEn,
                Stops = rebudgetedStops,
                ReturnTrip = rebudgetedReturn,
                Budget = newBudget,
                Polyline = ItineraryScheduler.BuildPolyline(city.Center, rebudgetedStops)
            };

            var prevPlaceObj = oldPlace ?? new Place(
                oldStop.PlaceId, itinerary.CityId, string.Empty, oldStop.Zone,
                oldStop.NameEs, oldStop.NameEn, oldStop.Category, oldStop.Scale, oldStop.MaxCapacity,
                string.Empty, string.Empty, Array.Empty<string>(), oldStop.Location,
                0, 60, OpeningHours.Empty, true, null, null, Array.Empty<Guid>());

            return new ReplanOutcome(
                updatedItinerary,
                oldStop.Order,
                oldStop.SubgroupLabel,
                prevPlaceObj,
                candidate,
                bannerEs,
                bannerEn);
        }

        throw new DomainException(
            422,
            ErrorCodes.NoReplacementAvailable,
            "No replacement available",
            $"No open establishment in '{itinerary.CityId}' has {oldStop.AssignedPartySize} free spots within budget in that time slot.");
    }

    private static TimeOnly? GetPreviousBlockEnd(IReadOnlyList<PlannedStop> stops, int targetIndex)
    {
        if (targetIndex == 0)
            return null;

        return stops[targetIndex - 1].DepartureTime;
    }

    private static TimeOnly? GetNextBlockStart(IReadOnlyList<PlannedStop> stops, int targetIndex)
    {
        if (targetIndex + 1 >= stops.Count)
            return null;

        return stops[targetIndex + 1].ArrivalTime;
    }

    private static (string BannerEs, string BannerEn) BuildReplacementBanners(
        PlannedStop oldStop,
        Place candidate,
        string subPrefixEs,
        string subPrefixEn,
        string timeRange,
        string? reason)
    {
        if (string.Equals(reason, "manual_change", StringComparison.OrdinalIgnoreCase))
        {
            return (
                $"Parada cambiada: {oldStop.NameEs} → {candidate.NameEs} ({timeRange}, cupo verificado).",
                $"Stop changed: {oldStop.NameEn} → {candidate.NameEn} ({timeRange}, verified capacity).");
        }

        if (string.Equals(reason, "expired", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(reason, "timeout", StringComparison.OrdinalIgnoreCase))
        {
            return (
                $"{oldStop.NameEs} sin respuesta → {subPrefixEs} a {candidate.NameEs} ({timeRange}, cupo verificado).",
                $"{oldStop.NameEn} did not respond → {subPrefixEn} to {candidate.NameEn} ({timeRange}, verified capacity).");
        }

        return (
            $"{oldStop.NameEs} sin cupo → {subPrefixEs} a {candidate.NameEs} ({timeRange}, cupo verificado).",
            $"{oldStop.NameEn} full → {subPrefixEn} to {candidate.NameEn} ({timeRange}, verified capacity).");
    }

    private static string BuildReplacementReasonEs(PlannedStop oldStop, Place candidate, TimeOnly arrival, int savedCentavos, string? reason)
    {
        var prefix = reason?.ToLowerInvariant() switch
        {
            "manual_change" => $"Cambiado desde {oldStop.NameEs}",
            "expired" or "timeout" => $"Reasignado al expirar la espera en {oldStop.NameEs}",
            _ => $"Reasignado tras falta de cupo en {oldStop.NameEs}"
        };

        if (savedCentavos > 0)
        {
            var bs = savedCentavos / 100m;
            return $"{prefix}, manteniendo horario {arrival:HH\\:mm} y ahorrando Bs {bs:0.##}.";
        }
        return $"{prefix}, manteniendo horario {arrival:HH\\:mm} con cupo verificado en {candidate.Zone}.";
    }

    private static string BuildReplacementReasonEn(PlannedStop oldStop, Place candidate, TimeOnly arrival, int savedCentavos, string? reason)
    {
        var prefix = reason?.ToLowerInvariant() switch
        {
            "manual_change" => $"Changed from {oldStop.NameEn}",
            "expired" or "timeout" => $"Reassigned after no response from {oldStop.NameEn}",
            _ => $"Reassigned after {oldStop.NameEn} had no capacity"
        };

        if (savedCentavos > 0)
        {
            var bs = savedCentavos / 100m;
            return $"{prefix}, keeping {arrival:HH\\:mm} schedule and saving Bs {bs:0.##}.";
        }
        return $"{prefix}, keeping {arrival:HH\\:mm} schedule with verified capacity in {candidate.Zone}.";
    }
}
