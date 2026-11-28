using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TerraVia.Application.Catalog;
using TerraVia.Application.Common;
using TerraVia.Application.ProducerAssistant;
using TerraVia.Application.Routes;
using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;
using TerraVia.Domain.Reservations;

namespace TerraVia.Application.Reservations;

public sealed class GetReservationStatusUseCase
{
    private readonly IReservationRepository _reservationRepository;
    private readonly int _timeoutMinutes;

    public GetReservationStatusUseCase(
        IReservationRepository reservationRepository,
        IOptions<TelegramOptions>? telegramOptions = null)
    {
        _reservationRepository = reservationRepository;
        _timeoutMinutes = Math.Max(1, telegramOptions?.Value.PendingReservationTimeoutMinutes ?? 15);
    }

    public async Task<ReservationDto> ExecuteAsync(Guid reservationId, Guid clientSessionId, CancellationToken ct = default)
    {
        var r = await _reservationRepository.GetByIdAsync(reservationId, ct);
        if (r is null || r.ClientSessionId != clientSessionId)
            throw new DomainException(404, ErrorCodes.ReservationNotFound, "Reservation not found", $"Reservation '{reservationId}' was not found.");

        return new ReservationDto(
            r.Id,
            r.ItineraryId,
            r.StopOrder,
            r.PlaceId,
            r.SubgroupLabel,
            r.VisitDate,
            r.ArrivalTime,
            r.DepartureTime,
            r.PartySize,
            r.GroupType,
            r.OriginRegion,
            r.TouristLanguage,
            r.Status,
            r.ReplacedByPlaceId,
            null,
            r.ProducerRespondedAt,
            r.UpdatedAt,
            r.Status == "pending" ? r.CreatedAt.AddMinutes(_timeoutMinutes) : null);
    }
}

public sealed class GetItineraryReservationsUseCase
{
    private readonly IItineraryRepository _itineraryRepository;
    private readonly IReservationRepository _reservationRepository;
    private readonly int _timeoutMinutes;

    public GetItineraryReservationsUseCase(
        IItineraryRepository itineraryRepository,
        IReservationRepository reservationRepository,
        IOptions<TelegramOptions>? telegramOptions = null)
    {
        _itineraryRepository = itineraryRepository;
        _reservationRepository = reservationRepository;
        _timeoutMinutes = Math.Max(1, telegramOptions?.Value.PendingReservationTimeoutMinutes ?? 15);
    }

    public async Task<ItineraryReservationsResponse> ExecuteAsync(
        Guid itineraryId,
        Guid clientSessionId,
        CancellationToken ct = default)
    {
        var itinerary = await _itineraryRepository.GetItineraryAsync(itineraryId, ct);
        if (itinerary is null)
            throw new DomainException(404, ErrorCodes.ItineraryNotFound, "Itinerary not found", $"Itinerary '{itineraryId}' was not found.");

        var all = await _reservationRepository.GetByItineraryAsync(itineraryId, ct);
        var mine = all
            .Where(r => r.ClientSessionId == clientSessionId)
            .OrderBy(r => r.StopOrder ?? int.MaxValue)
            .ThenBy(r => r.SubgroupLabel ?? string.Empty, StringComparer.Ordinal)
            .Select(r => new ItineraryReservationSummaryDto(
                r.Id,
                r.StopOrder,
                r.PlaceId,
                r.SubgroupLabel,
                r.PartySize,
                r.ArrivalTime,
                r.DepartureTime,
                r.Status,
                r.ReplacedByPlaceId,
                r.UpdatedAt,
                r.Status == "pending" ? r.CreatedAt.AddMinutes(_timeoutMinutes) : null))
            .ToList();

        return new ItineraryReservationsResponse(itineraryId, itinerary.ReplanCount, mine);
    }
}

public sealed class CreateReservationUseCase : IReservationService
{
    private readonly ICatalogRepository _catalogRepository;
    private readonly IReservationRepository _reservationRepository;
    private readonly INotificationProvider _notificationProvider;
    private readonly IClock _clock;
    private readonly ILogger<CreateReservationUseCase>? _logger;
    private readonly int _timeoutMinutes;

    public CreateReservationUseCase(
        ICatalogRepository catalogRepository,
        IReservationRepository reservationRepository,
        INotificationProvider notificationProvider,
        IClock clock,
        IOptions<TelegramOptions>? telegramOptions = null,
        ILogger<CreateReservationUseCase>? logger = null)
    {
        _catalogRepository = catalogRepository;
        _reservationRepository = reservationRepository;
        _notificationProvider = notificationProvider;
        _clock = clock;
        _logger = logger;
        _timeoutMinutes = Math.Max(1, telegramOptions?.Value.PendingReservationTimeoutMinutes ?? 15);
    }

    public async Task<ReservationDto> CreateSingleReservationAsync(
        CreateReservationRequest request,
        Guid clientSessionId,
        Guid? authUserId,
        CancellationToken ct = default)
    {
        if (request.PartySize < 1 || request.PartySize > 60)
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid partySize", "partySize must be between 1 and 60.");

        if (string.IsNullOrWhiteSpace(request.TouristLanguage) || !DomainConstants.Languages.Contains(request.TouristLanguage))
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid touristLanguage", "touristLanguage must be 'es' or 'en'.");

        if (request.SubgroupLabel is not null && request.SubgroupLabel is not ("A" or "B"))
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid subgroupLabel", "subgroupLabel must be 'A', 'B', or null.");

        if (request.Note is { Length: > 140 })
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Note too long", "note must be <= 140 characters.");

        var place = await _catalogRepository.GetPlaceByIdAsync(request.PlaceId, ct);
        if (place is null)
            throw new DomainException(404, ErrorCodes.PlaceNotFound, "Place not found", $"Place '{request.PlaceId}' was not found.");

        if (!place.AcceptsReservations)
            throw new DomainException(422, ErrorCodes.ReservationsNotAccepted, "Reservations not accepted", $"'{place.NameEs}' is a free-access place and does not accept reservations.");

        if (!place.ProducerTelegramChatId.HasValue)
            throw new DomainException(409, ErrorCodes.ProducerNotLinked, "Producer not linked", $"'{place.NameEs}' has not linked a Telegram chat yet.");

        var city = await _catalogRepository.GetCityByIdAsync(place.CityId, ct);
        var today = _clock.TodayInTimezone(city?.Timezone ?? "America/La_Paz");
        if (request.VisitDate < today)
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Past visitDate", "visitDate cannot be in the past.");

        if (!Domain.Routes.ItineraryScheduler.TryAddMinutesSafe(request.ArrivalTime, place.AvgVisitMin, out var departureTime))
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Midnight overflow", "arrivalTime + avgVisitMin must not cross 23:59.");

        var groupType = string.IsNullOrWhiteSpace(request.GroupType)
            ? (request.PartySize <= 6 ? "independent" : "delegation")
            : request.GroupType;
        var originRegion = string.IsNullOrWhiteSpace(request.OriginRegion) ? "tarija" : request.OriginRegion;

        if (!DomainConstants.GroupTypes.Contains(groupType) || !DomainConstants.OriginRegions.Contains(originRegion))
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Invalid group metadata", "Invalid groupType or originRegion.");

        var dailyUpdates = await _catalogRepository.GetDailyUpdatesByCityAndDateAsync(place.CityId, request.VisitDate, ct);
        var daily = dailyUpdates.FirstOrDefault(d => d.PlaceId == place.Id);
        var effectiveCap = place.EffectiveMaxCapacity(daily);

        var (created, occupiedAfter) = await _reservationRepository.CreateSingleTransactionalAsync(
            place,
            request.ItineraryId,
            request.StopOrder,
            request.SubgroupLabel,
            clientSessionId,
            authUserId,
            request.VisitDate,
            request.ArrivalTime,
            departureTime,
            request.PartySize,
            groupType,
            originRegion,
            request.TouristLanguage,
            request.Note,
            ct);

        long? msgId = null;
        try
        {
            msgId = await _notificationProvider.SendReservationRequestAsync(
                place.ProducerTelegramChatId.Value,
                created,
                place,
                effectiveCap,
                occupiedAfter,
                ct);
            if (msgId.HasValue)
                await _reservationRepository.UpdateTelegramMessageIdAsync(created.Id, msgId.Value, ct);
        }
        catch (Exception ex)
        {
            _logger?.LogWarning(ex, "Telegram dispatch failed for single reservation {ReservationId} at place {PlaceId}.", created.Id, place.Id);
            // Keep pending reservation even if Telegram send fails transiently
        }

        return new ReservationDto(
            created.Id,
            created.ItineraryId,
            created.StopOrder,
            created.PlaceId,
            created.SubgroupLabel,
            created.VisitDate,
            created.ArrivalTime,
            created.DepartureTime,
            created.PartySize,
            created.GroupType,
            created.OriginRegion,
            created.TouristLanguage,
            created.Status,
            created.ReplacedByPlaceId,
            msgId.HasValue,
            created.ProducerRespondedAt,
            created.UpdatedAt,
            created.Status == "pending" ? created.CreatedAt.AddMinutes(_timeoutMinutes) : null);
    }
}

public sealed class ConfirmItineraryReservationsUseCase
{
    private readonly IItineraryRepository _itineraryRepository;
    private readonly ICatalogRepository _catalogRepository;
    private readonly IReservationRepository _reservationRepository;
    private readonly INotificationProvider _notificationProvider;
    private readonly IClock _clock;
    private readonly ILogger<ConfirmItineraryReservationsUseCase> _logger;

    public ConfirmItineraryReservationsUseCase(
        IItineraryRepository itineraryRepository,
        ICatalogRepository catalogRepository,
        IReservationRepository reservationRepository,
        INotificationProvider notificationProvider,
        IClock clock,
        ILogger<ConfirmItineraryReservationsUseCase> logger)
    {
        _itineraryRepository = itineraryRepository;
        _catalogRepository = catalogRepository;
        _reservationRepository = reservationRepository;
        _notificationProvider = notificationProvider;
        _clock = clock;
        _logger = logger;
    }

    public async Task<ConfirmAllOutcome> ExecuteAsync(
        Guid itineraryId,
        ConfirmAllRequest? request,
        Guid clientSessionId,
        Guid? authUserId,
        CancellationToken ct = default)
    {
        if (request?.Note is { Length: > 140 })
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Note too long", "note must be <= 140 characters.");

        var persisted = await _itineraryRepository.GetItineraryAsync(itineraryId, ct);
        if (persisted is null)
            throw new DomainException(404, ErrorCodes.ItineraryNotFound, "Itinerary not found", $"Itinerary '{itineraryId}' was not found.");

        var city = await _catalogRepository.GetCityByIdAsync(persisted.CityId, ct);
        var today = _clock.TodayInTimezone(city?.Timezone ?? "America/La_Paz");
        if (persisted.Response.Date < today)
            throw new DomainException(400, ErrorCodes.ValidationFailed, "Past itinerary date", "Cannot confirm reservations for a past date.");

        var places = await _catalogRepository.GetActivePlacesAsync(persisted.CityId, ct);
        var placeMap = places.ToDictionary(p => p.Id);
        var dailyUpdates = await _catalogRepository.GetDailyUpdatesByCityAndDateAsync(persisted.CityId, persisted.Response.Date, ct);
        var dailyMap = dailyUpdates.ToDictionary(d => d.PlaceId);

        var candidates = new List<BatchReservationCandidate>();
        var skippedNonReservable = 0;

        foreach (var stop in persisted.Response.Stops)
        {
            if (!placeMap.TryGetValue(stop.PlaceId, out var place))
            {
                skippedNonReservable++;
                continue;
            }

            if (!place.AcceptsReservations)
            {
                skippedNonReservable++;
                continue;
            }

            dailyMap.TryGetValue(place.Id, out var du);
            var effectiveCap = place.EffectiveMaxCapacity(du);

            candidates.Add(new BatchReservationCandidate(
                stop.Order,
                place.Id,
                place.NameEs,
                place.ProducerTelegramChatId,
                stop.SubgroupLabel,
                persisted.Response.Date,
                stop.ArrivalTime,
                stop.DepartureTime,
                stop.AssignedPartySize,
                effectiveCap,
                persisted.Response.GroupType,
                persisted.Response.OriginRegion,
                persisted.Request.Language,
                request?.Note));
        }

        var insertResult = await _reservationRepository.CreateBatchTransactionalAsync(
            itineraryId,
            clientSessionId,
            authUserId,
            candidates,
            ct);

        var warnings = new List<string>();
        var notificationStatusByReservationId = new Dictionary<Guid, bool>();

        if (insertResult.CreatedReservations.Count > 0)
        {
            var candidateMap = candidates.ToDictionary(c => (c.PlaceId, c.StopOrder));
            var notifyTasks = insertResult.CreatedReservations.Select(async res =>
            {
                candidateMap.TryGetValue((res.PlaceId, res.StopOrder ?? 0), out var cand);
                if (!placeMap.TryGetValue(res.PlaceId, out var place) || !place.ProducerTelegramChatId.HasValue)
                {
                    return (res.Id, Sent: false, Warning: $"'{placeMap.GetValueOrDefault(res.PlaceId)?.NameEs ?? res.PlaceId.ToString()}' has no linked Telegram chat; reservation kept pending.");
                }

                try
                {
                    var effCap = cand?.EffectiveMaxCapacity ?? place.MaxCapacity;
                    var msgId = await _notificationProvider.SendReservationRequestAsync(
                        place.ProducerTelegramChatId.Value,
                        res,
                        place,
                        effCap,
                        res.PartySize,
                        ct);

                    if (msgId.HasValue)
                        await _reservationRepository.UpdateTelegramMessageIdAsync(res.Id, msgId.Value, ct);

                    return (res.Id, Sent: msgId.HasValue, Warning: msgId.HasValue ? null : $"Telegram dispatch failed for '{place.NameEs}'.");
                }
                catch (Exception ex)
                {
                    _logger.LogWarning(ex, "Parallel Telegram notification failed for place {PlaceId}", res.PlaceId);
                    return (res.Id, Sent: false, Warning: $"Telegram dispatch failed for '{place.NameEs}'.");
                }
            });

            var results = await Task.WhenAll(notifyTasks);
            foreach (var r in results)
            {
                notificationStatusByReservationId[r.Id] = r.Sent;
                if (!string.IsNullOrWhiteSpace(r.Warning))
                    warnings.Add(r.Warning);
            }
        }

        var items = insertResult.AllActiveReservations
            .OrderBy(r => r.StopOrder ?? int.MaxValue)
            .ThenBy(r => r.SubgroupLabel ?? string.Empty, StringComparer.Ordinal)
            .Select(r => new BatchReservationItemDto(
                r.Id,
                r.StopOrder,
                r.PlaceId,
                r.SubgroupLabel,
                r.PartySize,
                r.ArrivalTime,
                r.DepartureTime,
                r.Status,
                notificationStatusByReservationId.TryGetValue(r.Id, out var sent)
                    ? sent
                    : r.TelegramMessageId.HasValue))
            .ToList();

        var response = new BatchReservationsResponse(
            itineraryId,
            insertResult.CreatedReservations.Count,
            skippedNonReservable,
            items,
            warnings);

        return new ConfirmAllOutcome(insertResult.CreatedReservations.Count > 0, response);
    }
}

public sealed class HandleProducerDecisionUseCase
{
    private readonly IReservationRepository _reservationRepository;
    private readonly ICatalogRepository _catalogRepository;
    private readonly IProducerRepository _producerRepository;
    private readonly IReplanStopUseCase _replanStopUseCase;
    private readonly ILogger<HandleProducerDecisionUseCase> _logger;

    public HandleProducerDecisionUseCase(
        IReservationRepository reservationRepository,
        ICatalogRepository catalogRepository,
        IProducerRepository producerRepository,
        IReplanStopUseCase replanStopUseCase,
        ILogger<HandleProducerDecisionUseCase> logger)
    {
        _reservationRepository = reservationRepository;
        _catalogRepository = catalogRepository;
        _producerRepository = producerRepository;
        _replanStopUseCase = replanStopUseCase;
        _logger = logger;
    }

    public async Task<ProducerDecisionOutcome> ExecuteAsync(
        Guid reservationId,
        bool accept,
        long chatId,
        CancellationToken ct = default)
    {
        var reservation = await _reservationRepository.GetByIdAsync(reservationId, ct);
        if (reservation is null)
            return new ProducerDecisionOutcome(true, "⚠️ Solicitud no encontrada.", "Solicitud no encontrada");

        var place = await _catalogRepository.GetPlaceByIdAsync(reservation.PlaceId, ct);
        if (place is null || place.ProducerTelegramChatId != chatId)
            return new ProducerDecisionOutcome(true, "⛔ No tienes permiso para responder esta solicitud.", "No autorizado");

        if (reservation.Status != "pending")
        {
            var statusLabel = reservation.Status switch
            {
                "confirmed" => "✅ YA CONFIRMADA",
                "expired" => "⌛ EXPIRADA (pasaron 15 min sin respuesta — ya fue cancelada)",
                "cancelled" => "🚫 CANCELADA (el visitante cambió esta parada)",
                "rejected" => "❌ YA RECHAZADA",
                _ => $"ℹ️ YA PROCESADA ({reservation.Status})"
            };
            return new ProducerDecisionOutcome(true, $"{statusLabel} — {place.NameEs} ({reservation.VisitDate:dd/MM} {reservation.ArrivalTime:HH\\:mm})", "Ya procesada");
        }

        if (accept)
        {
            var updated = await _reservationRepository.ConfirmReservationIdempotentAsync(reservationId, ct);
            if (!updated)
                return new ProducerDecisionOutcome(true, $"ℹ️ Esta solicitud ya había sido procesada ({place.NameEs}).", "Ya procesada");

            var daySlots = await _producerRepository.GetProducerAgendaAsync(place.Id, reservation.VisitDate, 1, ct);
            var summary = ProducerAgendaFormatter.FormatConfirmedDaySummary(reservation.VisitDate, daySlots);
            var text = $"✅ CONFIRMADA — {place.NameEs}\n📅 {reservation.VisitDate:dd/MM/yyyy} | 🕙 {reservation.ArrivalTime:HH\\:mm} – {reservation.DepartureTime:HH\\:mm}\n👥 {reservation.PartySize} personas\n\n{summary}";
            return new ProducerDecisionOutcome(false, text, "✅ Reserva confirmada");
        }

        // Reject flow: 1) Execute ReplanStopUseCase FIRST (autoDispatchNotification = false) if part of an itinerary
        Guid? replacementPlaceId = null;
        if (reservation.ItineraryId.HasValue)
        {
            try
            {
                var replan = await _replanStopUseCase.ExecuteAsync(
                    reservation.ItineraryId.Value,
                    new ReplanStopRequest(
                        reservation.PlaceId,
                        reservation.SubgroupLabel,
                        "producer_rejected",
                        AutoDispatchNotification: false),
                    null,
                    ct);
                replacementPlaceId = replan.ReplacementPlaceId;
            }
            catch (DomainException ex) when (ex.Code == ErrorCodes.NoReplacementAvailable)
            {
                _logger.LogInformation("No replacement available for itinerary {ItineraryId} after rejection at {PlaceId}", reservation.ItineraryId, reservation.PlaceId);
                replacementPlaceId = null;
            }
            catch (Exception ex)
            {
                _logger.LogWarning(ex, "Unexpected error during auto-replan for itinerary {ItineraryId}", reservation.ItineraryId);
                replacementPlaceId = null;
            }
        }

        // 2) Single atomic UPDATE at the end so Supabase Realtime emits 1 clean event AFTER itinerary is committed
        var rejected = await _reservationRepository.RejectReservationAtomicAsync(reservationId, replacementPlaceId, ct);
        if (!rejected)
            return new ProducerDecisionOutcome(true, $"ℹ️ Esta solicitud ya había sido procesada ({place.NameEs}).", "Ya procesada");

        var msg = replacementPlaceId.HasValue
            ? $"❌ RECHAZADA (Sin cupo — el grupo fue reasignado a otro establecimiento)\n🏠 {place.NameEs} | 📅 {reservation.VisitDate:dd/MM/yyyy} {reservation.ArrivalTime:HH\\:mm}"
            : $"❌ RECHAZADA — avisamos al organizador\n🏠 {place.NameEs} | 📅 {reservation.VisitDate:dd/MM/yyyy} {reservation.ArrivalTime:HH\\:mm}";

        return new ProducerDecisionOutcome(false, msg, "❌ Rechazada y notificada");
    }
}

public sealed class RateReservationUseCase
{
    private readonly IReservationRepository _reservationRepository;

    public RateReservationUseCase(IReservationRepository reservationRepository)
    {
        _reservationRepository = reservationRepository;
    }

    public async Task<RateReservationResponse> ExecuteAsync(
        Guid reservationId,
        RateReservationRequest request,
        Guid clientSessionId,
        CancellationToken ct = default)
    {
        if (request.Stars < 1 || request.Stars > 5)
        {
            throw new DomainException(
                400,
                ErrorCodes.ValidationFailed,
                "Invalid stars rating",
                "stars must be an integer between 1 and 5.");
        }

        if (request.Comment is { Length: > 160 })
        {
            throw new DomainException(
                400,
                ErrorCodes.ValidationFailed,
                "Comment too long",
                "comment must be at most 160 characters.");
        }

        var reservation = await _reservationRepository.GetByIdAsync(reservationId, ct);
        if (reservation is null || reservation.ClientSessionId != clientSessionId)
        {
            throw new DomainException(
                404,
                ErrorCodes.ReservationNotFound,
                "Reservation not found",
                $"Reservation '{reservationId}' was not found.");
        }

        if (!string.Equals(reservation.Status, "confirmed", StringComparison.Ordinal))
        {
            throw new DomainException(
                422,
                ErrorCodes.ReservationNotConfirmed,
                "Reservation not confirmed",
                "Only confirmed reservations can be rated.");
        }

        var (newAvg, newCount) = await _reservationRepository.InsertPlaceRatingAsync(
            reservation.PlaceId,
            reservation.Id,
            clientSessionId,
            request.Stars,
            request.Comment?.Trim(),
            ct);

        return new RateReservationResponse(
            reservation.Id,
            reservation.PlaceId,
            request.Stars,
            newAvg,
            newCount);
    }
}
