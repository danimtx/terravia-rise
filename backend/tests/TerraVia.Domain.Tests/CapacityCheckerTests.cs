using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;
using TerraVia.Domain.Routes;

namespace TerraVia.Domain.Tests;

public class CapacityCheckerTests
{
    private static Place MakeVineyard(int maxCapacity = 14) => new(
        Guid.Parse("3f91a2c0-8812-4c31-9e12-09a11bc28190"),
        "tarija",
        "vinedo-don-benigno",
        "valle_concepcion",
        "Viñedo Don Benigno",
        "Don Benigno Vineyard",
        "winery",
        "family",
        maxCapacity,
        "Bodega familiar",
        "Family winery",
        ["vino_patero"],
        new LatLng(-21.6932, -64.6551),
        3000,
        60,
        OpeningHours.Empty,
        true,
        null,
        null,
        Array.Empty<Guid>());

    [Fact]
    public void CapacityChecker_DetectsOverlappingSlotsAndIgnoresAdjacentSlots()
    {
        var place = MakeVineyard(14);
        var reservations = new List<ExistingSlotReservation>
        {
            new(place.Id, new TimeOnly(10, 0), new TimeOnly(11, 0), 10),
            new(place.Id, new TimeOnly(11, 0), new TimeOnly(12, 0), 8)
        };

        // Overlap with 10:00-11:00 only -> 10 occupied, 4 free
        Assert.Equal(10, CapacityChecker.GetOccupiedSpots(place.Id, new TimeOnly(10, 0), new TimeOnly(11, 0), reservations));
        Assert.Equal(4, CapacityChecker.GetAvailableSpots(place, null, new TimeOnly(10, 0), new TimeOnly(11, 0), reservations));

        // Overlap with both (10:30-11:30) -> 18 occupied, 0 free
        Assert.Equal(18, CapacityChecker.GetOccupiedSpots(place.Id, new TimeOnly(10, 30), new TimeOnly(11, 30), reservations));
        Assert.Equal(0, CapacityChecker.GetAvailableSpots(place, null, new TimeOnly(10, 30), new TimeOnly(11, 30), reservations));
    }

    [Fact]
    public void CapacityChecker_AppliesDailyCapacityOverride()
    {
        var place = MakeVineyard(14);
        var overrideSpecial = new DailySpecial(Guid.NewGuid(), place.Id, new DateOnly(2026, 11, 28), true, 10, null, null, null, null);
        var reservations = new List<ExistingSlotReservation>
        {
            new(place.Id, new TimeOnly(10, 0), new TimeOnly(11, 0), 6)
        };

        Assert.Equal(4, CapacityChecker.GetAvailableSpots(place, overrideSpecial, new TimeOnly(10, 0), new TimeOnly(11, 0), reservations));
        Assert.False(CapacityChecker.HasCapacity(place, overrideSpecial, new TimeOnly(10, 0), new TimeOnly(11, 0), 5, reservations));
    }
}
