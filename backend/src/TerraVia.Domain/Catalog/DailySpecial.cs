namespace TerraVia.Domain.Catalog;

public sealed record DailySpecial(
    Guid Id,
    Guid PlaceId,
    DateOnly ValidDate,
    bool IsOpenToday,
    int? CapacityOverride,
    string? SpecialEs,
    string? SpecialEn,
    int? PriceCentavos,
    TimeOnly? AvailableUntil);
