using TerraVia.Application.Catalog;
using TerraVia.Application.Common;
using TerraVia.Application.Reservations;
using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;
using TerraVia.Domain.Reservations;
using TerraVia.Domain.Routes;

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
