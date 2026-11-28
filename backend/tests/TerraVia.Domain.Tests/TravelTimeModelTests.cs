using TerraVia.Domain.Common;
using TerraVia.Domain.Routes;

namespace TerraVia.Domain.Tests;

public class TravelTimeModelTests
{
    [Fact]
    public void CalculateWalkMinutes_MatchesPostGisFormulaExactly()
    {
        // 400 m * 1.3 = 520 m / 75 m/min = 6.933 -> CEIL = 7 min
        Assert.Equal(7, TravelTimeModel.CalculateWalkMinutes(0.4));
        Assert.Equal(1, TravelTimeModel.CalculateWalkMinutes(0.02));
    }

    [Fact]
    public void CalculateCharterUnits_AndBoardingBuffer()
    {
        Assert.Equal(1, TravelTimeModel.CalculateCharterUnits(15, 15));
        Assert.Equal(2, TravelTimeModel.CalculateCharterUnits(16, 15));
        Assert.Equal(2, TravelTimeModel.CalculateCharterUnits(24, 15));
        Assert.Equal(4, TravelTimeModel.CalculateCharterUnits(60, 15));

        var legNoBuffer = TravelTimeModel.CalculateCharterLegMinutes(18.0, 0);
        var legWithBuffer = TravelTimeModel.CalculateCharterLegMinutes(18.0, 8);
        Assert.Equal(legNoBuffer + 8, legWithBuffer);
    }

    [Fact]
    public void ValidateMobilityForPartySize_RejectsOversizedTransitOrCar()
    {
        var transitEx = Assert.Throws<DomainException>(() => TravelTimeModel.ValidateMobilityForPartySize("transit", 20));
        Assert.Equal(422, transitEx.StatusCode);
        Assert.Equal(ErrorCodes.TransitGroupTooLarge, transitEx.Code);

        var carEx = Assert.Throws<DomainException>(() => TravelTimeModel.ValidateMobilityForPartySize("car", 12));
        Assert.Equal(422, carEx.StatusCode);
        Assert.Equal(ErrorCodes.CarGroupTooLarge, carEx.Code);

        TravelTimeModel.ValidateMobilityForPartySize("charter", 24);
    }

    [Fact]
    public void SafeReturnShield_EnforcesLastReturnDeparture()
    {
        Assert.True(TravelTimeModel.IsSafeReturn(new TimeOnly(17, 45), new TimeOnly(17, 45)));
        Assert.False(TravelTimeModel.IsSafeReturn(new TimeOnly(17, 46), new TimeOnly(17, 45)));
    }
}
