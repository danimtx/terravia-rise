using TerraVia.Application.Common;

namespace TerraVia.Infrastructure.Time;

public sealed class CityClock : IClock
{
    public DateTimeOffset UtcNow => DateTimeOffset.UtcNow;

    public DateOnly TodayInTimezone(string timezone)
    {
        var local = ConvertToZone(UtcNow, timezone);
        return DateOnly.FromDateTime(local.DateTime);
    }

    public TimeOnly NowInTimezone(string timezone)
    {
        var local = ConvertToZone(UtcNow, timezone);
        return TimeOnly.FromDateTime(local.DateTime);
    }

    private static DateTimeOffset ConvertToZone(DateTimeOffset utc, string timezone)
    {
        if (TimeZoneInfo.TryFindSystemTimeZoneById(timezone, out var tz))
            return TimeZoneInfo.ConvertTime(utc, tz);

        // Windows fallback for America/La_Paz (UTC-4)
        if (string.Equals(timezone, "America/La_Paz", StringComparison.OrdinalIgnoreCase) &&
            TimeZoneInfo.TryFindSystemTimeZoneById("SA Western Standard Time", out var winTz))
        {
            return TimeZoneInfo.ConvertTime(utc, winTz);
        }

        return utc.ToOffset(TimeSpan.FromHours(-4));
    }
}
