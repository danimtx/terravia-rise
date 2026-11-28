using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;

namespace TerraVia.Domain.Routes;

public sealed record RankedCandidate(
    Place Place,
    double SemanticScore,
    double ProximityScore,
    double FairnessScore,
    double BudgetFitScore,
    double TotalScore);

public static class CandidateRanker
{
    public static double GetFairnessScore(string scale) => scale switch
    {
        "family" or "community" => 1.0,
        "artisanal" => 0.8,
        _ => 0.0
    };

    public static IReadOnlyList<RankedCandidate> Rank(
        IReadOnlyList<Place> places,
        LatLng referencePoint,
        int budgetCentavos,
        int partySize,
        string? intent,
        IReadOnlyDictionary<Guid, DailySpecial> dailyUpdates,
        IReadOnlyDictionary<Guid, double>? semanticScores,
        RoutingConfig config)
    {
        if (places.Count == 0)
            return Array.Empty<RankedCandidate>();

        var intentTokens = TokenizeIntent(intent);
        var maxDistKm = Math.Max(1.0, places.Max(p => referencePoint.DistanceKmTo(p.Location)));
        var maxPpBudget = Math.Max(1.0, budgetCentavos / (double)Math.Max(1, partySize));

        var ranked = new List<RankedCandidate>(places.Count);
        foreach (var place in places)
        {
            dailyUpdates.TryGetValue(place.Id, out var du);
            var pricePp = place.EffectivePricePerPersonCentavos(du);
            var distKm = referencePoint.DistanceKmTo(place.Location);

            var semantic = semanticScores is not null && semanticScores.TryGetValue(place.Id, out var s)
                ? Math.Clamp(s, 0.0, 1.0)
                : ComputeDeterministicIntentScore(place, intentTokens);

            var proximity = Math.Clamp(1.0 - (distKm / (maxDistKm * 1.1)), 0.0, 1.0);
            var fairness = GetFairnessScore(place.Scale);
            var budgetFit = pricePp <= 0
                ? 1.0
                : Math.Clamp(1.0 - (pricePp / maxPpBudget), 0.0, 1.0);

            var reputationBonus = place.RatingCount > 0 && place.IsSmallProducer
                ? Math.Clamp((place.RatingAvg - 4.0) * 0.04, 0.0, 0.04)
                : place.RatingCount > 0
                    ? Math.Clamp((place.RatingAvg - 4.0) * 0.02, 0.0, 0.02)
                    : 0.0;

            var total = config.WeightSemantic * semantic
                      + config.WeightProximity * proximity
                      + config.WeightFairness * fairness
                      + config.WeightBudgetFit * budgetFit
                      + reputationBonus;

            ranked.Add(new RankedCandidate(place, semantic, proximity, fairness, budgetFit, total));
        }

        ranked.Sort((a, b) =>
        {
            var cmp = b.TotalScore.CompareTo(a.TotalScore);
            if (cmp != 0) return cmp;
            var ratingCmp = b.Place.RatingAvg.CompareTo(a.Place.RatingAvg);
            if (ratingCmp != 0) return ratingCmp;
            return string.Compare(a.Place.NameEs, b.Place.NameEs, StringComparison.Ordinal);
        });

        return ranked;
    }

    public static IReadOnlyList<string> MatchIntentTags(Place place, string? intent)
    {
        if (string.IsNullOrWhiteSpace(intent))
            return place.Tags.Take(2).ToList();

        var tokens = TokenizeIntent(intent);
        var matched = place.Tags
            .Where(t => tokens.Any(tok => t.Contains(tok, StringComparison.OrdinalIgnoreCase)
                                       || tok.Contains(t.Replace('_', ' '), StringComparison.OrdinalIgnoreCase)))
            .Take(4)
            .ToList();

        if (matched.Count == 0 && place.Tags.Count > 0)
            matched.AddRange(place.Tags.Take(2));

        return matched;
    }

    private static string[] TokenizeIntent(string? intent)
    {
        if (string.IsNullOrWhiteSpace(intent))
            return Array.Empty<string>();

        return intent
            .Split([' ', ',', '.', ';', ':', '!', '?', '\t', '\n', '\r'], StringSplitOptions.RemoveEmptyEntries)
            .Select(t => t.Trim().ToLowerInvariant())
            .Where(t => t.Length >= 3)
            .Distinct(StringComparer.Ordinal)
            .ToArray();
    }

    private static double ComputeDeterministicIntentScore(Place place, string[] tokens)
    {
        if (tokens.Length == 0)
            return 0.5;

        var haystack = $"{place.NameEs} {place.NameEn} {place.DescriptionEs} {place.DescriptionEn} {place.Category} {place.Zone} {string.Join(' ', place.Tags)}"
            .ToLowerInvariant();

        var hits = 0;
        foreach (var token in tokens)
        {
            if (haystack.Contains(token, StringComparison.Ordinal))
                hits++;
        }

        return Math.Clamp(0.4 + (0.6 * hits / tokens.Length), 0.0, 1.0);
    }
}
