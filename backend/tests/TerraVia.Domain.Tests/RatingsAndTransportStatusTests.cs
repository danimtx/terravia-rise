using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using TerraVia.Application.Catalog;
using TerraVia.Application.Common;
using TerraVia.Application.ProducerAssistant;
using TerraVia.Application.Reservations;
using TerraVia.Application.Routes;
using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;
using TerraVia.Domain.Reservations;
using TerraVia.Domain.Routes;
using TerraVia.Infrastructure.Ai;

namespace TerraVia.Domain.Tests;

public class RatingsAndTransportStatusTests
{
    private static readonly City Tarija = new(
        "tarija", "Tarija", "Tarija", new LatLng(-21.5355, -64.7296), 11, "America/La_Paz", true);

    private static readonly OpeningHours AlwaysOpen = OpeningHours.FromJson("""
        {
          "mon": [["09:00", "18:00"]],
          "tue": [["09:00", "18:00"]],
          "wed": [["09:00", "18:00"]],
          "thu": [["09:00", "18:00"]],
          "fri": [["09:00", "18:00"]],
          "sat": [["09:00", "18:00"]],
          "sun": [["09:00", "18:00"]]
        }
        """);

    [Fact]
    public void BuildBaselineItinerary_PartialStrike_AvoidsSuspendedLineAndAddsWarning()
    {
        var lineConcepcion = new TransportLine(
            "tja-concepcion", "tarija", "Trufi Valle de la Concepción", "Concepcion Van", "Campesino",
            new LatLng(-21.5342, -64.7251), 700, 20,
            new TimeOnly(6, 30), new TimeOnly(18, 0), new TimeOnly(18, 30), 35,
            Array.Empty<LatLng>(), Array.Empty<TransportStop>(),
            "suspended", "Bloqueo en cruce El Portillo", "Roadblock at El Portillo");

        var lineSanLorenzo = new TransportLine(
            "tja-san-lorenzo", "tarija", "Trufi San Lorenzo", "San Lorenzo Van", "Parada Norte",
            new LatLng(-21.5200, -64.7300), 500, 15,
            new TimeOnly(6, 30), new TimeOnly(18, 0), new TimeOnly(19, 30), 25,
            Array.Empty<LatLng>(), Array.Empty<TransportStop>(),
            "normal", null, null);

        var places = new List<Place>
        {
            new(Guid.NewGuid(), "tarija", "don-benigno", "valle_concepcion", "Viñedo Don Benigno", "Don Benigno",
                "winery", "family", 14, "", "", ["vino"], new LatLng(-21.6932, -64.6551),
                3000, 60, AlwaysOpen, true, null, new NearestStopInfo(Guid.NewGuid(), "tja-concepcion", 5), Array.Empty<Guid>()),
            new(Guid.NewGuid(), "tarija", "san-lorenzo-finca", "san_lorenzo", "Finca San Lorenzo", "San Lorenzo Farm",
                "farm", "family", 18, "", "", ["queso"], new LatLng(-21.4180, -64.7490),
                2500, 60, AlwaysOpen, true, null, new NearestStopInfo(Guid.NewGuid(), "tja-san-lorenzo", 6), Array.Empty<Guid>())
        };

        var lines = new Dictionary<string, TransportLine>
        {
            [lineConcepcion.Id] = lineConcepcion,
            [lineSanLorenzo.Id] = lineSanLorenzo
        };

        var itinerary = ItineraryScheduler.BuildBaselineItinerary(
            Tarija, new DateOnly(2026, 11, 28), new TimeOnly(10, 0), new TimeOnly(16, 0),
            30000, 2, "independent", "tarija", "transit", null,
            places, lines, new Dictionary<Guid, DailySpecial>(),
            Array.Empty<ExistingSlotReservation>(), new HashSet<Guid>(), new RoutingConfig());

        Assert.Single(itinerary.Stops);
        Assert.Equal("Finca San Lorenzo", itinerary.Stops[0].NameEs);
        Assert.Contains(itinerary.Warnings, w => w.StartsWith("TRANSPORT_DISRUPTION: Línea Trufi Valle de la Concepción", StringComparison.Ordinal));
    }

    [Fact]
    public void BuildBaselineItinerary_AllLinesSuspended_ThrowsTransitSuspended_WhileCarWorks()
    {
        var lineSuspended = new TransportLine(
            "tja-concepcion", "tarija", "Trufi Valle de la Concepción", "Concepcion Van", "Campesino",
            new LatLng(-21.5342, -64.7251), 700, 20,
            new TimeOnly(6, 30), new TimeOnly(18, 0), new TimeOnly(18, 30), 35,
            Array.Empty<LatLng>(), Array.Empty<TransportStop>(),
            "suspended", "Paro general", "General strike");

        var places = new List<Place>
        {
            new(Guid.NewGuid(), "tarija", "don-benigno", "valle_concepcion", "Viñedo Don Benigno", "Don Benigno",
                "winery", "family", 14, "", "", ["vino"], new LatLng(-21.6932, -64.6551),
                3000, 60, AlwaysOpen, true, null, new NearestStopInfo(Guid.NewGuid(), "tja-concepcion", 5), Array.Empty<Guid>())
        };

        var lines = new Dictionary<string, TransportLine> { [lineSuspended.Id] = lineSuspended };

        var ex = Assert.Throws<DomainException>(() => ItineraryScheduler.BuildBaselineItinerary(
            Tarija, new DateOnly(2026, 11, 28), new TimeOnly(10, 0), new TimeOnly(16, 0),
            30000, 2, "independent", "tarija", "transit", null,
            places, lines, new Dictionary<Guid, DailySpecial>(),
            Array.Empty<ExistingSlotReservation>(), new HashSet<Guid>(), new RoutingConfig()));

        Assert.Equal(422, ex.StatusCode);
        Assert.Equal(ErrorCodes.TransitSuspended, ex.Code);

        var carItinerary = ItineraryScheduler.BuildBaselineItinerary(
            Tarija, new DateOnly(2026, 11, 28), new TimeOnly(10, 0), new TimeOnly(16, 0),
            30000, 2, "independent", "tarija", "car", null,
            places, lines, new Dictionary<Guid, DailySpecial>(),
            Array.Empty<ExistingSlotReservation>(), new HashSet<Guid>(), new RoutingConfig());

        Assert.Single(carItinerary.Stops);
    }

    [Fact]
    public void DailyUpdateDto_ComputesIsFlashOfferCorrectly()
    {
        var regular = new DailyUpdateDto(Guid.NewGuid(), Guid.NewGuid(), new DateOnly(2026, 11, 28), true, null, "Especial", "Special", null, null);
        var withPrice = regular with { PriceCentavos = 2000 };
        var withUntil = regular with { AvailableUntil = new TimeOnly(15, 0) };

        Assert.False(regular.IsFlashOffer);
        Assert.True(withPrice.IsFlashOffer);
        Assert.True(withUntil.IsFlashOffer);
    }

    [Fact]
    public async Task RateReservationUseCase_ValidatesConfirmedAndPreventsDuplicates()
    {
        var sessionA = Guid.NewGuid();
        var placeId = Guid.NewGuid();
        var confirmedId = Guid.NewGuid();
        var pendingId = Guid.NewGuid();

        var repo = new FakeReservationRepository(
        [
            MakeReservation(confirmedId, placeId, sessionA, "confirmed"),
            MakeReservation(pendingId, placeId, sessionA, "pending")
        ]);

        var useCase = new RateReservationUseCase(repo);

        // Invalid stars
        var badStars = await Assert.ThrowsAsync<DomainException>(() =>
            useCase.ExecuteAsync(confirmedId, new RateReservationRequest(6), sessionA));
        Assert.Equal(400, badStars.StatusCode);

        // Wrong session -> 404
        var wrongSession = await Assert.ThrowsAsync<DomainException>(() =>
            useCase.ExecuteAsync(confirmedId, new RateReservationRequest(5), Guid.NewGuid()));
        Assert.Equal(404, wrongSession.StatusCode);

        // Pending -> 422 RESERVATION_NOT_CONFIRMED
        var pendingEx = await Assert.ThrowsAsync<DomainException>(() =>
            useCase.ExecuteAsync(pendingId, new RateReservationRequest(5), sessionA));
        Assert.Equal(422, pendingEx.StatusCode);
        Assert.Equal(ErrorCodes.ReservationNotConfirmed, pendingEx.Code);

        // Confirmed -> 201 result
        var rated = await useCase.ExecuteAsync(confirmedId, new RateReservationRequest(5, "Excelente"), sessionA);
        Assert.Equal(5, rated.Stars);
        Assert.Equal(1, rated.NewRatingCount);
        Assert.Equal(5.0, rated.NewRatingAvg);

        // Duplicate -> 409 RESERVATION_ALREADY_RATED
        var dupEx = await Assert.ThrowsAsync<DomainException>(() =>
            useCase.ExecuteAsync(confirmedId, new RateReservationRequest(4), sessionA));
        Assert.Equal(409, dupEx.StatusCode);
        Assert.Equal(ErrorCodes.ReservationAlreadyRated, dupEx.Code);
    }

    [Fact]
    public async Task CreateProducerUpdateDraftUseCase_DoesNotDuplicateIdenticalDailyUpdate()
    {
        var place = new Place(
            Guid.NewGuid(), "tarija", "don-benigno", "valle_concepcion",
            "Viñedo Don Benigno", "Don Benigno", "winery", "family", 14, "", "",
            ["vino"], new LatLng(-21.6932, -64.6551), 3000, 60, AlwaysOpen, true, 123, null, Array.Empty<Guid>());

        var producerRepo = new FakeProducerRepository();
        var catalogRepo = new FakeCityOnlyCatalogRepository(Tarija);
        var clock = new FixedClock(new DateOnly(2026, 11, 28));

        var uc = new CreateProducerUpdateDraftUseCase(producerRepo, catalogRepo, clock);
        var interp = new ProducerAssistantInterpretation(
            "update_daily_status", 1, true, null, "Chancho a la cruz", "Wood-fired pork", 4500, null, "Chancho a la cruz a 45 Bs");

        var first = await uc.ExecuteAsync(place, interp, "telegram_text");
        var second = await uc.ExecuteAsync(place, interp, "telegram_text");

        Assert.False(first.IsDuplicate);
        Assert.True(second.IsDuplicate);
        Assert.False(second.IsAlreadyPublished);
        Assert.Equal(first.DraftId, second.DraftId);
        Assert.Single(producerRepo.Drafts);

        await producerRepo.PublishDailyDraftAsync(first.DraftId);
        var third = await uc.ExecuteAsync(place, interp, "telegram_text");
        Assert.True(third.IsDuplicate);
        Assert.True(third.IsAlreadyPublished);
        Assert.Single(producerRepo.Drafts);
    }

    [Fact]
    public async Task CreateProducerUpdateDraftUseCase_AndAgenda_DistinguishTodayVsFutureDate()
    {
        var place = new Place(
            Guid.NewGuid(), "tarija", "don-benigno", "valle_concepcion",
            "Viñedo Don Benigno", "Don Benigno", "winery", "family", 14, "", "",
            ["vino"], new LatLng(-21.6932, -64.6551), 3000, 60, AlwaysOpen, true, 123, null, Array.Empty<Guid>());

        var producerRepo = new FakeProducerRepository();
        var catalogRepo = new FakeCityOnlyCatalogRepository(Tarija);
        var sat = new DateOnly(2026, 11, 28);
        var sun = new DateOnly(2026, 11, 29);

        var uc = new CreateProducerUpdateDraftUseCase(producerRepo, catalogRepo, new FixedClock(sat));
        var tomorrowInterp = new ProducerAssistantInterpretation(
            "update_daily_status", 2, true, null, "Chancho a la cruz", "Wood-fired pork", 4500, null,
            "Mañana domingo haré chancho a la cruz", TargetDateOffsetDays: 1);

        var draftOutcome = await uc.ExecuteAsync(place, tomorrowInterp, "telegram_text");

        Assert.Equal(sun, producerRepo.Drafts[0].ValidDate);
        Assert.Contains("29/11", draftOutcome.PreviewText);
        Assert.DoesNotContain("HOY", draftOutcome.PreviewText);

        var specialSun = new DailySpecial(Guid.NewGuid(), place.Id, sun, true, null, "Chancho a la cruz", "Wood-fired pork", 4500, null);
        var updates = new Dictionary<DateOnly, DailySpecial> { [sun] = specialSun };

        // Viewed on Saturday 28/11 -> shows as "Especial programado (29/11)" under MAÑANA
        var agendaSat = ProducerAgendaFormatter.FormatAgenda(place, sat, 2, Array.Empty<ProducerAgendaSlot>(), updates);
        Assert.Contains("Especial programado (29/11): Chancho a la cruz", agendaSat);
        Assert.DoesNotContain("Especial publicado hoy", agendaSat);

        // Viewed on Sunday 29/11 -> automatically shows as "Especial publicado hoy" under HOY
        var agendaSun = ProducerAgendaFormatter.FormatAgenda(place, sun, 2, Array.Empty<ProducerAgendaSlot>(), updates);
        Assert.Contains("Especial publicado hoy: Chancho a la cruz", agendaSun);
    }

    [Fact]
    public async Task CreateProducerUpdateDraftUseCase_AsksForPriceWhenMissing_AndCompletesOnReply()
    {
        Assert.False(GeminiProducerAssistant.HasExplicitPriceMention("mañana chancho a la cruz en mi bodega"));
        Assert.False(GeminiProducerAssistant.HasExplicitPriceMention("hoy solo recibo 10 personas hasta las 17:00"));
        Assert.True(GeminiProducerAssistant.HasExplicitPriceMention("mañana chancho a la cruz a 45 bs"));
        Assert.False(GeminiProducerAssistant.HasExplicitTimeMention("mañana chancho a la cruz en mi bodega"));
        Assert.True(GeminiProducerAssistant.HasExplicitTimeMention("hoy abrimos hasta las 17:00"));

        var place = new Place(
            Guid.NewGuid(), "tarija", "don-benigno", "valle_concepcion",
            "Viñedo Don Benigno", "Don Benigno", "winery", "family", 14, "", "",
            ["vino"], new LatLng(-21.6932, -64.6551), 3000, 60, AlwaysOpen, true, 123, null, Array.Empty<Guid>());

        var producerRepo = new FakeProducerRepository();
        var catalogRepo = new FakeCityOnlyCatalogRepository(Tarija);
        var uc = new CreateProducerUpdateDraftUseCase(producerRepo, catalogRepo, new FixedClock(new DateOnly(2026, 11, 28)));

        var noPriceInterp = new ProducerAssistantInterpretation(
            "update_daily_status", 2, true, null, "Chancho a la cruz", "Wood-fired pork", null, null,
            "mañana chancho a la cruz en mi bodega", TargetDateOffsetDays: 1);

        var first = await uc.ExecuteAsync(place, noPriceInterp, "telegram_text");
        Assert.True(first.NeedsPriceClarification);
        Assert.Contains("Falta el precio", first.PreviewText);
        Assert.Single(producerRepo.Drafts);

        // User replies with price "45 bs"
        var completed = await uc.TryCompletePendingPriceAsync(place, "45 bs");
        Assert.NotNull(completed);
        Assert.False(completed!.NeedsPriceClarification);
        Assert.Equal(first.DraftId, completed.DraftId);
        Assert.Equal(4500, producerRepo.Drafts[0].PriceCentavos);
        Assert.Contains("Bs 45", completed.PreviewText);
        Assert.Single(producerRepo.Drafts);

        // Greeting / empty update does not create a junk draft
        var greeting = new ProducerAssistantInterpretation(
            "update_daily_status", 2, true, null, null, null, null, null, "Hola buenos días");
        var noop = await uc.ExecuteAsync(place, greeting, "telegram_text");
        Assert.True(noop.IsNoOp);
        Assert.Single(producerRepo.Drafts);
    }

    private sealed class FixedClock(DateOnly today) : IClock
    {
        public DateTimeOffset UtcNow => new(today.ToDateTime(new TimeOnly(12, 0)), TimeSpan.FromHours(-4));
        public DateOnly TodayInTimezone(string timezone) => today;
        public TimeOnly NowInTimezone(string timezone) => new(12, 0);
    }

    private sealed class FakeProducerRepository : IProducerRepository
    {
        public List<ProducerDraftRecord> Drafts { get; } = new();

        public Task<ProducerDraftRecord?> FindDuplicateDailyDraftAsync(
            Guid placeId, DateOnly validDate, string transcript, bool checkStructuredFields = false,
            bool isOpenToday = true, int? capacityOverride = null, string? specialEs = null,
            int? priceCentavos = null, TimeOnly? availableUntil = null, CancellationToken ct = default)
        {
            var match = Drafts.LastOrDefault(d =>
                d.PlaceId == placeId &&
                (checkStructuredFields ? d.ValidDate == validDate : d.ValidDate >= validDate) &&
                d.Status is "draft" or "published" &&
                (string.Equals(d.RawTranscript.Trim(), transcript.Trim(), StringComparison.OrdinalIgnoreCase) ||
                 (checkStructuredFields && d.IsOpenToday == isOpenToday && d.CapacityOverride == capacityOverride &&
                  string.Equals((d.SpecialEs ?? "").Trim(), (specialEs ?? "").Trim(), StringComparison.OrdinalIgnoreCase) &&
                  d.PriceCentavos == priceCentavos && d.AvailableUntil == availableUntil)));
            return Task.FromResult(match);
        }

        public Task<IReadOnlyDictionary<DateOnly, DailySpecial>> GetDailyUpdatesInRangeAsync(Guid placeId, DateOnly fromDate, DateOnly toDate, CancellationToken ct = default)
            => Task.FromResult<IReadOnlyDictionary<DateOnly, DailySpecial>>(new Dictionary<DateOnly, DailySpecial>());

        public Task<ProducerDraftRecord?> GetLatestDraftAwaitingPriceAsync(Guid placeId, TimeSpan maxAge, CancellationToken ct = default)
        {
            var match = Drafts.LastOrDefault(d => d.PlaceId == placeId && d.Status == "draft" && !string.IsNullOrWhiteSpace(d.SpecialEs) && !d.PriceCentavos.HasValue);
            return Task.FromResult(match);
        }

        public Task<ProducerDraftRecord?> UpdateDraftPriceAsync(Guid draftId, int? priceCentavos, string updatedTranscript, CancellationToken ct = default)
        {
            var idx = Drafts.FindIndex(d => d.Id == draftId && d.Status == "draft");
            if (idx < 0) return Task.FromResult<ProducerDraftRecord?>(null);
            Drafts[idx] = Drafts[idx] with { PriceCentavos = priceCentavos, RawTranscript = updatedTranscript };
            return Task.FromResult<ProducerDraftRecord?>(Drafts[idx]);
        }

        public Task<Guid> CreateDailyDraftAsync(ProducerDraftRecord draft, CancellationToken ct = default)
        {
            Drafts.Add(draft);
            return Task.FromResult(draft.Id);
        }

        public Task<bool> PublishDailyDraftAsync(Guid draftId, CancellationToken ct = default)
        {
            var idx = Drafts.FindIndex(d => d.Id == draftId && d.Status == "draft");
            if (idx < 0) return Task.FromResult(false);
            Drafts[idx] = Drafts[idx] with { Status = "published" };
            return Task.FromResult(true);
        }

        public Task<Place?> LinkProducerByCodeAsync(string linkCode, long chatId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<Place?> GetPlaceByTelegramChatIdAsync(long chatId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<ProducerAgendaSlot>> GetProducerAgendaAsync(Guid placeId, DateOnly fromDate, int days, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<DailySpecial?> GetTodayDailyUpdateAsync(Guid placeId, DateOnly validDate, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<ProducerDraftRecord?> GetDailyDraftAsync(Guid draftId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<bool> DiscardDailyDraftAsync(Guid draftId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task ClosePlaceTodayAsync(Guid placeId, string cityId, DateOnly validDate, CancellationToken ct = default) => throw new NotImplementedException();
    }

    private sealed class FakeCityOnlyCatalogRepository(City city) : ICatalogRepository
    {
        public bool IsConfigured => true;
        public Task<City?> GetCityByIdAsync(string cityId, CancellationToken ct = default) => Task.FromResult<City?>(city);
        public Task<bool> PingDatabaseAsync(CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<City>> GetActiveCitiesAsync(CancellationToken ct = default) => throw new NotImplementedException();
        public Task<CatalogLoadResult?> LoadCityCatalogAsync(string cityId, DateOnly date, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<Place>> GetActivePlacesAsync(string? cityId = null, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<Place?> GetPlaceByIdAsync(Guid placeId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<TransportLine>> GetTransportLinesByCityAsync(string cityId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<DailySpecial>> GetDailyUpdatesByCityAndDateAsync(string cityId, DateOnly date, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<ExistingSlotReservation>> GetActiveReservationsByCityAndDateAsync(string cityId, DateOnly date, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<HybridMatchCandidate>> MatchPlacesHybridAsync(string cityId, float[]? queryEmbedding, int maxPricePerPersonCentavos, string mobility, int minUnitCapacity, int maxWalkMinutes, int limit, DateOnly visitDate, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<Guid>> GetSimilarPlacesAsync(Guid placeId, int limit = 5, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<int> UpdatePlaceEmbeddingAsync(Guid placeId, float[] embedding, string modelName, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<InstitutionalStatRow>> GetInstitutionalStatsRowsAsync(string cityId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<DemoResetResult> ResetDemoStateAsync(bool clearItineraries, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<bool> UpdateTransportLineStatusAsync(string lineId, string serviceStatus, string? statusMessageEs, string? statusMessageEn, CancellationToken ct = default) => throw new NotImplementedException();
    }

    private static Reservation MakeReservation(Guid id, Guid placeId, Guid sessionId, string status) => new(
        id, null, null, placeId, sessionId, null,
        new DateOnly(2026, 11, 28), new TimeOnly(10, 0), new TimeOnly(11, 0),
        2, null, "independent", "tarija", "es", null, status, null, false, null, null,
        DateTimeOffset.UtcNow, DateTimeOffset.UtcNow);

    private sealed class FakeReservationRepository : IReservationRepository
    {
        private readonly Dictionary<Guid, Reservation> _items;
        private readonly HashSet<Guid> _rated = new();
        private readonly List<int> _stars = new();

        public FakeReservationRepository(IEnumerable<Reservation> items)
        {
            _items = items.ToDictionary(x => x.Id);
        }

        public Task<Reservation?> GetByIdAsync(Guid reservationId, CancellationToken ct = default)
            => Task.FromResult(_items.GetValueOrDefault(reservationId));

        public Task<(double NewRatingAvg, int NewRatingCount)> InsertPlaceRatingAsync(
            Guid placeId, Guid reservationId, Guid clientSessionId, int stars, string? comment, CancellationToken ct = default)
        {
            if (!_rated.Add(reservationId))
                throw new DomainException(409, ErrorCodes.ReservationAlreadyRated, "Already rated");

            _stars.Add(stars);
            return Task.FromResult((Math.Round(_stars.Average(), 1), _stars.Count));
        }

        public Task<IReadOnlyList<Reservation>> GetByItineraryAsync(Guid itineraryId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<(Reservation Created, int OccupiedAfter)> CreateSingleTransactionalAsync(Place place, Guid? itineraryId, int? stopOrder, string? subgroupLabel, Guid clientSessionId, Guid? authUserId, DateOnly visitDate, TimeOnly arrivalTime, TimeOnly departureTime, int partySize, string groupType, string originRegion, string touristLanguage, string? note, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<BatchInsertResult> CreateBatchTransactionalAsync(Guid itineraryId, Guid clientSessionId, Guid? authUserId, IReadOnlyList<BatchReservationCandidate> candidates, CancellationToken ct = default) => throw new NotImplementedException();
        public Task UpdateTelegramMessageIdAsync(Guid reservationId, long messageId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<bool> ConfirmReservationIdempotentAsync(Guid reservationId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<bool> RejectReservationAtomicAsync(Guid reservationId, Guid? replacedByPlaceId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<ExpiredOrCancelledReservationInfo>> ExpirePendingReservationsAsync(TimeSpan maxAge, CancellationToken ct = default)
            => Task.FromResult<IReadOnlyList<ExpiredOrCancelledReservationInfo>>(Array.Empty<ExpiredOrCancelledReservationInfo>());

        public List<ExpiredOrCancelledReservationInfo> Cancelled { get; } = new();

        public Task<IReadOnlyList<ExpiredOrCancelledReservationInfo>> CancelActiveItineraryStopReservationsAsync(
            Guid itineraryId, Guid placeId, string? subgroupLabel, Guid? replacedByPlaceId, CancellationToken ct = default)
        {
            var matched = _items.Values
                .Where(r => r.ItineraryId == itineraryId && r.PlaceId == placeId && (r.Status is "pending" or "confirmed"))
                .Select(r => new ExpiredOrCancelledReservationInfo(
                    r.Id, r.PlaceId, "Viñedo Original", 12345L, 999L,
                    r.VisitDate, r.ArrivalTime, r.DepartureTime, r.PartySize, r.SubgroupLabel))
                .ToList();
            Cancelled.AddRange(matched);
            return Task.FromResult<IReadOnlyList<ExpiredOrCancelledReservationInfo>>(matched);
        }
    }

    [Fact]
    public async Task ExpirationAndManualStopChange_CancelPreviousReservationAndNotifyProducer()
    {
        Assert.Equal(15, new TelegramOptions().PendingReservationTimeoutMinutes);

        var sessionId = Guid.NewGuid();
        var oldPlace = new Place(
            Guid.NewGuid(), "tarija", "don-benigno", "valle_concepcion",
            "Viñedo Don Benigno", "Don Benigno Vineyard", "winery", "family", 14, "", "",
            ["vino"], new LatLng(-21.6932, -64.6551), 3000, 60, AlwaysOpen, true, 12345L, null, Array.Empty<Guid>());

        var newPlace = new Place(
            Guid.NewGuid(), "tarija", "el-molino", "valle_concepcion",
            "Viñedo El Molino", "El Molino Vineyard", "winery", "family", 14, "", "",
            ["vino"], new LatLng(-21.6940, -64.6560), 2500, 60, AlwaysOpen, true, 54321L, null, Array.Empty<Guid>());

        var itineraryId = Guid.NewGuid();
        var stop = new ItineraryStopDto(
            1, oldPlace.Id, oldPlace.Zone, oldPlace.NameEs, oldPlace.NameEn, oldPlace.Category, oldPlace.Scale,
            14, 14, 4, null, new LatLngDto(-21.6932, -64.6551), new TimeOnly(10, 0), new TimeOnly(11, 0),
            12000, new TransportLegDto("car", null, 0, 15, 0), "Original", "Original", ["vino"], null);

        var dto = new ItineraryResponse(
            itineraryId, "baseline", "tarija", new DateOnly(2026, 11, 28), 4, "independent", "tarija",
            false, 0, null, null, [stop],
            new ReturnTripDto("car", null, null, new TimeOnly(11, 0), null, 0),
            new BudgetDto(30000, 0, 12000, 12000, 18000, 10000, 15000, 3000),
            new GuaranteesDto(true, true, true, true),
            [new LatLngDto(-21.5355, -64.7296), new LatLngDto(-21.6932, -64.6551)],
            "Resumen", "Summary", new RouteMetricsDto(10, 0, 0, 0, 0, 0, null, 2, 0), Array.Empty<string>());

        var req = new RouteRequest("tarija", new DateOnly(2026, 11, 28), new TimeOnly(9, 30), new TimeOnly(16, 0),
            30000, 4, "independent", "tarija", "car", null, "es", null);

        var activeRes = new Reservation(
            Guid.NewGuid(), itineraryId, 1, oldPlace.Id, sessionId, null,
            new DateOnly(2026, 11, 28), new TimeOnly(10, 0), new TimeOnly(11, 0),
            4, null, "independent", "tarija", "es", null, "pending", null, false, 999L, null,
            DateTimeOffset.UtcNow, DateTimeOffset.UtcNow);

        var resRepo = new FakeReservationRepository([activeRes]);
        var notifier = new RecordingNotificationProvider();
        var replanUc = new ReplanStopUseCase(
            new FakeSingleItineraryRepository(new PersistedItinerary(itineraryId, sessionId, null, "tarija", "baseline", 0, req, dto)),
            new FakeReplanCatalogRepository(Tarija, [oldPlace, newPlace]),
            new DisabledPlannerAi(),
            Options.Create(new RoutingOptions()),
            Options.Create(new RankingOptions()),
            NullLogger<ReplanStopUseCase>.Instance,
            reservationService: null,
            reservationRepository: resRepo,
            notificationProvider: notifier);

        var replanned = await replanUc.ExecuteAsync(
            itineraryId,
            new ReplanStopRequest(oldPlace.Id, null, "manual_change", AutoDispatchNotification: false),
            sessionId);

        Assert.Equal(newPlace.Id, replanned.ReplacementPlaceId);
        Assert.Contains("Parada cambiada", replanned.BannerEs);
        Assert.DoesNotContain("sin cupo", replanned.BannerEs);
        Assert.Single(resRepo.Cancelled);
        Assert.Single(notifier.CancelledNotifications);
        Assert.Equal(12345L, notifier.CancelledNotifications[0].ProducerTelegramChatId);

        // Producer tapping an expired reservation gets clear Spanish message
        var expiredRes = MakeReservation(Guid.NewGuid(), oldPlace.Id, sessionId, "expired");
        var decisionUc = new HandleProducerDecisionUseCase(
            new FakeReservationRepository([expiredRes]),
            new FakeReplanCatalogRepository(Tarija, [oldPlace]),
            new FakeProducerRepository(),
            replanUc,
            NullLogger<HandleProducerDecisionUseCase>.Instance);

        var decision = await decisionUc.ExecuteAsync(expiredRes.Id, accept: true, chatId: 12345L);
        Assert.True(decision.AlreadyProcessed);
        Assert.Contains("EXPIRADA", decision.UpdatedMessageText);
    }

    [Fact]
    public void AssistantMessage_ExplainsMissingRequestedCategoryHonestly_AndPreservesValidAiMessage()
    {
        var winery = new Place(
            Guid.NewGuid(), "tarija", "don-benigno", "valle_concepcion",
            "Viñedo Don Benigno", "Don Benigno Vineyard", "winery", "family", 14, "", "",
            ["vino"], new LatLng(-21.6932, -64.6551), 3000, 60, AlwaysOpen, true, null, null, Array.Empty<Guid>());

        var restaurant = new Place(
            Guid.NewGuid(), "tarija", "quinta-martha", "valle_concepcion",
            "Quinta Doña Martha", "Quinta Dona Martha", "restaurant", "family", 40, "", "",
            ["almuerzo"], new LatLng(-21.6950, -64.6570), 4000, 75, AlwaysOpen, true, null, null, Array.Empty<Guid>());

        // Case 1: User asks for wineries + a viewpoint ("mirador al paso"), but there is no viewpoint in catalog
        var baseline = ItineraryScheduler.BuildBaselineItinerary(
            Tarija,
            new DateOnly(2026, 11, 28),
            new TimeOnly(9, 30),
            new TimeOnly(16, 0),
            budgetCentavos: 40000,
            partySize: 2,
            groupType: "independent",
            originRegion: "tarija",
            mobility: "car",
            intent: "quiero ir a dos bodegas y un mirador que esté al paso",
            allPlaces: [winery, restaurant],
            transportLines: new Dictionary<string, TransportLine>(),
            dailyUpdates: new Dictionary<Guid, DailySpecial>(),
            activeReservations: Array.Empty<ExistingSlotReservation>(),
            excludedPlaceIds: new HashSet<Guid>(),
            config: new RoutingConfig());

        Assert.False(string.IsNullOrWhiteSpace(baseline.AssistantMessageEs));
        Assert.Contains("mirador", baseline.AssistantMessageEs!, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("Lo siento", baseline.AssistantMessageEs!, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("Viñedo Don Benigno", baseline.AssistantMessageEs!);
        Assert.Contains("viewpoint", baseline.AssistantMessageEn!, StringComparison.OrdinalIgnoreCase);

        // Case 2: AI already gave a polite honest message explaining the missing viewpoint -> preserved as-is
        var aiHonest = ItineraryScheduler.ScheduleAndValidateAiSelection(
            Tarija,
            new DateOnly(2026, 11, 28),
            new TimeOnly(9, 30),
            new TimeOnly(16, 0),
            budgetCentavos: 40000,
            partySize: 2,
            groupType: "independent",
            originRegion: "tarija",
            mobility: "car",
            intent: "quiero dos bodegas y un mirador al paso",
            aiChoices: [new AiStopChoice(winery.Id, null, "Bodega familiar.", "Family winery.", ["vino"])],
            summaryEs: "Ruta vitivinícola.",
            summaryEn: "Wine route.",
            allPlaces: [winery, restaurant],
            transportLines: new Dictionary<string, TransportLine>(),
            dailyUpdates: new Dictionary<Guid, DailySpecial>(),
            activeReservations: Array.Empty<ExistingSlotReservation>(),
            excludedPlaceIds: new HashSet<Guid>(),
            config: new RoutingConfig(),
            candidatesConsidered: 2,
            assistantMessageEs: "Lo siento, no hay un mirador al paso disponible en este horario, pero te armé esta parada en Viñedo Don Benigno.",
            assistantMessageEn: "Sorry, there is no viewpoint along the way in this window, so I planned Viñedo Don Benigno.");

        Assert.Equal(
            "Lo siento, no hay un mirador al paso disponible en este horario, pero te armé esta parada en Viñedo Don Benigno.",
            aiHonest.AssistantMessageEs);

        // Case 3: User asks for "dos bodegas y un mirador", AI celebrates "feliz recorrido de tus dos bodegas y 1 mirador",
        // but budget only fits 1 winery + 1 viewpoint -> C# overrides BOTH summaryEs and assistantMessageEs with budget reason!
        var winery2 = new Place(
            Guid.NewGuid(), "tarija", "la-pampa", "valle_concepcion",
            "Bodega La Pampa", "La Pampa Winery", "winery", "family", 14, "", "",
            ["vino"], new LatLng(-21.6960, -64.6580), 4000, 60, AlwaysOpen, true, null, null, Array.Empty<Guid>());
        var viewpoint = new Place(
            Guid.NewGuid(), "tarija", "mirador-loma", "valle_concepcion",
            "Mirador La Loma", "La Loma Viewpoint", "viewpoint", "community", 50, "", "",
            ["mirador"], new LatLng(-21.6940, -64.6555), 0, 30, AlwaysOpen, false, null, null, Array.Empty<Guid>());

        // Budget = Bs 80 (8000 centavos) for 2 people: winery1 (6000) + viewpoint (0) fits, winery2 (8000) gets trimmed for budget!
        var budgetTrimmed = ItineraryScheduler.ScheduleAndValidateAiSelection(
            Tarija,
            new DateOnly(2026, 11, 28),
            new TimeOnly(9, 30),
            new TimeOnly(16, 0),
            budgetCentavos: 8000,
            partySize: 2,
            groupType: "independent",
            originRegion: "tarija",
            mobility: "car",
            intent: "quiero dos bodegas y un mirador",
            aiChoices:
            [
                new AiStopChoice(winery.Id, null, "Bodega 1", "Winery 1", ["vino"]),
                new AiStopChoice(viewpoint.Id, null, "Mirador", "Viewpoint", ["mirador"]),
                new AiStopChoice(winery2.Id, null, "Bodega 2", "Winery 2", ["vino"])
            ],
            summaryEs: "¡Feliz recorrido de tus dos bodegas y 1 mirador!",
            summaryEn: "Happy tour of your two wineries and 1 viewpoint!",
            allPlaces: [winery, viewpoint, winery2],
            transportLines: new Dictionary<string, TransportLine>(),
            dailyUpdates: new Dictionary<Guid, DailySpecial>(),
            activeReservations: Array.Empty<ExistingSlotReservation>(),
            excludedPlaceIds: new HashSet<Guid>(),
            config: new RoutingConfig(),
            candidatesConsidered: 3,
            assistantMessageEs: "¡Feliz recorrido de tus dos bodegas y 1 mirador!",
            assistantMessageEn: "Happy tour of your two wineries and 1 viewpoint!");

        Assert.Equal(2, budgetTrimmed.Stops.Count);
        Assert.DoesNotContain("dos bodegas", budgetTrimmed.SummaryEs, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("1 bodega y 1 mirador", budgetTrimmed.SummaryEs);
        Assert.Contains("presupuesto de Bs 80", budgetTrimmed.AssistantMessageEs!);
        Assert.Contains("2 bodegas", budgetTrimmed.AssistantMessageEs!);
        Assert.Contains("1 bodega y 1 mirador", budgetTrimmed.AssistantMessageEs!);
        Assert.DoesNotContain("Feliz recorrido", budgetTrimmed.AssistantMessageEs!);

        // Case 4: User asks for "dos bodegas y un mirador" and ALL 3 fit budget -> celebratory message preserved!
        var fullMatch = ItineraryScheduler.ScheduleAndValidateAiSelection(
            Tarija,
            new DateOnly(2026, 11, 28),
            new TimeOnly(9, 30),
            new TimeOnly(16, 0),
            budgetCentavos: 30000,
            partySize: 2,
            groupType: "independent",
            originRegion: "tarija",
            mobility: "car",
            intent: "quiero dos bodegas y un mirador",
            aiChoices:
            [
                new AiStopChoice(winery.Id, null, "Bodega 1", "Winery 1", ["vino"]),
                new AiStopChoice(viewpoint.Id, null, "Mirador", "Viewpoint", ["mirador"]),
                new AiStopChoice(winery2.Id, null, "Bodega 2", "Winery 2", ["vino"])
            ],
            summaryEs: "Ruta de 2 bodegas y 1 mirador.",
            summaryEn: "Route with 2 wineries and 1 viewpoint.",
            allPlaces: [winery, viewpoint, winery2],
            transportLines: new Dictionary<string, TransportLine>(),
            dailyUpdates: new Dictionary<Guid, DailySpecial>(),
            activeReservations: Array.Empty<ExistingSlotReservation>(),
            excludedPlaceIds: new HashSet<Guid>(),
            config: new RoutingConfig(),
            candidatesConsidered: 3,
            assistantMessageEs: "¡Listo! Incluimos tus 2 bodegas y el mirador dentro de tu presupuesto.",
            assistantMessageEn: "All set! We included your 2 wineries and viewpoint within budget.");

        Assert.Equal(3, fullMatch.Stops.Count);
        Assert.Equal("¡Listo! Incluimos tus 2 bodegas y el mirador dentro de tu presupuesto.", fullMatch.AssistantMessageEs);
        Assert.Equal("Ruta de 2 bodegas y 1 mirador.", fullMatch.SummaryEs);
    }

    [Fact]
    public async Task ConfirmAllItinerary_WithEmptyOrNullBody_ReturnsCreatedWithExpiresAt_AndIsIdempotentOnRetry()
    {
        var sessionId = Guid.NewGuid();
        var winery = new Place(
            Guid.NewGuid(), "tarija", "abuelo", "valle_concepcion",
            "Bodega Herencia de mi Abuelo", "Herencia de mi Abuelo Winery", "winery", "family", 12, "", "",
            ["vino"], new LatLng(-21.6421, -64.6422), 2500, 45, AlwaysOpen, true, 1650234942L, null, Array.Empty<Guid>());
        var viewpoint = new Place(
            Guid.NewGuid(), "tarija", "mirador-copa", "centro",
            "Mirador de la Copa", "La Copa Viewpoint", "viewpoint", "community", 30, "", "",
            ["mirador"], new LatLng(-21.5343, -64.7439), 0, 30, AlwaysOpen, false, null, null, Array.Empty<Guid>());

        var itineraryId = Guid.NewGuid();
        var stop1 = new ItineraryStopDto(
            1, winery.Id, winery.Zone, winery.NameEs, winery.NameEn, winery.Category, winery.Scale,
            12, 12, 2, null, new LatLngDto(-21.6421, -64.6422), new TimeOnly(16, 32), new TimeOnly(17, 17),
            5000, new TransportLegDto("car", null, 0, 32, 0), "Bodega", "Winery", ["vino"], null);
        var stop2 = new ItineraryStopDto(
            2, viewpoint.Id, viewpoint.Zone, viewpoint.NameEs, viewpoint.NameEn, viewpoint.Category, viewpoint.Scale,
            30, 30, 2, null, new LatLngDto(-21.5343, -64.7439), new TimeOnly(17, 51), new TimeOnly(18, 21),
            0, new TransportLegDto("car", null, 0, 34, 0), "Mirador", "Viewpoint", ["mirador"], null);

        var dto = new ItineraryResponse(
            itineraryId, "ai", "tarija", new DateOnly(2026, 11, 28), 2, "independent", "tarija",
            false, 0, null, null, [stop1, stop2],
            new ReturnTripDto("car", null, null, new TimeOnly(18, 21), null, 0),
            new BudgetDto(20000, 0, 5000, 5000, 15000, 10000, 12000, 7000),
            new GuaranteesDto(true, true, true, true),
            [new LatLngDto(-21.5355, -64.7296), new LatLngDto(-21.6421, -64.6422)],
            "Resumen", "Summary", new RouteMetricsDto(100, 50, 20, 100, 50, 50, "gemini-3.5-flash-lite", 5, 0), Array.Empty<string>());

        var req = new RouteRequest("tarija", new DateOnly(2026, 11, 28), new TimeOnly(16, 0), new TimeOnly(19, 0),
            20000, 2, "independent", "tarija", "car", "bodega y mirador", "es", null);

        var resRepo = new FakeBatchReservationRepository();
        var notifier = new RecordingNotificationProvider();
        // Evening Bolivia time (22:30 BOT = 02:30 UTC next day) must still treat 2026-11-28 as today!
        var clock = new FixedClock(new DateOnly(2026, 11, 28));

        var uc = new ConfirmItineraryReservationsUseCase(
            new FakeSingleItineraryRepository(new PersistedItinerary(itineraryId, sessionId, null, "tarija", "ai", 0, req, dto)),
            new FakeConfirmCatalogRepository(Tarija, [winery, viewpoint],
            [
                new DailySpecial(Guid.NewGuid(), winery.Id, new DateOnly(2026, 11, 28), true, 10, "Vino patero", "Local wine", 2500, null),
                new DailySpecial(Guid.NewGuid(), winery.Id, new DateOnly(2026, 11, 28), true, 10, "Vino patero", "Local wine", 2500, null)
            ]),
            resRepo,
            notifier,
            clock,
            NullLogger<ConfirmItineraryReservationsUseCase>.Instance,
            Options.Create(new TelegramOptions { PendingReservationTimeoutMinutes = 15 }));

        // 1st call with empty {} body -> CreatedAny = true (controller returns 201 Created)
        var first = await uc.ExecuteAsync(itineraryId, new ConfirmAllRequest(), sessionId, null);
        Assert.True(first.CreatedAny);
        Assert.Equal(1, first.Response.CreatedCount);
        Assert.Equal(1, first.Response.SkippedNonReservableCount);
        Assert.Single(first.Response.Reservations);
        Assert.True(first.Response.Reservations[0].NotificationSent);
        Assert.NotNull(first.Response.Reservations[0].ExpiresAt);
        Assert.Equal(1, notifier.SentRequestCount);

        // 2nd call with null body -> idempotent retry (controller returns 200 OK, no duplicate Telegram)
        var second = await uc.ExecuteAsync(itineraryId, null, sessionId, null);
        Assert.False(second.CreatedAny);
        Assert.Equal(0, second.Response.CreatedCount);
        Assert.Single(second.Response.Reservations);
        Assert.NotNull(second.Response.Reservations[0].ExpiresAt);
        Assert.Equal(1, notifier.SentRequestCount);
    }

    private sealed class FakeConfirmCatalogRepository(City city, IReadOnlyList<Place> places, IReadOnlyList<DailySpecial> dailyUpdates) : ICatalogRepository
    {
        public bool IsConfigured => true;
        public Task<bool> PingDatabaseAsync(CancellationToken ct = default) => Task.FromResult(true);
        public Task<IReadOnlyList<City>> GetActiveCitiesAsync(CancellationToken ct = default) => Task.FromResult<IReadOnlyList<City>>([city]);
        public Task<City?> GetCityByIdAsync(string cityId, CancellationToken ct = default) => Task.FromResult<City?>(city);
        public Task<CatalogLoadResult?> LoadCityCatalogAsync(string cityId, DateOnly date, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<Place>> GetActivePlacesAsync(string? cityId = null, CancellationToken ct = default) => Task.FromResult(places);
        public Task<Place?> GetPlaceByIdAsync(Guid placeId, CancellationToken ct = default) => Task.FromResult(places.FirstOrDefault(p => p.Id == placeId));
        public Task<IReadOnlyList<TransportLine>> GetTransportLinesByCityAsync(string cityId, CancellationToken ct = default) => Task.FromResult<IReadOnlyList<TransportLine>>(Array.Empty<TransportLine>());
        public Task<IReadOnlyList<DailySpecial>> GetDailyUpdatesByCityAndDateAsync(string cityId, DateOnly date, CancellationToken ct = default) => Task.FromResult(dailyUpdates);
        public Task<IReadOnlyList<ExistingSlotReservation>> GetActiveReservationsByCityAndDateAsync(string cityId, DateOnly date, CancellationToken ct = default) => Task.FromResult<IReadOnlyList<ExistingSlotReservation>>(Array.Empty<ExistingSlotReservation>());
        public Task<IReadOnlyList<HybridMatchCandidate>> MatchPlacesHybridAsync(string cityId, float[]? queryEmbedding, int maxPricePerPersonCentavos, string mobility, int minUnitCapacity, int maxWalkMinutes, int limit, DateOnly visitDate, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<Guid>> GetSimilarPlacesAsync(Guid placeId, int limit = 5, CancellationToken ct = default) => Task.FromResult<IReadOnlyList<Guid>>(Array.Empty<Guid>());
        public Task<int> UpdatePlaceEmbeddingAsync(Guid placeId, float[] embedding, string modelName, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<InstitutionalStatRow>> GetInstitutionalStatsRowsAsync(string cityId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<DemoResetResult> ResetDemoStateAsync(bool clearItineraries, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<bool> UpdateTransportLineStatusAsync(string lineId, string serviceStatus, string? statusMessageEs, string? statusMessageEn, CancellationToken ct = default) => throw new NotImplementedException();
    }

    private sealed class FakeBatchReservationRepository : IReservationRepository
    {
        private readonly List<Reservation> _rows = new();

        public Task<BatchInsertResult> CreateBatchTransactionalAsync(
            Guid itineraryId, Guid clientSessionId, Guid? authUserId, IReadOnlyList<BatchReservationCandidate> candidates, CancellationToken ct = default)
        {
            var existingKeys = _rows
                .Where(r => r.ItineraryId == itineraryId && r.Status is "pending" or "confirmed")
                .Select(r => (r.PlaceId, r.StopOrder ?? 0))
                .ToHashSet();

            var created = new List<Reservation>();
            var now = DateTimeOffset.UtcNow;
            foreach (var c in candidates)
            {
                if (existingKeys.Contains((c.PlaceId, c.StopOrder)))
                    continue;

                var r = new Reservation(
                    Guid.NewGuid(), itineraryId, c.StopOrder, c.PlaceId, clientSessionId, authUserId,
                    c.VisitDate, c.ArrivalTime, c.DepartureTime, c.PartySize, c.SubgroupLabel,
                    c.GroupType, c.OriginRegion, c.TouristLanguage, c.Note, "pending",
                    null, false, null, null, now, now);
                _rows.Add(r);
                created.Add(r);
            }

            var allActive = _rows.Where(r => r.ItineraryId == itineraryId && r.Status is "pending" or "confirmed").ToList();
            return Task.FromResult(new BatchInsertResult(created, allActive));
        }

        public Task UpdateTelegramMessageIdAsync(Guid reservationId, long messageId, CancellationToken ct = default)
        {
            var idx = _rows.FindIndex(r => r.Id == reservationId);
            if (idx >= 0) _rows[idx] = _rows[idx] with { TelegramMessageId = messageId };
            return Task.CompletedTask;
        }

        public Task<Reservation?> GetByIdAsync(Guid reservationId, CancellationToken ct = default) => Task.FromResult(_rows.FirstOrDefault(r => r.Id == reservationId));
        public Task<IReadOnlyList<Reservation>> GetByItineraryAsync(Guid itineraryId, CancellationToken ct = default) => Task.FromResult<IReadOnlyList<Reservation>>(_rows.Where(r => r.ItineraryId == itineraryId).ToList());
        public Task<(Reservation Created, int OccupiedAfter)> CreateSingleTransactionalAsync(Place place, Guid? itineraryId, int? stopOrder, string? subgroupLabel, Guid clientSessionId, Guid? authUserId, DateOnly visitDate, TimeOnly arrivalTime, TimeOnly departureTime, int partySize, string groupType, string originRegion, string touristLanguage, string? note, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<bool> ConfirmReservationIdempotentAsync(Guid reservationId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<bool> RejectReservationAtomicAsync(Guid reservationId, Guid? replacedByPlaceId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<ExpiredOrCancelledReservationInfo>> ExpirePendingReservationsAsync(TimeSpan maxAge, CancellationToken ct = default) => Task.FromResult<IReadOnlyList<ExpiredOrCancelledReservationInfo>>(Array.Empty<ExpiredOrCancelledReservationInfo>());
        public Task<IReadOnlyList<ExpiredOrCancelledReservationInfo>> CancelActiveItineraryStopReservationsAsync(Guid itineraryId, Guid placeId, string? subgroupLabel, Guid? replacedByPlaceId, CancellationToken ct = default) => Task.FromResult<IReadOnlyList<ExpiredOrCancelledReservationInfo>>(Array.Empty<ExpiredOrCancelledReservationInfo>());
        public Task<(double NewRatingAvg, int NewRatingCount)> InsertPlaceRatingAsync(Guid placeId, Guid reservationId, Guid clientSessionId, int stars, string? comment, CancellationToken ct = default) => throw new NotImplementedException();
    }

    private sealed class RecordingNotificationProvider : INotificationProvider
    {
        public int SentRequestCount { get; private set; }
        public List<ExpiredOrCancelledReservationInfo> CancelledNotifications { get; } = new();
        public List<ExpiredOrCancelledReservationInfo> ExpiredNotifications { get; } = new();

        public Task<long?> SendReservationRequestAsync(long chatId, Reservation reservation, Place place, int effectiveMaxCapacity, int occupiedIfAccepted, CancellationToken ct = default)
        {
            SentRequestCount++;
            return Task.FromResult<long?>(1001L);
        }

        public Task NotifyReservationExpiredAsync(ExpiredOrCancelledReservationInfo reservation, int timeoutMinutes, CancellationToken ct = default)
        {
            ExpiredNotifications.Add(reservation);
            return Task.CompletedTask;
        }

        public Task NotifyReservationCancelledByVisitorAsync(ExpiredOrCancelledReservationInfo reservation, string? reason, CancellationToken ct = default)
        {
            CancelledNotifications.Add(reservation);
            return Task.CompletedTask;
        }
    }

    private sealed class FakeSingleItineraryRepository(PersistedItinerary item) : IItineraryRepository
    {
        public Task SaveItineraryAsync(Guid? clientSessionId, Guid? authUserId, RouteRequest request, ItineraryResponse response, CancellationToken ct = default) => Task.CompletedTask;
        public Task<PersistedItinerary?> GetItineraryAsync(Guid itineraryId, CancellationToken ct = default) => Task.FromResult<PersistedItinerary?>(item);
        public Task<int> UpdateItineraryAfterReplanAsync(Guid itineraryId, ItineraryResponse updatedResponse, CancellationToken ct = default) => Task.FromResult(item.ReplanCount + 1);
        public Task<IReadOnlySet<Guid>> GetRejectedPlaceIdsForItineraryAsync(Guid itineraryId, CancellationToken ct = default) => Task.FromResult<IReadOnlySet<Guid>>(new HashSet<Guid>());
    }

    private sealed class FakeReplanCatalogRepository(City city, IReadOnlyList<Place> places) : ICatalogRepository
    {
        public bool IsConfigured => true;
        public Task<bool> PingDatabaseAsync(CancellationToken ct = default) => Task.FromResult(true);
        public Task<IReadOnlyList<City>> GetActiveCitiesAsync(CancellationToken ct = default) => Task.FromResult<IReadOnlyList<City>>([city]);
        public Task<City?> GetCityByIdAsync(string cityId, CancellationToken ct = default) => Task.FromResult<City?>(city);
        public Task<CatalogLoadResult?> LoadCityCatalogAsync(string cityId, DateOnly date, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<Place>> GetActivePlacesAsync(string? cityId = null, CancellationToken ct = default) => Task.FromResult(places);
        public Task<Place?> GetPlaceByIdAsync(Guid placeId, CancellationToken ct = default) => Task.FromResult(places.FirstOrDefault(p => p.Id == placeId));
        public Task<IReadOnlyList<TransportLine>> GetTransportLinesByCityAsync(string cityId, CancellationToken ct = default) => Task.FromResult<IReadOnlyList<TransportLine>>(Array.Empty<TransportLine>());
        public Task<IReadOnlyList<DailySpecial>> GetDailyUpdatesByCityAndDateAsync(string cityId, DateOnly date, CancellationToken ct = default) => Task.FromResult<IReadOnlyList<DailySpecial>>(Array.Empty<DailySpecial>());
        public Task<IReadOnlyList<ExistingSlotReservation>> GetActiveReservationsByCityAndDateAsync(string cityId, DateOnly date, CancellationToken ct = default) => Task.FromResult<IReadOnlyList<ExistingSlotReservation>>(Array.Empty<ExistingSlotReservation>());
        public Task<IReadOnlyList<HybridMatchCandidate>> MatchPlacesHybridAsync(string cityId, float[]? queryEmbedding, int maxPricePerPersonCentavos, string mobility, int minUnitCapacity, int maxWalkMinutes, int limit, DateOnly visitDate, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<Guid>> GetSimilarPlacesAsync(Guid placeId, int limit = 5, CancellationToken ct = default) => Task.FromResult<IReadOnlyList<Guid>>(Array.Empty<Guid>());
        public Task<int> UpdatePlaceEmbeddingAsync(Guid placeId, float[] embedding, string modelName, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<IReadOnlyList<InstitutionalStatRow>> GetInstitutionalStatsRowsAsync(string cityId, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<DemoResetResult> ResetDemoStateAsync(bool clearItineraries, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<bool> UpdateTransportLineStatusAsync(string lineId, string serviceStatus, string? statusMessageEs, string? statusMessageEn, CancellationToken ct = default) => throw new NotImplementedException();
    }

    private sealed class DisabledPlannerAi : IItineraryPlannerAi
    {
        public bool IsConfigured => false;
        public Task<AiSelectionResult> SelectStopsAsync(ValidatedRouteRequest request, IReadOnlyList<AiPlannerCandidate> topCandidates, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<(string ReasonEs, string ReasonEn)?> GenerateReplanReasonAsync(string previousPlaceNameEs, string previousPlaceNameEn, Place replacementPlace, TimeOnly arrivalTime, int savedCentavos, CancellationToken ct = default) => Task.FromResult<(string, string)?>(null);
        public Task<RawLlmRouteResponse> GenerateRawLlmRouteAsync(ValidatedRouteRequest request, CancellationToken ct = default) => throw new NotImplementedException();
    }
}
