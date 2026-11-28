using TerraVia.Domain.Catalog;
using TerraVia.Domain.Reservations;

namespace TerraVia.Application.Reservations;

public interface IReservationRepository
{
    Task<Reservation?> GetByIdAsync(Guid reservationId, CancellationToken ct = default);
    Task<IReadOnlyList<Reservation>> GetByItineraryAsync(Guid itineraryId, CancellationToken ct = default);

    Task<(Reservation Created, int OccupiedAfter)> CreateSingleTransactionalAsync(
        Place place,
        Guid? itineraryId,
        int? stopOrder,
        string? subgroupLabel,
        Guid clientSessionId,
        Guid? authUserId,
        DateOnly visitDate,
        TimeOnly arrivalTime,
        TimeOnly departureTime,
        int partySize,
        string groupType,
        string originRegion,
        string touristLanguage,
        string? note,
        CancellationToken ct = default);

    Task<BatchInsertResult> CreateBatchTransactionalAsync(
        Guid itineraryId,
        Guid clientSessionId,
        Guid? authUserId,
        IReadOnlyList<BatchReservationCandidate> candidates,
        CancellationToken ct = default);

    Task UpdateTelegramMessageIdAsync(Guid reservationId, long messageId, CancellationToken ct = default);

    Task<bool> ConfirmReservationIdempotentAsync(Guid reservationId, CancellationToken ct = default);

    Task<bool> RejectReservationAtomicAsync(
        Guid reservationId,
        Guid? replacedByPlaceId,
        CancellationToken ct = default);

    Task<IReadOnlyList<ExpiredOrCancelledReservationInfo>> ExpirePendingReservationsAsync(
        TimeSpan maxAge,
        CancellationToken ct = default);

    Task<IReadOnlyList<ExpiredOrCancelledReservationInfo>> CancelActiveItineraryStopReservationsAsync(
        Guid itineraryId,
        Guid placeId,
        string? subgroupLabel,
        Guid? replacedByPlaceId,
        CancellationToken ct = default);

    Task<(double NewRatingAvg, int NewRatingCount)> InsertPlaceRatingAsync(
        Guid placeId,
        Guid reservationId,
        Guid clientSessionId,
        int stars,
        string? comment,
        CancellationToken ct = default);
}

public sealed record ExpiredOrCancelledReservationInfo(
    Guid ReservationId,
    Guid PlaceId,
    string PlaceNameEs,
    long? ProducerTelegramChatId,
    long? TelegramMessageId,
    DateOnly VisitDate,
    TimeOnly ArrivalTime,
    TimeOnly DepartureTime,
    int PartySize,
    string? SubgroupLabel);

public interface INotificationProvider
{
    Task<long?> SendReservationRequestAsync(
        long chatId,
        Reservation reservation,
        Place place,
        int effectiveMaxCapacity,
        int occupiedIfAccepted,
        CancellationToken ct = default);

    Task NotifyReservationExpiredAsync(
        ExpiredOrCancelledReservationInfo reservation,
        int timeoutMinutes,
        CancellationToken ct = default);

    Task NotifyReservationCancelledByVisitorAsync(
        ExpiredOrCancelledReservationInfo reservation,
        string? reason,
        CancellationToken ct = default);
}

public interface IReservationService
{
    Task<ReservationDto> CreateSingleReservationAsync(
        CreateReservationRequest request,
        Guid clientSessionId,
        Guid? authUserId,
        CancellationToken ct = default);
}
