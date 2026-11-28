using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Telegram.Bot;
using Telegram.Bot.Types.ReplyMarkups;
using TerraVia.Application.Common;
using TerraVia.Application.Reservations;
using TerraVia.Domain.Catalog;
using TerraVia.Domain.Reservations;

namespace TerraVia.Infrastructure.Telegram;

public sealed class TelegramNotificationProvider : INotificationProvider
{
    private readonly ITelegramBotClient? _botClient;
    private readonly ILogger<TelegramNotificationProvider> _logger;

    public TelegramNotificationProvider(
        ITelegramBotClient? botClient,
        IOptions<TelegramOptions> options,
        ILogger<TelegramNotificationProvider> logger)
    {
        _botClient = botClient;
        _logger = logger;
        _ = options;
    }

    public async Task<long?> SendReservationRequestAsync(
        long chatId,
        Reservation reservation,
        Place place,
        int effectiveMaxCapacity,
        int occupiedIfAccepted,
        CancellationToken ct = default)
    {
        if (_botClient is null)
        {
            _logger.LogInformation("Telegram bot token not configured; skipping SendReservationRequest for reservation {ReservationId}.", reservation.Id);
            return null;
        }

        var remainingAfter = Math.Max(0, effectiveMaxCapacity - occupiedIfAccepted);
        var subText = reservation.SubgroupLabel is not null
            ? $" (Subgrupo {reservation.SubgroupLabel} — {FormatGroupType(reservation.GroupType)} desde {FormatOrigin(reservation.OriginRegion)})"
            : $" ({FormatGroupType(reservation.GroupType)} desde {FormatOrigin(reservation.OriginRegion)})";
        var langText = reservation.TouristLanguage == "en" ? "Inglés" : "Español";
        var noteLine = !string.IsNullOrWhiteSpace(reservation.Note) ? $"\n📝 Nota: {reservation.Note}" : string.Empty;

        var text =
            $"🍇 Nueva solicitud de visita — {place.NameEs}\n" +
            $"📅 Fecha: {reservation.VisitDate:ddd dd/MM/yyyy} | 🕙 Horario: {reservation.ArrivalTime:HH\\:mm} – {reservation.DepartureTime:HH\\:mm}\n" +
            $"👥 Grupo: {reservation.PartySize} personas{subText}\n" +
            $"🗣 Idioma: {langText}\n" +
            $"📊 Tu cupo en esa hora si aceptas: {occupiedIfAccepted} / {effectiveMaxCapacity} ocupados (quedan {remainingAfter} libres)" +
            noteLine;

        // Callback payloads strictly <= 40 bytes (well under Telegram 64-byte limit)
        var confirmData = $"r:{reservation.Id}:c";
        var rejectData = $"r:{reservation.Id}:x";
        var agendaData = "a:today";

        var keyboard = new InlineKeyboardMarkup()
            .AddButton(InlineKeyboardButton.WithCallbackData("✅ Confirmar llegada", confirmData))
            .AddButton(InlineKeyboardButton.WithCallbackData("❌ Sin cupo / No puedo", rejectData))
            .AddNewRow()
            .AddButton(InlineKeyboardButton.WithCallbackData("📅 Ver mi agenda", agendaData));

        var sent = await _botClient.SendMessage(
            chatId: chatId,
            text: text,
            replyMarkup: keyboard,
            cancellationToken: ct);

        return sent.Id;
    }

    private static string FormatGroupType(string groupType) => groupType switch
    {
        "delegation" => "Delegación",
        "operator" => "Operador",
        _ => "Visitante"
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
