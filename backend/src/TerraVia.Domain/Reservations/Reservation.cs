using TerraVia.Domain.Common;

namespace TerraVia.Domain.Reservations;

public sealed record Reservation(
    Guid Id,
    Guid? ItineraryId,
    int? StopOrder,
    Guid PlaceId,
    Guid ClientSessionId,
    Guid? AuthUserId,
    DateOnly VisitDate,
    TimeOnly ArrivalTime,
    TimeOnly DepartureTime,
    int PartySize,
    string? SubgroupLabel,
    string GroupType,
    string OriginRegion,
    string TouristLanguage,
    string? Note,
    string Status,
    Guid? ReplacedByPlaceId,
    bool IsSeedHistory,
    long? TelegramMessageId,
    DateTimeOffset? ProducerRespondedAt,
    DateTimeOffset CreatedAt,
    DateTimeOffset UpdatedAt);

public static class ReservationStateMachine
{
    public static bool CanTransition(string currentStatus, string targetStatus) => (currentStatus, targetStatus) switch
    {
        ("pending", "confirmed") => true,
        ("pending", "rejected") => true,
        ("pending", "cancelled") => true,
        ("pending", "expired") => true,
        _ => false
    };

    public static void EnsureCanRespond(string currentStatus)
    {
        if (!DomainConstants.ReservationStatuses.Contains(currentStatus))
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid reservation status", currentStatus);
    }
}
