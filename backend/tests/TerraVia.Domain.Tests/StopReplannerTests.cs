using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;
using TerraVia.Domain.Routes;

namespace TerraVia.Domain.Tests;

public class StopReplannerTests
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
    public void Replan_SubgroupB_PreservesSubgroupAAndExcludesRejectedPlace()
    {
        var placeAId = Guid.Parse("3f91a2c0-8812-4c31-9e12-09a11bc28190");
        var placeBId = Guid.Parse("18c90123-9981-4d11-b021-99a01238de44");
        var replacementId = Guid.Parse("77a12900-4410-4b22-910a-55f81029cb11");
        var lunchId = Guid.Parse("52a19010-2214-4f91-a100-44b89100aa12");

        var places = new List<Place>
        {
            new(placeAId, "tarija", "don-benigno", "valle_concepcion", "Viñedo Don Benigno", "Don Benigno", "winery", "family", 14, "", "", ["vino"], new LatLng(-21.6932, -64.6551), 3000, 60, AlwaysOpen, true, null, null, Array.Empty<Guid>()),
            new(placeBId, "tarija", "la-pampa", "valle_concepcion", "Bodega La Pampa", "La Pampa", "winery", "artisanal", 15, "", "", ["vino"], new LatLng(-21.6961, -64.6572), 3000, 60, AlwaysOpen, true, null, null, Array.Empty<Guid>()),
            new(replacementId, "tarija", "el-molino", "valle_concepcion", "Viñedo Familiar El Molino", "El Molino", "winery", "family", 16, "", "", ["vino"], new LatLng(-21.6945, -64.6560), 2500, 60, AlwaysOpen, true, null, null, Array.Empty<Guid>()),
            new(lunchId, "tarija", "dona-martha", "valle_concepcion", "Quinta Doña Martha", "Doña Martha", "restaurant", "family", 60, "", "", ["almuerzo"], new LatLng(-21.6889, -64.6502), 4250, 90, AlwaysOpen, true, null, null, Array.Empty<Guid>())
        };

        var cfg = new RoutingConfig();
        var initial = ItineraryScheduler.BuildBaselineItinerary(
            Tarija,
            new DateOnly(2026, 11, 28),
            new TimeOnly(9, 30),
            new TimeOnly(17, 0),
            240000,
            24,
            "delegation",
            "santa_cruz",
            "charter",
            "vino",
            places.Where(p => p.Id != replacementId).ToList(),
            new Dictionary<string, TransportLine>(),
            new Dictionary<Guid, DailySpecial>(),
            Array.Empty<ExistingSlotReservation>(),
            new HashSet<Guid>(),
            cfg);

        var subgroupBStop = initial.Stops.First(s => s.SubgroupLabel == "B");
        var outcome = StopReplanner.Replan(
            initial,
            Tarija,
            subgroupBStop.PlaceId,
            "B",
            "charter",
            places,
            new Dictionary<string, TransportLine>(),
            new Dictionary<Guid, DailySpecial>(),
            Array.Empty<ExistingSlotReservation>(),
            new HashSet<Guid> { subgroupBStop.PlaceId },
            [replacementId],
            cfg);

        Assert.Equal(replacementId, outcome.ReplacementPlace.Id);
        Assert.Equal(1, outcome.UpdatedItinerary.ReplanCount);
        Assert.Equal(placeAId, outcome.UpdatedItinerary.Stops[0].PlaceId); // Subgroup A intact!
        Assert.Equal(replacementId, outcome.UpdatedItinerary.Stops[1].PlaceId);
        Assert.Equal("B", outcome.UpdatedItinerary.Stops[1].SubgroupLabel);
        Assert.True(outcome.UpdatedItinerary.Budget.TotalCentavos <= 240000);
        Assert.NotNull(outcome.UpdatedItinerary.LastReplanBannerEs);
    }

    [Fact]
    public void Replan_ThrowsNoReplacementAvailable_WhenNoAlternativeFits()
    {
        var placeAId = Guid.Parse("3f91a2c0-8812-4c31-9e12-09a11bc28190");
        var placeBId = Guid.Parse("18c90123-9981-4d11-b021-99a01238de44");

        var places = new List<Place>
        {
            new(placeAId, "tarija", "don-benigno", "valle_concepcion", "Viñedo Don Benigno", "Don Benigno", "winery", "family", 14, "", "", ["vino"], new LatLng(-21.6932, -64.6551), 3000, 60, AlwaysOpen, true, null, null, Array.Empty<Guid>()),
            new(placeBId, "tarija", "la-pampa", "valle_concepcion", "Bodega La Pampa", "La Pampa", "winery", "artisanal", 15, "", "", ["vino"], new LatLng(-21.6961, -64.6572), 3000, 60, AlwaysOpen, true, null, null, Array.Empty<Guid>())
        };

        var cfg = new RoutingConfig();
        var initial = ItineraryScheduler.BuildBaselineItinerary(
            Tarija,
            new DateOnly(2026, 11, 28),
            new TimeOnly(9, 30),
            new TimeOnly(17, 0),
            240000,
            24,
            "delegation",
            "santa_cruz",
            "charter",
            "vino",
            places,
            new Dictionary<string, TransportLine>(),
            new Dictionary<Guid, DailySpecial>(),
            Array.Empty<ExistingSlotReservation>(),
            new HashSet<Guid>(),
            cfg);

        var ex = Assert.Throws<DomainException>(() => StopReplanner.Replan(
            initial,
            Tarija,
            placeBId,
            "B",
            "charter",
            places,
            new Dictionary<string, TransportLine>(),
            new Dictionary<Guid, DailySpecial>(),
            Array.Empty<ExistingSlotReservation>(),
            new HashSet<Guid> { placeBId },
            Array.Empty<Guid>(),
            cfg));

        Assert.Equal(422, ex.StatusCode);
        Assert.Equal(ErrorCodes.NoReplacementAvailable, ex.Code);
    }
}
