using TerraVia.Application.Catalog;
using TerraVia.Application.Common;
using TerraVia.Application.ProducerAssistant;
using TerraVia.Application.Reservations;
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
        public Task<int> ExpirePendingReservationsAsync(TimeSpan maxAge, CancellationToken ct = default) => throw new NotImplementedException();
    }
}
