namespace TerraVia.Domain.Common;

public static class DomainConstants
{
    public static readonly IReadOnlySet<string> GroupTypes = new HashSet<string>(StringComparer.Ordinal)
    {
        "independent", "delegation", "operator"
    };

    public static readonly IReadOnlySet<string> OriginRegions = new HashSet<string>(StringComparer.Ordinal)
    {
        "tarija", "santa_cruz", "la_paz", "cochabamba",
        "chuquisaca", "oruro_potosi", "beni_pando", "international"
    };

    public static readonly IReadOnlySet<string> MobilityModes = new HashSet<string>(StringComparer.Ordinal)
    {
        "transit", "charter", "car"
    };

    public static readonly IReadOnlySet<string> Languages = new HashSet<string>(StringComparer.Ordinal)
    {
        "es", "en"
    };

    public static readonly IReadOnlySet<string> PlaceScales = new HashSet<string>(StringComparer.Ordinal)
    {
        "industrial", "artisanal", "family", "community"
    };

    public static readonly IReadOnlySet<string> SmallProducerScales = new HashSet<string>(StringComparer.Ordinal)
    {
        "family", "artisanal", "community"
    };

    public static readonly IReadOnlySet<string> PlaceCategories = new HashSet<string>(StringComparer.Ordinal)
    {
        "winery", "farm", "restaurant", "viewpoint", "lodging", "experience"
    };

    public static readonly IReadOnlySet<string> ReservationStatuses = new HashSet<string>(StringComparer.Ordinal)
    {
        "pending", "confirmed", "rejected", "cancelled", "expired"
    };

    public static readonly IReadOnlySet<string> Engines = new HashSet<string>(StringComparer.Ordinal)
    {
        "ai", "baseline", "ai_fallback_baseline"
    };
}
