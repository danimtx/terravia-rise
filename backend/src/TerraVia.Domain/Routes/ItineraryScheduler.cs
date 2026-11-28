using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;

namespace TerraVia.Domain.Routes;

public sealed record AiStopChoice(
    Guid PlaceId,
    string? Subgroup,
    string ReasonEs,
    string ReasonEn,
    IReadOnlyList<string> MatchedIntentTags);

public static class ItineraryScheduler
{
    public static ScheduledItinerary BuildBaselineItinerary(
        City city,
        DateOnly date,
        TimeOnly startTime,
        TimeOnly endTime,
        int budgetCentavos,
        int partySize,
        string groupType,
        string originRegion,
        string mobility,
        string? intent,
        IReadOnlyList<Place> allPlaces,
        IReadOnlyDictionary<string, TransportLine> transportLines,
        IReadOnlyDictionary<Guid, DailySpecial> dailyUpdates,
        IReadOnlyList<ExistingSlotReservation> activeReservations,
        IReadOnlySet<Guid> excludedPlaceIds,
        RoutingConfig config,
        IReadOnlyDictionary<Guid, double>? semanticScores = null,
        string engine = "baseline",
        string? customSummaryEs = null,
        string? customSummaryEn = null,
        int validationRepairs = 0,
        IReadOnlyList<string>? initialWarnings = null)
    {
        TravelTimeModel.ValidateMobilityForPartySize(mobility, partySize);

        var warnings = initialWarnings is not null ? initialWarnings.ToList() : new List<string>();
        CollectTransitDisruptionWarningsOrThrow(mobility, transportLines, warnings);

        var day = date.DayOfWeek;
        var activePlaces = allPlaces
            .Where(p => !excludedPlaceIds.Contains(p.Id))
            .Where(p => !dailyUpdates.TryGetValue(p.Id, out var du) || du.IsOpenToday)
            .ToList();

        if (activePlaces.Count == 0)
            throw new DomainException(422, ErrorCodes.NoCandidates, "No candidates available", "No active open places found for the selected city and date.");

        var mobilityEligible = FilterByMobilityAndReturn(activePlaces, mobility, startTime, endTime, transportLines, config);
        if (mobilityEligible.Count == 0)
            throw new DomainException(422, ErrorCodes.NoCandidates, "No candidates meet mobility/return constraints", "No places meet walking distance or safe return schedule constraints.");

        var ranked = CandidateRanker.Rank(
            mobilityEligible,
            city.Center,
            budgetCentavos,
            partySize,
            intent,
            dailyUpdates,
            semanticScores,
            config);

        var usedIds = new HashSet<Guid>(excludedPlaceIds);
        var stops = new List<PlannedStop>();
        var currentTime = startTime;
        var currentLocation = city.Center;
        string? currentLineId = null;
        var hasSubgroupRotation = false;
        var sawOpenInWindowButFull = false;
        var sawBudgetExceeded = false;

        // 1. Primary Morning/Experience Block (winery, farm, or experience) — supports Subgroup A/B rotation
        var experienceCandidates = ranked
            .Where(c => c.Place.Category is "winery" or "farm" or "experience")
            .ToList();

        if (experienceCandidates.Count == 0)
            experienceCandidates = ranked.Where(c => c.Place.Category != "restaurant").ToList();

        // Try single small-producer or compatible candidate first if partySize fits; if partySize >= 8 and small producers are smaller, prefer Subgroup A/B rotation!
        var primaryAdded = false;
        var shouldPreferRotation = partySize >= 8 &&
            experienceCandidates.Any(c =>
            {
                dailyUpdates.TryGetValue(c.Place.Id, out var du);
                return c.Place.IsSmallProducer && c.Place.EffectiveMaxCapacity(du) < partySize;
            });

        if (shouldPreferRotation)
        {
            primaryAdded = TryAppendSubgroupRotationBlock(
                experienceCandidates,
                city,
                day,
                endTime,
                partySize,
                originRegion,
                mobility,
                intent,
                transportLines,
                dailyUpdates,
                activeReservations,
                usedIds,
                config,
                ref currentTime,
                ref currentLocation,
                ref currentLineId,
                stops,
                budgetCentavos,
                ref sawBudgetExceeded);

            if (primaryAdded)
                hasSubgroupRotation = true;
        }

        if (!primaryAdded)
        {
            primaryAdded = TryAppendSingleStop(
                experienceCandidates,
                city,
                day,
                endTime,
                partySize,
                mobility,
                intent,
                transportLines,
                dailyUpdates,
                activeReservations,
                usedIds,
                config,
                ref currentTime,
                ref currentLocation,
                ref currentLineId,
                stops,
                budgetCentavos,
                ref sawOpenInWindowButFull,
                ref sawBudgetExceeded);
        }

        if (!primaryAdded && partySize >= 8 && !shouldPreferRotation)
        {
            primaryAdded = TryAppendSubgroupRotationBlock(
                experienceCandidates,
                city,
                day,
                endTime,
                partySize,
                originRegion,
                mobility,
                intent,
                transportLines,
                dailyUpdates,
                activeReservations,
                usedIds,
                config,
                ref currentTime,
                ref currentLocation,
                ref currentLineId,
                stops,
                budgetCentavos,
                ref sawBudgetExceeded);

            if (primaryAdded)
                hasSubgroupRotation = true;
        }

        // 2. Reunion Restaurant Stop (full partySize together, subgroupLabel = null)
        var restaurantCandidates = ranked
            .Where(c => c.Place.Category == "restaurant")
            .ToList();

        if (restaurantCandidates.Count > 0)
        {
            TryAppendSingleStop(
                restaurantCandidates,
                city,
                day,
                endTime,
                partySize,
                mobility,
                intent,
                transportLines,
                dailyUpdates,
                activeReservations,
                usedIds,
                config,
                ref currentTime,
                ref currentLocation,
                ref currentLineId,
                stops,
                budgetCentavos,
                ref sawOpenInWindowButFull,
                ref sawBudgetExceeded,
                reunionAfterSubgroups: hasSubgroupRotation);
        }

        // 3. Optional 3rd stop (viewpoint / experience / winery) if time and budget remain
        if (stops.Count > 0 && stops.Count < 3)
        {
            var afternoonCandidates = ranked
                .Where(c => !usedIds.Contains(c.Place.Id) && c.Place.Category is "viewpoint" or "experience" or "farm" or "winery")
                .ToList();

            TryAppendSingleStop(
                afternoonCandidates,
                city,
                day,
                endTime,
                partySize,
                mobility,
                intent,
                transportLines,
                dailyUpdates,
                activeReservations,
                usedIds,
                config,
                ref currentTime,
                ref currentLocation,
                ref currentLineId,
                stops,
                budgetCentavos,
                ref sawOpenInWindowButFull,
                ref sawBudgetExceeded);
        }

        // Fallback if neither primary nor restaurant matched, try ANY ranked place
        if (stops.Count == 0)
        {
            TryAppendSingleStop(
                ranked,
                city,
                day,
                endTime,
                partySize,
                mobility,
                intent,
                transportLines,
                dailyUpdates,
                activeReservations,
                usedIds,
                config,
                ref currentTime,
                ref currentLocation,
                ref currentLineId,
                stops,
                budgetCentavos,
                ref sawOpenInWindowButFull,
                ref sawBudgetExceeded);
        }

        if (stops.Count == 0)
        {
            if (sawBudgetExceeded)
                throw new DomainException(422, ErrorCodes.BudgetInfeasible, "Budget infeasible", "Available routes exceed the specified group budget.");

            if (sawOpenInWindowButFull)
                throw new DomainException(422, ErrorCodes.CapacityUnavailable, "Capacity unavailable", "No establishment or subgroup pair has sufficient free capacity in that time window.");

            throw new DomainException(422, ErrorCodes.NoCandidates, "No candidates available", "No establishments satisfy opening hours and safe return guarantees in that window.");
        }

        // Trim stops from the end if budget exceeded due to charter distance/return leg
        var finalResult = FinalizeAndTrimBudget(
            city,
            date,
            partySize,
            groupType,
            originRegion,
            mobility,
            hasSubgroupRotation,
            stops,
            transportLines,
            budgetCentavos,
            config,
            engine,
            customSummaryEs,
            customSummaryEn,
            ranked.Count,
            validationRepairs,
            warnings);

        return finalResult;
    }

    public static ScheduledItinerary ScheduleAndValidateAiSelection(
        City city,
        DateOnly date,
        TimeOnly startTime,
        TimeOnly endTime,
        int budgetCentavos,
        int partySize,
        string groupType,
        string originRegion,
        string mobility,
        string? intent,
        IReadOnlyList<AiStopChoice> aiChoices,
        string summaryEs,
        string summaryEn,
        IReadOnlyList<Place> allPlaces,
        IReadOnlyDictionary<string, TransportLine> transportLines,
        IReadOnlyDictionary<Guid, DailySpecial> dailyUpdates,
        IReadOnlyList<ExistingSlotReservation> activeReservations,
        IReadOnlySet<Guid> excludedPlaceIds,
        RoutingConfig config,
        int candidatesConsidered)
    {
        TravelTimeModel.ValidateMobilityForPartySize(mobility, partySize);

        var warnings = new List<string>();
        CollectTransitDisruptionWarningsOrThrow(mobility, transportLines, warnings);

        var placeMap = allPlaces.ToDictionary(p => p.Id);
        var day = date.DayOfWeek;
        var stops = new List<PlannedStop>();
        var usedIds = new HashSet<Guid>(excludedPlaceIds);
        var currentTime = startTime;
        var currentLocation = city.Center;
        string? currentLineId = null;
        var hasSubgroupRotation = false;
        var repairs = 0;

        for (var i = 0; i < aiChoices.Count; i++)
        {
            var choice = aiChoices[i];
            if (!placeMap.TryGetValue(choice.PlaceId, out var place) || usedIds.Contains(place.Id) ||
                IsOnSuspendedTransitLine(place, mobility, transportLines))
            {
                repairs++;
                continue;
            }

            // Check if this is Subgroup A followed immediately by Subgroup B
            if (choice.Subgroup == "A" && i + 1 < aiChoices.Count && aiChoices[i + 1].Subgroup == "B")
            {
                var choiceB = aiChoices[i + 1];
                if (placeMap.TryGetValue(choiceB.PlaceId, out var placeB) &&
                    !usedIds.Contains(placeB.Id) &&
                    !IsOnSuspendedTransitLine(placeB, mobility, transportLines) &&
                    place.Id != placeB.Id &&
                    partySize >= 8 &&
                    place.Location.DistanceKmTo(placeB.Location) <= config.SubgroupClusterMaxKm)
                {
                    var (sizeA, sizeB) = GroupDistributionPlanner.SplitParty(partySize);
                    if (TryBuildSubgroupPairStops(
                        city, day, endTime, partySize, originRegion, mobility,
                        place, sizeA, choice.ReasonEs, choice.ReasonEn, choice.MatchedIntentTags,
                        placeB, sizeB, choiceB.ReasonEs, choiceB.ReasonEn, choiceB.MatchedIntentTags,
                        transportLines, dailyUpdates, activeReservations, config,
                        ref currentTime, ref currentLocation, ref currentLineId, stops.Count,
                        out var stopA, out var stopB, out var newTime, out var newLoc, out var newLine))
                    {
                        stops.Add(stopA);
                        stops.Add(stopB);
                        usedIds.Add(place.Id);
                        usedIds.Add(placeB.Id);
                        currentTime = newTime;
                        currentLocation = newLoc;
                        currentLineId = newLine;
                        hasSubgroupRotation = true;
                        i++; // consumed B
                        continue;
                    }
                }
                repairs++;
                continue;
            }

            // Normal single stop (if AI tagged A/B alone without pair, repair to null if fits full party)
            if (choice.Subgroup is "A" or "B")
                repairs++;

            if (TryBuildSingleStop(
                city, day, endTime, partySize, mobility,
                place, choice.ReasonEs, choice.ReasonEn, choice.MatchedIntentTags,
                transportLines, dailyUpdates, activeReservations, config,
                currentTime, currentLocation, currentLineId, stops.Count + 1,
                out var singleStop, out var nextTime, out var nextLine, out _, out _))
            {
                stops.Add(singleStop);
                usedIds.Add(place.Id);
                currentTime = nextTime;
                currentLocation = place.Location;
                currentLineId = nextLine;
            }
            else
            {
                repairs++;
            }
        }

        if (stops.Count == 0)
            throw new DomainException(422, ErrorCodes.NoCandidates, "AI selection yielded no valid stops", "AI selected stops failed capacity or schedule checks.");

        return FinalizeAndTrimBudget(
            city,
            date,
            partySize,
            groupType,
            originRegion,
            mobility,
            hasSubgroupRotation,
            stops,
            transportLines,
            budgetCentavos,
            config,
            "ai",
            summaryEs,
            summaryEn,
            candidatesConsidered,
            repairs,
            warnings);
    }

    private static void CollectTransitDisruptionWarningsOrThrow(
        string mobility,
        IReadOnlyDictionary<string, TransportLine> transportLines,
        List<string> warnings)
    {
        if (mobility != "transit" || transportLines.Count == 0)
            return;

        var suspended = transportLines.Values.Where(l => !l.IsOperational).ToList();
        if (suspended.Count == 0)
            return;

        if (suspended.Count == transportLines.Count)
        {
            throw new DomainException(
                422,
                ErrorCodes.TransitSuspended,
                "Transporte público suspendido hoy",
                "Hoy no hay servicio de trufis/micros rurales por paro o bloqueo. Puedes cambiar a movilidad propia/taxi o consultar lugares cercanos.");
        }

        foreach (var line in suspended)
        {
            warnings.Add($"TRANSPORT_DISRUPTION: Línea {line.NameEs} sin servicio hoy ({line.StatusMessageEs ?? "Paro/Bloqueo"}) — recorrido calculado solo por rutas habilitadas.");
        }
    }

    private static bool IsOnSuspendedTransitLine(
        Place place,
        string mobility,
        IReadOnlyDictionary<string, TransportLine> transportLines)
    {
        if (mobility != "transit" || place.NearestStop is null)
            return false;

        return transportLines.TryGetValue(place.NearestStop.LineId, out var line) && !line.IsOperational;
    }

    private static List<Place> FilterByMobilityAndReturn(
        IReadOnlyList<Place> places,
        string mobility,
        TimeOnly startTime,
        TimeOnly endTime,
        IReadOnlyDictionary<string, TransportLine> transportLines,
        RoutingConfig config)
    {
        if (mobility != "transit")
            return places.ToList();

        return places.Where(p =>
        {
            if (p.NearestStop is null || p.NearestStop.WalkMin > config.MaxTransitWalkMinutes)
                return false;

            if (!transportLines.TryGetValue(p.NearestStop.LineId, out var line) || !line.IsOperational)
                return false;

            return startTime >= line.FirstDeparture && startTime <= line.LastDeparture;
        }).ToList();
    }

    private static bool TryAppendSubgroupRotationBlock(
        IReadOnlyList<RankedCandidate> candidates,
        City city,
        DayOfWeek day,
        TimeOnly endTime,
        int partySize,
        string originRegion,
        string mobility,
        string? intent,
        IReadOnlyDictionary<string, TransportLine> transportLines,
        IReadOnlyDictionary<Guid, DailySpecial> dailyUpdates,
        IReadOnlyList<ExistingSlotReservation> activeReservations,
        HashSet<Guid> usedIds,
        RoutingConfig config,
        ref TimeOnly currentTime,
        ref LatLng currentLocation,
        ref string? currentLineId,
        List<PlannedStop> stops,
        int budgetCentavos,
        ref bool sawBudgetExceeded)
    {
        var anchorStart = currentTime;
        // Estimate travel leg to cluster centroid (~15km or nearest candidate)
        var approxFirst = candidates.FirstOrDefault(c => !usedIds.Contains(c.Place.Id))?.Place;
        if (approxFirst is null)
            return false;

        var estLegMin = EstimateTravelMinutes(currentLocation, approxFirst, mobility, currentLineId, transportLines, config);
        if (!TryAddMinutesSafe(anchorStart, estLegMin, out var estArrival))
            return false;

        if (!TryAddMinutesSafe(estArrival, approxFirst.AvgVisitMin, out var estDeparture) || estDeparture > endTime)
            return false;

        var pair = GroupDistributionPlanner.FindBestSubgroupPair(
            candidates,
            partySize,
            day,
            estArrival,
            estDeparture,
            dailyUpdates,
            activeReservations,
            usedIds,
            config.SubgroupClusterMaxKm);

        if (pair is null)
            return false;

        var tagsA = CandidateRanker.MatchIntentTags(pair.PlaceA, intent);
        var tagsB = CandidateRanker.MatchIntentTags(pair.PlaceB, intent);
        var distMeters = (int)Math.Round(pair.PairDistanceKm * 1000.0);

        var reasonAEs = $"Subgrupo A ({pair.SizeA} personas): cupo verificado ({pair.AvailableA} disp.) en {pair.PlaceA.Zone}.";
        var reasonAEn = $"Subgroup A ({pair.SizeA} guests): verified capacity ({pair.AvailableA} avail.) in {pair.PlaceA.Zone}.";
        var reasonBEs = $"Subgrupo B ({pair.SizeB} personas) en paralelo a {distMeters} m para no saturar el aforo rural.";
        var reasonBEn = $"Subgroup B ({pair.SizeB} guests) simultaneously {distMeters} m away to respect rural capacity.";

        if (!TryBuildSubgroupPairStops(
            city, day, endTime, partySize, originRegion, mobility,
            pair.PlaceA, pair.SizeA, reasonAEs, reasonAEn, tagsA,
            pair.PlaceB, pair.SizeB, reasonBEs, reasonBEn, tagsB,
            transportLines, dailyUpdates, activeReservations, config,
            ref currentTime, ref currentLocation, ref currentLineId, stops.Count,
            out var stopA, out var stopB, out var newTime, out var newLoc, out var newLine))
        {
            return false;
        }

        // Check interim budget feasibility
        var testStops = stops.Concat([stopA, stopB]).ToList();
        var dummyReturn = BuildReturnTrip(city.Center, newLoc, newTime, mobility, newLine, null, partySize, transportLines);
        var (_, _, testBudget) = BudgetCalculator.RecomputeBudget(city.Center, testStops, dummyReturn, mobility, partySize, budgetCentavos, config);
        if (testBudget.TotalCentavos > budgetCentavos)
        {
            sawBudgetExceeded = true;
            return false;
        }

        stops.Add(stopA);
        stops.Add(stopB);
        usedIds.Add(pair.PlaceA.Id);
        usedIds.Add(pair.PlaceB.Id);
        currentTime = newTime;
        currentLocation = newLoc;
        currentLineId = newLine;
        return true;
    }

    private static bool TryAppendSingleStop(
        IReadOnlyList<RankedCandidate> candidates,
        City city,
        DayOfWeek day,
        TimeOnly endTime,
        int partySize,
        string mobility,
        string? intent,
        IReadOnlyDictionary<string, TransportLine> transportLines,
        IReadOnlyDictionary<Guid, DailySpecial> dailyUpdates,
        IReadOnlyList<ExistingSlotReservation> activeReservations,
        HashSet<Guid> usedIds,
        RoutingConfig config,
        ref TimeOnly currentTime,
        ref LatLng currentLocation,
        ref string? currentLineId,
        List<PlannedStop> stops,
        int budgetCentavos,
        ref bool sawOpenInWindowButFull,
        ref bool sawBudgetExceeded,
        bool reunionAfterSubgroups = false)
    {
        foreach (var candidate in candidates)
        {
            var place = candidate.Place;
            if (usedIds.Contains(place.Id))
                continue;

            var tags = CandidateRanker.MatchIntentTags(place, intent);
            var reasonEs = reunionAfterSubgroups
                ? $"Reencuentro del grupo completo ({partySize} pers.) con cupo verificado."
                : $"Cupo verificado para {partySize} personas acorde a tus preferencias en {place.Zone}.";
            var reasonEn = reunionAfterSubgroups
                ? $"Full group reunion ({partySize} guests) with verified capacity."
                : $"Verified capacity for {partySize} guests matching your preferences in {place.Zone}.";

            if (!TryBuildSingleStop(
                city, day, endTime, partySize, mobility,
                place, reasonEs, reasonEn, tags,
                transportLines, dailyUpdates, activeReservations, config,
                currentTime, currentLocation, currentLineId, stops.Count + 1,
                out var stop, out var nextTime, out var nextLine, out var openButFull, out var failedReturn))
            {
                if (openButFull) sawOpenInWindowButFull = true;
                _ = failedReturn;
                continue;
            }

            var testStops = stops.Concat([stop]).ToList();
            var dummyReturn = BuildReturnTrip(city.Center, place.Location, nextTime, mobility, nextLine, place.NearestStop?.StopId, partySize, transportLines);
            var (_, _, testBudget) = BudgetCalculator.RecomputeBudget(city.Center, testStops, dummyReturn, mobility, partySize, budgetCentavos, config);
            if (testBudget.TotalCentavos > budgetCentavos)
            {
                sawBudgetExceeded = true;
                continue;
            }

            stops.Add(stop);
            usedIds.Add(place.Id);
            currentTime = nextTime;
            currentLocation = place.Location;
            currentLineId = nextLine;
            return true;
        }

        return false;
    }

    private static bool TryBuildSubgroupPairStops(
        City city,
        DayOfWeek day,
        TimeOnly endTime,
        int partySize,
        string originRegion,
        string mobility,
        Place placeA,
        int sizeA,
        string reasonAEs,
        string reasonAEn,
        IReadOnlyList<string> tagsA,
        Place placeB,
        int sizeB,
        string reasonBEs,
        string reasonBEn,
        IReadOnlyList<string> tagsB,
        IReadOnlyDictionary<string, TransportLine> transportLines,
        IReadOnlyDictionary<Guid, DailySpecial> dailyUpdates,
        IReadOnlyList<ExistingSlotReservation> activeReservations,
        RoutingConfig config,
        ref TimeOnly currentTime,
        ref LatLng currentLocation,
        ref string? currentLineId,
        int currentStopCount,
        out PlannedStop stopA,
        out PlannedStop stopB,
        out TimeOnly blockEnd,
        out LatLng blockAnchorLocation,
        out string? newLineId)
    {
        stopA = default!;
        stopB = default!;
        blockEnd = currentTime;
        blockAnchorLocation = currentLocation;
        newLineId = currentLineId;
        _ = originRegion;

        var centroid = LatLng.Centroid(placeA.Location, placeB.Location);
        var legA = BuildTransportLeg(currentLocation, centroid, placeA, mobility, partySize, currentLineId, transportLines, config);
        if (!TryAddMinutesSafe(currentTime, legA.DurationMin, out var arrival))
            return false;

        if (!TryAddMinutesSafe(arrival, placeA.AvgVisitMin, out var depA) ||
            !TryAddMinutesSafe(arrival, placeB.AvgVisitMin, out var depB))
            return false;

        var end = depA > depB ? depA : depB;
        if (end > endTime)
            return false;

        // Safe return check for transit
        if (mobility == "transit" && !CheckSafeReturnForPlaces([placeA, placeB], end, transportLines, config))
            return false;

        dailyUpdates.TryGetValue(placeA.Id, out var duA);
        dailyUpdates.TryGetValue(placeB.Id, out var duB);

        if (!placeA.OpeningHours.IsOpenDuring(day, arrival, depA, duA) ||
            !placeB.OpeningHours.IsOpenDuring(day, arrival, depB, duB))
            return false;

        var availA = CapacityChecker.GetAvailableSpots(placeA, duA, arrival, depA, activeReservations);
        var availB = CapacityChecker.GetAvailableSpots(placeB, duB, arrival, depB, activeReservations);
        if (availA < sizeA || availB < sizeB)
            return false;

        var charterUnits = mobility == "charter"
            ? TravelTimeModel.CalculateCharterUnits(partySize, config.CharterMinibusCap)
            : 2;

        var legBDuration = mobility == "charter" && charterUnits >= 2
            ? 0
            : Math.Min(5, TravelTimeModel.CalculateWalkMinutes(placeA.Location.DistanceKmTo(placeB.Location)));

        var legB = new PlannedTransportLeg(mobility, legA.LineId, 0, legBDuration, 0);

        stopA = new PlannedStop(
            currentStopCount + 1,
            placeA.Id,
            placeA.Zone,
            placeA.NameEs,
            placeA.NameEn,
            placeA.Category,
            placeA.Scale,
            placeA.EffectiveMaxCapacity(duA),
            availA,
            sizeA,
            "A",
            placeA.Location,
            arrival,
            depA,
            placeA.EffectivePricePerPersonCentavos(duA) * sizeA,
            legA,
            reasonAEs,
            reasonAEn,
            tagsA,
            ToSpecialSummary(duA),
            IsParallelSecondSubgroup: false);

        stopB = new PlannedStop(
            currentStopCount + 2,
            placeB.Id,
            placeB.Zone,
            placeB.NameEs,
            placeB.NameEn,
            placeB.Category,
            placeB.Scale,
            placeB.EffectiveMaxCapacity(duB),
            availB,
            sizeB,
            "B",
            placeB.Location,
            arrival,
            depB,
            placeB.EffectivePricePerPersonCentavos(duB) * sizeB,
            legB,
            reasonBEs,
            reasonBEn,
            tagsB,
            ToSpecialSummary(duB),
            IsParallelSecondSubgroup: true);

        blockEnd = end;
        blockAnchorLocation = centroid;
        newLineId = legA.LineId;
        return true;
    }

    private static bool TryBuildSingleStop(
        City city,
        DayOfWeek day,
        TimeOnly endTime,
        int partySize,
        string mobility,
        Place place,
        string reasonEs,
        string reasonEn,
        IReadOnlyList<string> tags,
        IReadOnlyDictionary<string, TransportLine> transportLines,
        IReadOnlyDictionary<Guid, DailySpecial> dailyUpdates,
        IReadOnlyList<ExistingSlotReservation> activeReservations,
        RoutingConfig config,
        TimeOnly currentTime,
        LatLng currentLocation,
        string? currentLineId,
        int order,
        out PlannedStop stop,
        out TimeOnly departure,
        out string? nextLineId,
        out bool openButFull,
        out bool failedSafeReturn)
    {
        stop = default!;
        departure = currentTime;
        nextLineId = currentLineId;
        openButFull = false;
        failedSafeReturn = false;
        _ = city;

        var leg = BuildTransportLeg(currentLocation, place.Location, place, mobility, partySize, currentLineId, transportLines, config);
        if (!TryAddMinutesSafe(currentTime, leg.DurationMin, out var arrival))
            return false;

        if (!TryAddMinutesSafe(arrival, place.AvgVisitMin, out departure) || departure > endTime)
            return false;

        if (mobility == "transit" && !CheckSafeReturnForPlaces([place], departure, transportLines, config))
        {
            failedSafeReturn = true;
            return false;
        }

        dailyUpdates.TryGetValue(place.Id, out var du);
        if (!place.OpeningHours.IsOpenDuring(day, arrival, departure, du))
            return false;

        var avail = CapacityChecker.GetAvailableSpots(place, du, arrival, departure, activeReservations);
        if (avail < partySize)
        {
            openButFull = true;
            return false;
        }

        stop = new PlannedStop(
            order,
            place.Id,
            place.Zone,
            place.NameEs,
            place.NameEn,
            place.Category,
            place.Scale,
            place.EffectiveMaxCapacity(du),
            avail,
            partySize,
            null,
            place.Location,
            arrival,
            departure,
            place.EffectivePricePerPersonCentavos(du) * partySize,
            leg,
            reasonEs,
            reasonEn,
            tags,
            ToSpecialSummary(du),
            IsParallelSecondSubgroup: false);

        nextLineId = leg.LineId;
        return true;
    }

    private static ScheduledItinerary FinalizeAndTrimBudget(
        City city,
        DateOnly date,
        int partySize,
        string groupType,
        string originRegion,
        string mobility,
        bool hasSubgroupRotation,
        List<PlannedStop> stops,
        IReadOnlyDictionary<string, TransportLine> transportLines,
        int budgetCentavos,
        RoutingConfig config,
        string engine,
        string? customSummaryEs,
        string? customSummaryEn,
        int candidatesConsidered,
        int validationRepairs,
        List<string> warnings)
    {
        // Trim last stop(s) if total with return trip exceeds budget (keeping at least 1 stop or 1 A/B pair)
        while (stops.Count > 1)
        {
            var last = stops[^1];
            var candidateReturn = BuildReturnTrip(
                city.Center,
                last.Location,
                GetBlockEnd(stops),
                mobility,
                last.TransportToHere.LineId,
                null,
                partySize,
                transportLines);

            var (_, _, testBudget) = BudgetCalculator.RecomputeBudget(city.Center, stops, candidateReturn, mobility, partySize, budgetCentavos, config);
            if (testBudget.TotalCentavos <= budgetCentavos)
                break;

            if (last.IsParallelSecondSubgroup && stops.Count == 2)
                break;

            stops.RemoveAt(stops.Count - 1);
            if (last.IsParallelSecondSubgroup && stops.Count > 0 && stops[^1].SubgroupLabel == "A")
            {
                stops.RemoveAt(stops.Count - 1);
                hasSubgroupRotation = false;
            }
            validationRepairs++;
        }

        var lastStop = stops[^1];
        var returnTrip = BuildReturnTrip(
            city.Center,
            lastStop.Location,
            GetBlockEnd(stops),
            mobility,
            lastStop.TransportToHere.LineId,
            null,
            partySize,
            transportLines);

        var (budgetedStops, budgetedReturn, budget) = BudgetCalculator.RecomputeBudget(
            city.Center, stops, returnTrip, mobility, partySize, budgetCentavos, config);

        if (budget.TotalCentavos > budgetCentavos)
        {
            throw new DomainException(
                422,
                ErrorCodes.BudgetInfeasible,
                "Budget infeasible",
                $"Minimum viable route costs {budget.TotalCentavos} centavos, exceeding limit of {budgetCentavos} centavos.");
        }

        var reordered = budgetedStops
            .Select((s, idx) => s with { Order = idx + 1 })
            .ToList();

        var polyline = BuildPolyline(city.Center, reordered);

        var defaultSummaryEs = hasSubgroupRotation
            ? $"Recorrido para {partySize} personas con rotación en Subgrupos A y B y {reordered.Count} paradas verificadas."
            : $"Recorrido para {partySize} personas con {reordered.Count} paradas verificadas y presupuesto asegurado.";
        var defaultSummaryEn = hasSubgroupRotation
            ? $"Itinerary for {partySize} guests with Subgroup A/B rotation and {reordered.Count} verified stops."
            : $"Itinerary for {partySize} guests with {reordered.Count} verified stops within budget.";

        return new ScheduledItinerary(
            Guid.NewGuid(),
            engine,
            city.Id,
            date,
            partySize,
            groupType,
            originRegion,
            hasSubgroupRotation,
            0,
            null,
            null,
            reordered,
            budgetedReturn,
            budget,
            new PlannedGuarantees(true, true, true, true),
            polyline,
            string.IsNullOrWhiteSpace(customSummaryEs) ? defaultSummaryEs : customSummaryEs,
            string.IsNullOrWhiteSpace(customSummaryEn) ? defaultSummaryEn : customSummaryEn,
            candidatesConsidered,
            validationRepairs,
            warnings);
    }

    public static IReadOnlyList<LatLng> BuildPolyline(LatLng cityCenter, IReadOnlyList<PlannedStop> stops)
    {
        var points = new List<LatLng>(stops.Count + 2) { cityCenter };
        foreach (var s in stops)
            points.Add(s.Location);
        points.Add(cityCenter);
        return points;
    }

    private static TimeOnly GetBlockEnd(IReadOnlyList<PlannedStop> stops)
    {
        if (stops.Count >= 2 && stops[^1].IsParallelSecondSubgroup)
        {
            var depA = stops[^2].DepartureTime;
            var depB = stops[^1].DepartureTime;
            return depA > depB ? depA : depB;
        }
        return stops[^1].DepartureTime;
    }

    private static PlannedTransportLeg BuildTransportLeg(
        LatLng from,
        LatLng to,
        Place targetPlace,
        string mobility,
        int partySize,
        string? currentLineId,
        IReadOnlyDictionary<string, TransportLine> transportLines,
        RoutingConfig config)
    {
        var distKm = Math.Max(0.2, from.DistanceKmTo(to));

        if (mobility == "transit")
        {
            var lineId = targetPlace.NearestStop?.LineId;
            var walkMin = targetPlace.NearestStop?.WalkMin ?? TravelTimeModel.CalculateWalkMinutes(0.3);
            var line = lineId is not null && transportLines.TryGetValue(lineId, out var l) ? l : null;
            var rideMin = line is not null
                ? Math.Max(10, Math.Min(line.AvgDurationMin, (int)Math.Ceiling(distKm * 2.2)))
                : (int)Math.Ceiling(distKm * 2.5);
            var cost = currentLineId == lineId && currentLineId is not null
                ? 0 // already on same corridor
                : (line?.FareCentavos ?? 700) * partySize;

            return new PlannedTransportLeg("transit", lineId, cost, rideMin + walkMin, walkMin);
        }

        if (mobility == "charter")
        {
            var dur = TravelTimeModel.CalculateCharterLegMinutes(distKm, config.GroupBoardingBufferMinutes);
            return new PlannedTransportLeg("charter", null, 0, dur, 0);
        }

        return new PlannedTransportLeg("car", null, 0, TravelTimeModel.CalculateCarLegMinutes(distKm), 0);
    }

    private static PlannedReturnTrip BuildReturnTrip(
        LatLng cityCenter,
        LatLng lastLocation,
        TimeOnly departureTime,
        string mobility,
        string? currentLineId,
        Guid? boardingStopId,
        int partySize,
        IReadOnlyDictionary<string, TransportLine> transportLines)
    {
        _ = cityCenter;
        _ = lastLocation;

        if (mobility == "transit")
        {
            TransportLine? line = null;
            if (currentLineId is not null)
                transportLines.TryGetValue(currentLineId, out line);

            var cost = (line?.FareCentavos ?? 700) * partySize;
            return new PlannedReturnTrip(
                "transit",
                line?.Id ?? currentLineId,
                boardingStopId,
                departureTime,
                line?.LastReturnDeparture,
                cost);
        }

        return new PlannedReturnTrip(mobility, null, null, departureTime, null, 0);
    }

    private static bool CheckSafeReturnForPlaces(
        IEnumerable<Place> places,
        TimeOnly departure,
        IReadOnlyDictionary<string, TransportLine> transportLines,
        RoutingConfig config)
    {
        foreach (var place in places)
        {
            if (place.NearestStop is null || place.NearestStop.WalkMin > config.MaxTransitWalkMinutes)
                return false;

            if (!transportLines.TryGetValue(place.NearestStop.LineId, out var line))
                return false;

            if (!TryAddMinutesSafe(departure, place.NearestStop.WalkMin, out var boarding))
                return false;

            if (!TravelTimeModel.IsSafeReturn(boarding, line.LastReturnDeparture))
                return false;
        }
        return true;
    }

    private static int EstimateTravelMinutes(
        LatLng from,
        Place target,
        string mobility,
        string? currentLineId,
        IReadOnlyDictionary<string, TransportLine> transportLines,
        RoutingConfig config)
    {
        _ = currentLineId;
        var distKm = Math.Max(0.5, from.DistanceKmTo(target.Location));
        if (mobility == "transit")
        {
            var walk = target.NearestStop?.WalkMin ?? 5;
            var ride = target.NearestStop is not null && transportLines.TryGetValue(target.NearestStop.LineId, out var l)
                ? Math.Min(l.AvgDurationMin, 35)
                : 25;
            return ride + walk;
        }
        return mobility == "charter"
            ? TravelTimeModel.CalculateCharterLegMinutes(distKm, config.GroupBoardingBufferMinutes)
            : TravelTimeModel.CalculateCarLegMinutes(distKm);
    }

    private static PlannedDailySpecialSummary? ToSpecialSummary(DailySpecial? du)
    {
        if (du is null || (string.IsNullOrWhiteSpace(du.SpecialEs) && string.IsNullOrWhiteSpace(du.SpecialEn) && du.PriceCentavos is null))
            return null;

        return new PlannedDailySpecialSummary(du.SpecialEs, du.SpecialEn, du.PriceCentavos, du.AvailableUntil);
    }

    public static bool TryAddMinutesSafe(TimeOnly time, int minutes, out TimeOnly result)
    {
        var totalMin = (time.Hour * 60) + time.Minute + minutes;
        if (totalMin < 0 || totalMin > 23 * 60 + 59)
        {
            result = default;
            return false;
        }
        result = new TimeOnly(totalMin / 60, totalMin % 60);
        return true;
    }
}
