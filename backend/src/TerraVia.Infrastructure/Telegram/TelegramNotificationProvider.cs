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
    private readonly IOptions<TelegramOptions> _options;
    private readonly ILogger<TelegramNotificationProvider> _logger;

    public TelegramNotificationProvider(
        ITelegramBotClient? botClient,
        IOptions<TelegramOptions> options,
        ILogger<TelegramNotificationProvider> logger)
    {
        _botClient = botClient;
        _options = options;
        _logger = logger;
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
        var timeoutMinutes = Math.Max(1, _options.Value.PendingReservationTimeoutMinutes);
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
            noteLine +
            $"\n⏱ Tienes {timeoutMinutes} minutos para responder antes de que se cancele automáticamente.";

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

    public async Task NotifyReservationExpiredAsync(
        ExpiredOrCancelledReservationInfo reservation,
        int timeoutMinutes,
        CancellationToken ct = default)
    {
        if (_botClient is null || !reservation.ProducerTelegramChatId.HasValue)
            return;

        var chatId = reservation.ProducerTelegramChatId.Value;
        var subgroupSuffix = string.IsNullOrWhiteSpace(reservation.SubgroupLabel)
            ? string.Empty
            : $" (Subgrupo {reservation.SubgroupLabel})";

        if (reservation.TelegramMessageId.HasValue)
        {
            try
            {
                var editedText =
                    $"⌛ SOLICITUD EXPIRADA — {reservation.PlaceNameEs}\n" +
                    $"📅 {reservation.VisitDate:dd/MM/yyyy} | 🕙 {reservation.ArrivalTime:HH\\:mm} – {reservation.DepartureTime:HH\\:mm}\n" +
                    $"👥 {reservation.PartySize} personas{subgroupSuffix}\n" +
                    $"Pasaron {timeoutMinutes} min sin respuesta; esta solicitud fue cancelada automáticamente.";

                await _botClient.EditMessageText(
                    chatId: chatId,
                    messageId: (int)reservation.TelegramMessageId.Value,
                    text: editedText,
                    replyMarkup: null,
                    cancellationToken: ct);
            }
            catch (Exception ex)
            {
                _logger.LogDebug(ex, "Could not edit original Telegram message {MessageId} for expired reservation {ReservationId}.", reservation.TelegramMessageId, reservation.ReservationId);
            }
        }

        try
        {
            var alertText =
                $"⌛ Solicitud cancelada automáticamente — {reservation.PlaceNameEs}\n" +
                $"Pasaron {timeoutMinutes} minutos sin respuesta para el grupo de {reservation.PartySize} personas{subgroupSuffix} ({reservation.VisitDate:dd/MM/yyyy}, {reservation.ArrivalTime:HH\\:mm}–{reservation.DepartureTime:HH\\:mm}).\n" +
                "Ya liberamos el cupo y avisamos al visitante; ya no necesitas responder a esa solicitud.";

            await _botClient.SendMessage(
                chatId: chatId,
                text: alertText,
                cancellationToken: ct);
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "Failed to send expiration alert on Telegram for reservation {ReservationId}.", reservation.ReservationId);
        }
    }

    public async Task NotifyReservationCancelledByVisitorAsync(
        ExpiredOrCancelledReservationInfo reservation,
        string? reason,
        CancellationToken ct = default)
    {
        if (_botClient is null || !reservation.ProducerTelegramChatId.HasValue)
            return;

        var chatId = reservation.ProducerTelegramChatId.Value;
        var subgroupSuffix = string.IsNullOrWhiteSpace(reservation.SubgroupLabel)
            ? string.Empty
            : $" (Subgrupo {reservation.SubgroupLabel})";
        var reasonText = string.Equals(reason, "expired", StringComparison.OrdinalIgnoreCase) ||
                         string.Equals(reason, "timeout", StringComparison.OrdinalIgnoreCase)
            ? "por falta de respuesta a tiempo"
            : "porque el visitante cambió esta parada de su recorrido";

        if (reservation.TelegramMessageId.HasValue)
        {
            try
            {
                var editedText =
                    $"🚫 SOLICITUD CANCELADA — {reservation.PlaceNameEs}\n" +
                    $"📅 {reservation.VisitDate:dd/MM/yyyy} | 🕙 {reservation.ArrivalTime:HH\\:mm} – {reservation.DepartureTime:HH\\:mm}\n" +
                    $"👥 {reservation.PartySize} personas{subgroupSuffix}\n" +
                    $"Cancelada {reasonText}.";

                await _botClient.EditMessageText(
                    chatId: chatId,
                    messageId: (int)reservation.TelegramMessageId.Value,
                    text: editedText,
                    replyMarkup: null,
                    cancellationToken: ct);
            }
            catch (Exception ex)
            {
                _logger.LogDebug(ex, "Could not edit original Telegram message {MessageId} for cancelled reservation {ReservationId}.", reservation.TelegramMessageId, reservation.ReservationId);
            }
        }

        try
        {
            var alertText =
                $"🚫 Visita cancelada — {reservation.PlaceNameEs}\n" +
                $"La solicitud del grupo de {reservation.PartySize} personas{subgroupSuffix} ({reservation.VisitDate:dd/MM/yyyy}, {reservation.ArrivalTime:HH\\:mm}–{reservation.DepartureTime:HH\\:mm}) fue cancelada {reasonText}.\n" +
                "Tu cupo quedó libre automáticamente; ya no hace falta responder.";

            await _botClient.SendMessage(
                chatId: chatId,
                text: alertText,
                cancellationToken: ct);
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "Failed to send cancellation alert on Telegram for reservation {ReservationId}.", reservation.ReservationId);
        }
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
