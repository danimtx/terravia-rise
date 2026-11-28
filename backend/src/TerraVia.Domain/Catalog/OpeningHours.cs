using System.Globalization;
using System.Text.Json;

namespace TerraVia.Domain.Catalog;

public readonly record struct TimeWindow(TimeOnly Open, TimeOnly Close);

public sealed class OpeningHours
{
    private static readonly string[] DayKeys = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"];
    private static readonly TimeOnly EndOfDayLimit = new(23, 59);

    private readonly IReadOnlyDictionary<string, IReadOnlyList<TimeWindow>> _windows;

    public OpeningHours(IReadOnlyDictionary<string, IReadOnlyList<TimeWindow>> windows)
    {
        _windows = windows;
    }

    public static OpeningHours Empty { get; } = new(new Dictionary<string, IReadOnlyList<TimeWindow>>());

    public static string GetDayKey(DayOfWeek day) => DayKeys[(int)day];

    public bool IsOpenDuring(
        DayOfWeek day,
        TimeOnly arrival,
        TimeOnly departure,
        DailySpecial? dailyUpdate = null)
    {
        if (departure <= arrival || departure > EndOfDayLimit)
            return false;

        if (dailyUpdate is not null)
        {
            if (!dailyUpdate.IsOpenToday)
                return false;

            if (dailyUpdate.AvailableUntil is { } until && departure > until)
                return false;
        }

        var key = GetDayKey(day);
        if (!_windows.TryGetValue(key, out var dayWindows) || dayWindows.Count == 0)
            return false;

        foreach (var w in dayWindows)
        {
            if (w.Open <= arrival && departure <= w.Close)
                return true;
        }

        return false;
    }

    public IReadOnlyDictionary<string, IReadOnlyList<string[]>> ToRawDictionary()
    {
        var result = new Dictionary<string, IReadOnlyList<string[]>>(StringComparer.Ordinal);
        foreach (var key in new[] { "mon", "tue", "wed", "thu", "fri", "sat", "sun" })
        {
            if (_windows.TryGetValue(key, out var list))
            {
                result[key] = list
                    .Select(w => new[]
                    {
                        w.Open.ToString("HH:mm", CultureInfo.InvariantCulture),
                        w.Close.ToString("HH:mm", CultureInfo.InvariantCulture)
                    })
                    .ToList();
            }
            else
            {
                result[key] = Array.Empty<string[]>();
            }
        }
        return result;
    }

    public static OpeningHours FromJson(string? json)
    {
        if (string.IsNullOrWhiteSpace(json))
            return Empty;

        using var doc = JsonDocument.Parse(json);
        if (doc.RootElement.ValueKind != JsonValueKind.Object)
            return Empty;

        var dict = new Dictionary<string, IReadOnlyList<TimeWindow>>(StringComparer.OrdinalIgnoreCase);
        foreach (var prop in doc.RootElement.EnumerateObject())
        {
            if (prop.Value.ValueKind != JsonValueKind.Array)
                continue;

            var list = new List<TimeWindow>();
            foreach (var item in prop.Value.EnumerateArray())
            {
                if (item.ValueKind != JsonValueKind.Array || item.GetArrayLength() < 2)
                    continue;

                var openStr = item[0].GetString();
                var closeStr = item[1].GetString();
                if (TimeOnly.TryParseExact(openStr, "HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out var open) &&
                    TimeOnly.TryParseExact(closeStr, "HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out var close))
                {
                    list.Add(new TimeWindow(open, close));
                }
            }
            dict[prop.Name.ToLowerInvariant()] = list;
        }

        return new OpeningHours(dict);
    }
}
