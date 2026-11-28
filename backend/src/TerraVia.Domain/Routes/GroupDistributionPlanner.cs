using TerraVia.Domain.Catalog;

namespace TerraVia.Domain.Routes;

public sealed record SubgroupPairAssignment(
    Place PlaceA,
    int SizeA,
    int AvailableA,
    Place PlaceB,
    int SizeB,
    int AvailableB,
    double PairDistanceKm,
    double CombinedScore);

public static class GroupDistributionPlanner
{
    public static (int SizeA, int SizeB) SplitParty(int partySize)
    {
        var sizeA = (int)Math.Ceiling(partySize / 2.0);
        var sizeB = partySize - sizeA;
        return (sizeA, sizeB);
    }

    public static SubgroupPairAssignment? FindBestSubgroupPair(
        IReadOnlyList<RankedCandidate> candidates,
        int partySize,
        DayOfWeek day,
        TimeOnly arrival,
        TimeOnly departure,
        IReadOnlyDictionary<Guid, DailySpecial> dailyUpdates,
        IReadOnlyList<ExistingSlotReservation> activeReservations,
        IReadOnlySet<Guid> excludedPlaceIds,
        double maxClusterKm,
        Func<Place, bool>? categoryFilter = null)
    {
        if (partySize < 8)
            return null;

        var (sizeA, sizeB) = SplitParty(partySize);
        var eligible = new List<(RankedCandidate Candidate, int Available)>();

        foreach (var c in candidates)
        {
            var p = c.Place;
            if (excludedPlaceIds.Contains(p.Id))
                continue;

            if (categoryFilter is not null && !categoryFilter(p))
                continue;

            if (p.Category is not ("winery" or "farm" or "experience"))
                continue;

            dailyUpdates.TryGetValue(p.Id, out var du);
            if (!p.OpeningHours.IsOpenDuring(day, arrival, departure, du))
                continue;

            var avail = CapacityChecker.GetAvailableSpots(p, du, arrival, departure, activeReservations);
            if (avail >= sizeB)
                eligible.Add((c, avail));
        }

        SubgroupPairAssignment? best = null;
        for (var i = 0; i < eligible.Count; i++)
        {
            var (candA, availA) = eligible[i];
            if (availA < sizeA)
                continue;

            for (var j = 0; j < eligible.Count; j++)
            {
                if (i == j)
                    continue;

                var (candB, availB) = eligible[j];
                if (availB < sizeB)
                    continue;

                if (!string.Equals(candA.Place.Category, candB.Place.Category, StringComparison.Ordinal))
                    continue;

                var distKm = candA.Place.Location.DistanceKmTo(candB.Place.Location);
                if (distKm > maxClusterKm)
                    continue;

                // Prefer small producers and same zone
                var smallBonus = (candA.Place.IsSmallProducer ? 0.25 : 0.0) + (candB.Place.IsSmallProducer ? 0.25 : 0.0);
                var zoneBonus = string.Equals(candA.Place.Zone, candB.Place.Zone, StringComparison.Ordinal) ? 0.15 : 0.0;
                var score = candA.TotalScore + candB.TotalScore + smallBonus + zoneBonus - (distKm * 0.05);

                if (best is null || score > best.CombinedScore)
                {
                    best = new SubgroupPairAssignment(
                        candA.Place, sizeA, availA,
                        candB.Place, sizeB, availB,
                        distKm, score);
                }
            }
        }

        return best;
    }
}
