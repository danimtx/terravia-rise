using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;
using TerraVia.Domain.Routes;

namespace TerraVia.Domain.Tests;

public class GroupDistributionAndSchedulerTests
{
    private static readonly City Tarija = new(
        "tarija",
        "Tarija — Valle Central",
        "Tarija — Central Valley",
        new LatLng(-21.5355, -64.7296),
        11,
        "America/La_Paz",
        true);

    private static readonly OpeningHours WeekendOpen = OpeningHours.FromJson("""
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

    private static IReadOnlyDictionary<string, TransportLine> SampleLines()
    {
        var line = new TransportLine(
            "tja-concepcion",
            "tarija",
            "Trufi Valle de la Concepción",
            "Concepción Shared Van",
            "Mercado Campesino",
            new LatLng(-21.5342, -64.7251),
            700,
            20,
            new TimeOnly(6, 30),
            new TimeOnly(18, 0),
            new TimeOnly(18, 30),
            35,
            Array.Empty<LatLng>(),
            Array.Empty<TransportStop>());

        return new Dictionary<string, TransportLine> { [line.Id] = line };
    }

    private static List<Place> SamplePlaces()
    {
        var stopId = Guid.Parse("9102ab10-1122-4a89-8011-77c81209fa02");
        return
        [
            new Place(
                Guid.Parse("3f91a2c0-8812-4c31-9e12-09a11bc28190"),
                "tarija", "don-benigno", "valle_concepcion",
                "Viñedo Familiar Don Benigno", "Don Benigno Family Vineyard",
                "winery", "family", 14,
                "Vino patero artesanal", "Artisanal patero wine",
                ["vino_patero", "familiar"],
                new LatLng(-21.6932, -64.6551),
                3000, 60, WeekendOpen, true, null,
                new NearestStopInfo(stopId, "tja-concepcion", 7),
                Array.Empty<Guid>()),
            new Place(
                Guid.Parse("18c90123-9981-4d11-b021-99a01238de44"),
                "tarija", "la-pampa", "valle_concepcion",
                "Bodega Artesanal La Pampa", "La Pampa Artisanal Winery",
                "winery", "artisanal", 15,
                "Cata artesanal", "Artisanal tasting",
                ["vino_patero", "artesanal"],
                new LatLng(-21.6961, -64.6572),
                3000, 60, WeekendOpen, true, null,
                new NearestStopInfo(stopId, "tja-concepcion", 9),
                Array.Empty<Guid>()),
            new Place(
                Guid.Parse("52a19010-2214-4f91-a100-44b89100aa12"),
                "tarija", "dona-martha", "valle_concepcion",
                "Quinta Campestre Doña Martha", "Doña Martha Countryside Restaurant",
                "restaurant", "family", 60,
                "Chancho a la cruz", "Wood-fired pork",
                ["chancho_a_la_cruz", "familiar"],
                new LatLng(-21.6889, -64.6502),
                4250, 90, WeekendOpen, true, null,
                new NearestStopInfo(stopId, "tja-concepcion", 5),
                Array.Empty<Guid>())
        ];
    }

    [Fact]
    public void BuildBaselineItinerary_Delegation24_SplitsIntoSubgroupAandB_ThenReunitesForLunch()
    {
        var cfg = new RoutingConfig();
        var itinerary = ItineraryScheduler.BuildBaselineItinerary(
            Tarija,
            new DateOnly(2026, 11, 28),
            new TimeOnly(9, 30),
            new TimeOnly(17, 0),
            240000,
            24,
            "delegation",
            "santa_cruz",
            "charter",
            "vino patero y chancho a la cruz",
            SamplePlaces(),
            SampleLines(),
            new Dictionary<Guid, DailySpecial>(),
            Array.Empty<ExistingSlotReservation>(),
            new HashSet<Guid>(),
            cfg);

        Assert.True(itinerary.HasSubgroupRotation);
        Assert.Equal(3, itinerary.Stops.Count);

        var stopA = itinerary.Stops[0];
        var stopB = itinerary.Stops[1];
        var lunch = itinerary.Stops[2];

        Assert.Equal("A", stopA.SubgroupLabel);
        Assert.Equal("B", stopB.SubgroupLabel);
        Assert.Equal(12, stopA.AssignedPartySize);
        Assert.Equal(12, stopB.AssignedPartySize);
        Assert.Equal(stopA.ArrivalTime, stopB.ArrivalTime);
        Assert.Equal(0, stopB.TransportToHere.CostCentavos);
        Assert.Equal(0, stopB.TransportToHere.DurationMin);

        Assert.Null(lunch.SubgroupLabel);
        Assert.Equal(24, lunch.AssignedPartySize);
        Assert.Equal("restaurant", lunch.Category);

        // Exact transport sum parity and strict budget cap
        var legsTransportSum = itinerary.Stops.Sum(s => s.TransportToHere.CostCentavos) + itinerary.ReturnTrip.CostCentavos;
        Assert.Equal(itinerary.Budget.TransportCentavos, legsTransportSum);
        Assert.True(itinerary.Budget.TotalCentavos <= 240000);
        Assert.Equal(10000, itinerary.Budget.LocalEconomyShareBp);
    }

    [Fact]
    public void BuildBaselineItinerary_TwoGuestsTransit_RespectsWalkLimitAndSafeReturn()
    {
        var cfg = new RoutingConfig();
        var itinerary = ItineraryScheduler.BuildBaselineItinerary(
            Tarija,
            new DateOnly(2026, 11, 28),
            new TimeOnly(10, 0),
            new TimeOnly(17, 0),
            40000,
            2,
            "independent",
            "tarija",
            "transit",
            "vino patero",
            SamplePlaces(),
            SampleLines(),
            new Dictionary<Guid, DailySpecial>(),
            Array.Empty<ExistingSlotReservation>(),
            new HashSet<Guid>(),
            cfg);

        Assert.False(itinerary.HasSubgroupRotation);
        Assert.True(itinerary.Stops.Count >= 1);
        Assert.All(itinerary.Stops, s =>
        {
            Assert.Null(s.SubgroupLabel);
            Assert.Equal(2, s.AssignedPartySize);
            Assert.True(s.TransportToHere.WalkMin <= cfg.MaxTransitWalkMinutes);
        });
        Assert.True(itinerary.ReturnTrip.DepartureTime <= itinerary.ReturnTrip.LastDepartureTime);
        Assert.True(itinerary.Budget.TotalCentavos <= 40000);
    }

    [Fact]
    public void BuildBaselineItinerary_ThrowsBudgetInfeasible_WhenBudgetTooLow()
    {
        var ex = Assert.Throws<DomainException>(() =>
            ItineraryScheduler.BuildBaselineItinerary(
                Tarija,
                new DateOnly(2026, 11, 28),
                new TimeOnly(10, 0),
                new TimeOnly(16, 0),
                5000,
                24,
                "delegation",
                "santa_cruz",
                "charter",
                null,
                SamplePlaces(),
                SampleLines(),
                new Dictionary<Guid, DailySpecial>(),
                Array.Empty<ExistingSlotReservation>(),
                new HashSet<Guid>(),
                new RoutingConfig()));

        Assert.Equal(422, ex.StatusCode);
        Assert.Equal(ErrorCodes.BudgetInfeasible, ex.Code);
    }
}
