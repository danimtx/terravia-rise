using TerraVia.Domain.Common;

namespace TerraVia.Domain.Catalog;

public sealed record NearestStopInfo(Guid StopId, string LineId, int WalkMin);

public sealed record Place(
    Guid Id,
    string CityId,
    string Slug,
    string Zone,
    string NameEs,
    string NameEn,
    string Category,
    string Scale,
    int MaxCapacity,
    string DescriptionEs,
    string DescriptionEn,
    IReadOnlyList<string> Tags,
    LatLng Location,
    int PricePerPersonCentavos,
    int AvgVisitMin,
    OpeningHours OpeningHours,
    bool AcceptsReservations,
    long? ProducerTelegramChatId,
    NearestStopInfo? NearestStop,
    IReadOnlyList<Guid> SimilarPlaceIds)
{
    public int EffectiveMaxCapacity(DailySpecial? dailyUpdate)
        => dailyUpdate?.CapacityOverride ?? MaxCapacity;

    public int EffectivePricePerPersonCentavos(DailySpecial? dailyUpdate)
        => dailyUpdate?.PriceCentavos ?? PricePerPersonCentavos;

    public bool IsSmallProducer
        => DomainConstants.SmallProducerScales.Contains(Scale);
}
