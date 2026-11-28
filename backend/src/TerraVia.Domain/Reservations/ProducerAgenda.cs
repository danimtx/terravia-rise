using System.Globalization;
using System.Text;
using TerraVia.Domain.Catalog;

namespace TerraVia.Domain.Reservations;

public sealed record ProducerAgendaSlot(
    Guid ReservationId,
    DateOnly VisitDate,
    TimeOnly ArrivalTime,
    TimeOnly DepartureTime,
    int PartySize,
    string? SubgroupLabel,
    string GroupType,
    string OriginRegion,
    string TouristLanguage,
    string Status,
    string? Note,
    int EffectiveMaxCapacity,
    int OccupiedInSlot,
    int RemainingInSlot);

public static class ProducerAgendaFormatter
{
    private static readonly CultureInfo EsCulture = CultureInfo.GetCultureInfo("es-BO");

    public static string FormatAgenda(
        Place place,
        DateOnly fromDate,
        int days,
        IReadOnlyList<ProducerAgendaSlot> slots,
        DailySpecial? todayUpdate)
    {
        var map = new Dictionary<DateOnly, DailySpecial>();
        if (todayUpdate is not null)
            map[todayUpdate.ValidDate] = todayUpdate;
        return FormatAgenda(place, fromDate, days, slots, map);
    }

    public static string FormatAgenda(
        Place place,
        DateOnly fromDate,
        int days,
        IReadOnlyList<ProducerAgendaSlot> slots,
        IReadOnlyDictionary<DateOnly, DailySpecial> dailyUpdatesByDate)
    {
        var sb = new StringBuilder();
        dailyUpdatesByDate.TryGetValue(fromDate, out var todayUpdate);
        var effectiveCap = place.EffectiveMaxCapacity(todayUpdate);
        sb.AppendLine($"📅 Agenda — {place.NameEs} (Aforo: {effectiveCap} pax)");
        sb.AppendLine();

        var grouped = slots.GroupBy(s => s.VisitDate).ToDictionary(g => g.Key, g => g.ToList());

        for (var i = 0; i < days; i++)
        {
            var date = fromDate.AddDays(i);
            dailyUpdatesByDate.TryGetValue(date, out var dayUpdate);
            var dayLabel = i == 0 ? "HOY " : i == 1 ? "MAÑANA " : string.Empty;
            var formattedDate = date.ToString("ddd dd/MM", EsCulture);
            sb.AppendLine($"🔹 {dayLabel}{char.ToUpper(formattedDate[0])}{formattedDate[1..]}:");

            if (!grouped.TryGetValue(date, out var daySlots) || daySlots.Count == 0)
            {
                if (dayUpdate is { IsOpenToday: false })
                    sb.AppendLine(i == 0 ? "• 🔒 Cerrado por el resto de hoy." : $"• 🔒 Cerrado el {date:dd/MM}.");
                else
                    sb.AppendLine($"• Sin reservas registradas ({place.EffectiveMaxCapacity(dayUpdate)} cupos libres todo el día).");
            }
            else
            {
                foreach (var s in daySlots)
                {
                    var icon = s.Status == "confirmed" ? "✅" : "⏳";
                    var statusText = s.Status == "confirmed" ? "Confirmada" : "Pendiente";
                    var sub = s.SubgroupLabel is not null ? $"Subgrupo {s.SubgroupLabel} · " : string.Empty;
                    var groupName = FormatGroupType(s.GroupType);
                    var origin = FormatOrigin(s.OriginRegion);
                    sb.AppendLine($"• {s.ArrivalTime:HH\\:mm} – {s.DepartureTime:HH\\:mm} | {icon} {s.PartySize} pers. ({sub}{groupName} · {origin} · {statusText}) — Libres: {s.RemainingInSlot}");
                }
            }

            if (dayUpdate is not null && !string.IsNullOrWhiteSpace(dayUpdate.SpecialEs))
            {
                var price = dayUpdate.PriceCentavos.HasValue ? $" (Bs {dayUpdate.PriceCentavos.Value / 100m:0.##})" : string.Empty;
                var label = i == 0 ? "Especial publicado hoy" : $"Especial programado ({date:dd/MM})";
                sb.AppendLine($"🔥 {label}: {dayUpdate.SpecialEs}{price}");
            }

            sb.AppendLine();
        }

        return sb.ToString().TrimEnd();
    }

    public static string FormatConfirmedDaySummary(
        DateOnly visitDate,
        IReadOnlyList<ProducerAgendaSlot> daySlots)
    {
        var confirmed = daySlots.Where(s => s.Status == "confirmed").ToList();
        var totalPax = confirmed.Sum(s => s.PartySize);
        var next = confirmed.OrderBy(s => s.ArrivalTime).FirstOrDefault();
        var nextText = next is not null ? $" Próxima llegada: {next.ArrivalTime:HH\\:mm}" : string.Empty;
        return $"📌 Tu día {visitDate:dd/MM} ahora: {confirmed.Count} visita(s) confirmada(s) ({totalPax} personas en total).{nextText}";
    }

    private static string FormatGroupType(string groupType) => groupType switch
    {
        "delegation" => "Delegación",
        "operator" => "Operador",
        _ => "Independiente"
    };

    private static string FormatOrigin(string origin) => origin switch
    {
        "santa_cruz" => "Santa Cruz",
        "la_paz" => "La Paz",
        "cochabamba" => "Cochabamba",
        "chuquisaca" => "Chuquisaca",
        "oruro_potosi" => "Oruro/Potosí",
        "beni_pando" => "Beni/Pando",
        "international" => "Exterior",
        _ => "Tarija"
    };
}
