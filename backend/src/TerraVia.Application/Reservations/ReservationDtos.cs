using TerraVia.Domain.Reservations;

namespace TerraVia.Application.Reservations;

public sealed record ReservationDto(
    Guid ReservationId,
    Guid? ItineraryId,
    int? StopOrder,
    Guid PlaceId,
    string? SubgroupLabel,
    DateOnly VisitDate,
    TimeOnly ArrivalTime,
    TimeOnly DepartureTime,
    int PartySize,
    string GroupType,
    string OriginRegion,
    string TouristLanguage,
    string Status,
    Guid? ReplacedByPlaceId,
    bool? NotificationSent,
    DateTimeOffset? ProducerRespondedAt,
    DateTimeOffset UpdatedAt,
    DateTimeOffset? ExpiresAt = null);

public sealed record ItineraryReservationSummaryDto(
    Guid ReservationId,
    int? StopOrder,
    Guid PlaceId,
    string? SubgroupLabel,
    int PartySize,
    TimeOnly ArrivalTime,
    TimeOnly DepartureTime,
    string Status,
    Guid? ReplacedByPlaceId,
    DateTimeOffset UpdatedAt,
    DateTimeOffset? ExpiresAt = null);

public sealed record ItineraryReservationsResponse(
    Guid ItineraryId,
    int ReplanCount,
    IReadOnlyList<ItineraryReservationSummaryDto> Reservations);

public sealed record CreateReservationRequest(
    Guid PlaceId,
    Guid? ItineraryId,
    int? StopOrder,
    string? SubgroupLabel,
    DateOnly VisitDate,
    TimeOnly ArrivalTime,
    int PartySize,
    string? GroupType,
    string? OriginRegion,
    string TouristLanguage,
    string? Note);

public sealed record ConfirmAllRequest(string? Note = null);

public sealed record BatchReservationItemDto(
    Guid ReservationId,
    int? StopOrder,
    Guid PlaceId,
    string? SubgroupLabel,
    int PartySize,
    TimeOnly ArrivalTime,
    TimeOnly DepartureTime,
    string Status,
    bool NotificationSent,
    DateTimeOffset? ExpiresAt = null);

public sealed record BatchReservationsResponse(
    Guid ItineraryId,
    int CreatedCount,
    int SkippedNonReservableCount,
    IReadOnlyList<BatchReservationItemDto> Reservations,
    IReadOnlyList<string> Warnings);

public sealed record ConfirmAllOutcome(
    bool CreatedAny,
    BatchReservationsResponse Response);

public sealed record BatchReservationCandidate(
    int StopOrder,
    Guid PlaceId,
    string PlaceNameEs,
    long? ProducerTelegramChatId,
    string? SubgroupLabel,
    DateOnly VisitDate,
    TimeOnly ArrivalTime,
    TimeOnly DepartureTime,
    int PartySize,
    int EffectiveMaxCapacity,
    string GroupType,
    string OriginRegion,
    string TouristLanguage,
    string? Note);

public sealed record BatchInsertResult(
    IReadOnlyList<Reservation> CreatedReservations,
    IReadOnlyList<Reservation> AllActiveReservations);

public sealed record ProducerDecisionOutcome(
    bool AlreadyProcessed,
    string UpdatedMessageText,
    string CallbackToast);

public sealed record RateReservationRequest(
    int Stars,
    string? Comment = null);

public sealed record RateReservationResponse(
    Guid ReservationId,
    Guid PlaceId,
    int Stars,
    double NewRatingAvg,
    int NewRatingCount);
