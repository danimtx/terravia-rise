using TerraVia.Domain.Catalog;

namespace TerraVia.Domain.Routes;

public sealed record ExistingSlotReservation(
    Guid PlaceId,
    TimeOnly ArrivalTime,
    TimeOnly DepartureTime,
    int PartySize);

public static class CapacityChecker
{
    public static int GetOccupiedSpots(
        Guid placeId,
        TimeOnly arrival,
        TimeOnly departure,
        IReadOnlyList<ExistingSlotReservation> activeReservations)
    {
        var occupied = 0;
        for (var i = 0; i < activeReservations.Count; i++)
        {
            var r = activeReservations[i];
            if (r.PlaceId == placeId && r.ArrivalTime < departure && r.DepartureTime > arrival)
                occupied += r.PartySize;
        }
        return occupied;
    }

    public static int GetAvailableSpots(
        Place place,
        DailySpecial? dailyUpdate,
        TimeOnly arrival,
        TimeOnly departure,
        IReadOnlyList<ExistingSlotReservation> activeReservations)
    {
        var effectiveMax = place.EffectiveMaxCapacity(dailyUpdate);
        var occupied = GetOccupiedSpots(place.Id, arrival, departure, activeReservations);
        return Math.Max(0, effectiveMax - occupied);
    }

    public static bool HasCapacity(
        Place place,
        DailySpecial? dailyUpdate,
        TimeOnly arrival,
        TimeOnly departure,
        int requiredPartySize,
        IReadOnlyList<ExistingSlotReservation> activeReservations)
        => GetAvailableSpots(place, dailyUpdate, arrival, departure, activeReservations) >= requiredPartySize;
}
