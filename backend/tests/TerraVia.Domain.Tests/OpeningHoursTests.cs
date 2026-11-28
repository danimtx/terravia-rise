using TerraVia.Domain.Catalog;

namespace TerraVia.Domain.Tests;

public class OpeningHoursTests
{
    private static readonly OpeningHours SampleHours = OpeningHours.FromJson("""
        {
          "mon": [],
          "tue": [["09:00", "17:30"]],
          "sat": [["09:00", "18:00"]],
          "sun": [["09:30", "16:30"]]
        }
        """);

    [Fact]
    public void IsOpenDuring_RespectsDayAndWindow()
    {
        Assert.False(SampleHours.IsOpenDuring(DayOfWeek.Monday, new TimeOnly(10, 0), new TimeOnly(11, 0)));
        Assert.True(SampleHours.IsOpenDuring(DayOfWeek.Saturday, new TimeOnly(10, 30), new TimeOnly(11, 30)));
        Assert.False(SampleHours.IsOpenDuring(DayOfWeek.Sunday, new TimeOnly(16, 0), new TimeOnly(17, 0)));
    }

    [Fact]
    public void IsOpenDuring_RespectsDailyUpdateClosedOrAvailableUntil()
    {
        var closedToday = new DailySpecial(Guid.NewGuid(), Guid.NewGuid(), new DateOnly(2026, 11, 28), false, null, null, null, null, null);
        Assert.False(SampleHours.IsOpenDuring(DayOfWeek.Saturday, new TimeOnly(10, 0), new TimeOnly(11, 0), closedToday));

        var earlyClose = new DailySpecial(Guid.NewGuid(), Guid.NewGuid(), new DateOnly(2026, 11, 28), true, null, null, null, null, new TimeOnly(14, 0));
        Assert.True(SampleHours.IsOpenDuring(DayOfWeek.Saturday, new TimeOnly(13, 0), new TimeOnly(14, 0), earlyClose));
        Assert.False(SampleHours.IsOpenDuring(DayOfWeek.Saturday, new TimeOnly(13, 30), new TimeOnly(14, 30), earlyClose));
    }
}
