using TerraVia.Domain.Common;
using TerraVia.Domain.Routes;

namespace TerraVia.Application.Routes;

public static class RouteRequestValidator
{
    private static readonly TimeOnly MinStartTime = new(6, 0);
    private static readonly TimeOnly MaxStartTime = new(20, 0);
    private static readonly TimeOnly MaxEndTime = new(23, 30);

    public static ValidatedRouteRequest Validate(RouteRequest req)
    {
        if (string.IsNullOrWhiteSpace(req.CityId))
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid cityId", "cityId is required.");

        if (req.StartTime < MinStartTime || req.StartTime > MaxStartTime)
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid startTime", "startTime must be between 06:00 and 20:00.");

        if (req.EndTime > MaxEndTime || req.EndTime <= req.StartTime)
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid endTime", "endTime must be after startTime and <= 23:30.");

        var windowMinutes = (req.EndTime.Hour * 60 + req.EndTime.Minute) - (req.StartTime.Hour * 60 + req.StartTime.Minute);
        if (windowMinutes < 120)
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Time window too short", "endTime - startTime must be at least 120 minutes.");

        if (req.BudgetCentavos < 5000 || req.BudgetCentavos > 3_000_000)
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid budgetCentavos", "budgetCentavos must be between 5000 and 3000000.");

        if (req.PartySize < 1 || req.PartySize > 60)
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid partySize", "partySize must be between 1 and 60.");

        if (string.IsNullOrWhiteSpace(req.Mobility) || !DomainConstants.MobilityModes.Contains(req.Mobility))
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid mobility", "mobility must be 'transit', 'charter', or 'car'.");

        if (string.IsNullOrWhiteSpace(req.Language) || !DomainConstants.Languages.Contains(req.Language))
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid language", "language must be 'es' or 'en'.");

        var groupType = string.IsNullOrWhiteSpace(req.GroupType)
            ? (req.PartySize <= 6 ? "independent" : "delegation")
            : req.GroupType;

        if (!DomainConstants.GroupTypes.Contains(groupType))
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid groupType", "groupType must be 'independent', 'delegation', or 'operator'.");

        var originRegion = string.IsNullOrWhiteSpace(req.OriginRegion) ? "tarija" : req.OriginRegion;
        if (!DomainConstants.OriginRegions.Contains(originRegion))
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid originRegion", $"originRegion '{originRegion}' is not supported.");

        if (req.Intent is { Length: > 240 })
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Intent too long", "intent must be at most 240 characters.");

        if (req.ExcludePlaceIds is { Count: > 20 })
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Too many excludePlaceIds", "excludePlaceIds supports at most 20 UUIDs.");

        TravelTimeModel.ValidateMobilityForPartySize(req.Mobility, req.PartySize);

        var excluded = req.ExcludePlaceIds is null
            ? new HashSet<Guid>()
            : req.ExcludePlaceIds.ToHashSet();

        return new ValidatedRouteRequest(
            req.CityId.Trim(),
            req.Date,
            req.StartTime,
            req.EndTime,
            req.BudgetCentavos,
            req.PartySize,
            groupType,
            originRegion,
            req.Mobility,
            req.Intent?.Trim(),
            req.Language,
            excluded);
    }
}
