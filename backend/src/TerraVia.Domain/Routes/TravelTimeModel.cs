using TerraVia.Domain.Common;

namespace TerraVia.Domain.Routes;

public static class TravelTimeModel
{
    public static void ValidateMobilityForPartySize(string mobility, int partySize)
    {
        if (mobility == "transit" && partySize > 8)
        {
            throw new DomainException(
                422,
                ErrorCodes.TransitGroupTooLarge,
                "Public transit group size exceeded",
                $"Public transit supports 1 to 8 guests, received {partySize}. Switch mobility to 'charter'.");
        }

        if (mobility == "car" && partySize > 10)
        {
            throw new DomainException(
                422,
                ErrorCodes.CarGroupTooLarge,
                "Car group size exceeded",
                $"Car mode supports 1 to 10 guests, received {partySize}. Switch mobility to 'charter'.");
        }
    }

    public static int CalculateWalkMinutes(double distKm)
        => Math.Max(1, (int)Math.Ceiling((distKm * 1.3 / 4.5) * 60.0));

    public static int CalculateCharterUnits(int partySize, int charterMinibusCap)
        => (int)Math.Ceiling(partySize / (double)Math.Max(1, charterMinibusCap));

    public static int CalculateCharterLegMinutes(double distKm, int boardingBufferMinutes)
        => Math.Max(5, (int)Math.Ceiling((distKm * 1.4 / 38.0) * 60.0)) + boardingBufferMinutes;

    public static int CalculateCarLegMinutes(double distKm)
        => Math.Max(3, (int)Math.Ceiling((distKm * 1.4 / 40.0) * 60.0));

    public static int CalculateCharterTotalCentavos(int partySize, double totalDistKm, RoutingConfig config)
    {
        var units = CalculateCharterUnits(partySize, config.CharterMinibusCap);
        var perUnit = config.CharterMinibusBaseCentavos +
                      (int)Math.Round(totalDistKm * config.CharterMinibusCentavosPerKm, MidpointRounding.AwayFromZero);
        return units * perUnit;
    }

    public static int CalculateTaxiEstimateCentavos(int partySize, double totalDistKm, RoutingConfig config)
    {
        var taxis = (int)Math.Ceiling(partySize / 4.0);
        var perTaxi = (int)Math.Round(totalDistKm * config.TaxiCentavosPerKm, MidpointRounding.AwayFromZero);
        return Math.Max(0, taxis * perTaxi);
    }

    public static bool IsSafeReturn(TimeOnly boardingTime, TimeOnly lastReturnDeparture)
        => boardingTime <= lastReturnDeparture;
}
