using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Telegram.Bot;
using Telegram.Bot.Types;
using Telegram.Bot.Types.ReplyMarkups;
using TerraVia.Application.Catalog;
using TerraVia.Application.Common;
using TerraVia.Application.ProducerAssistant;
using TerraVia.Application.Reservations;

namespace TerraVia.Infrastructure.Telegram;

public sealed class TelegramUpdateHandler
{
    private const int MaxVoiceDurationSeconds = 60;
    private const long MaxVoiceBytes = 2 * 1024 * 1024;

    private readonly IServiceScopeFactory _scopeFactory;
    private readonly ILogger<TelegramUpdateHandler> _logger;

    public TelegramUpdateHandler(
        IServiceScopeFactory scopeFactory,
        ILogger<TelegramUpdateHandler> logger)
    {
        _scopeFactory = scopeFactory;
        _logger = logger;
    }

    public async Task HandleUpdateAsync(ITelegramBotClient bot, Update update, CancellationToken ct)
    {
        try
        {
            if (update.CallbackQuery is { } cb)
            {
                await HandleCallbackQueryAsync(bot, cb, ct);
                return;
            }

            if (update.Message is { } msg)
            {
                await HandleMessageAsync(bot, msg, ct);
            }
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Unhandled error processing Telegram update {UpdateId}", update.Id);
        }
    }

    private async Task HandleCallbackQueryAsync(ITelegramBotClient bot, CallbackQuery cb, CancellationToken ct)
    {
        var data = cb.Data ?? string.Empty;
        var chatId = cb.Message?.Chat.Id ?? cb.From.Id;
        var messageId = cb.Message?.Id;

        using var scope = _scopeFactory.CreateScope();

        if (data.StartsWith("r:", StringComparison.Ordinal))
        {
            var parts = data.Split(':');
            if (parts.Length == 3 && Guid.TryParse(parts[1], out var reservationId) && parts[2] is "c" or "x")
            {
                // Answer callback promptly (< 2s)
                await bot.AnswerCallbackQuery(cb.Id, "Procesando respuesta...", cancellationToken: ct);

                var decisionUseCase = scope.ServiceProvider.GetRequiredService<HandleProducerDecisionUseCase>();
                var outcome = await decisionUseCase.ExecuteAsync(reservationId, parts[2] == "c", chatId, ct);

                if (messageId.HasValue)
                {
                    var agendaKb = new InlineKeyboardMarkup()
                        .AddButton(InlineKeyboardButton.WithCallbackData("📅 Ver mi agenda", "a:today"));

                    await bot.EditMessageText(
                        chatId: chatId,
                        messageId: messageId.Value,
                        text: outcome.UpdatedMessageText,
                        replyMarkup: agendaKb,
                        cancellationToken: ct);
                }
                return;
            }
        }

        if (data.StartsWith("u:", StringComparison.Ordinal))
        {
            var parts = data.Split(':');
            if (parts.Length == 3 && Guid.TryParse(parts[1], out var draftId) && parts[2] is "p" or "d" or "n")
            {
                await bot.AnswerCallbackQuery(cb.Id, "Actualizando...", cancellationToken: ct);
                if (parts[2] == "n")
                {
                    var draftUc = scope.ServiceProvider.GetRequiredService<CreateProducerUpdateDraftUseCase>();
                    var preview = await draftUc.BuildRegularPricePreviewAsync(draftId, chatId, ct);
                    if (preview is null)
                    {
                        if (messageId.HasValue)
                            await bot.EditMessageText(chatId: chatId, messageId: messageId.Value, text: "⚠️ Borrador no encontrado o ya procesado.", cancellationToken: ct);
                        return;
                    }

                    var publishKb = new InlineKeyboardMarkup()
                        .AddButton(InlineKeyboardButton.WithCallbackData("✅ Publicar en el mapa", $"u:{draftId}:p"))
                        .AddButton(InlineKeyboardButton.WithCallbackData("🗑 Descartar", $"u:{draftId}:d"));

                    if (messageId.HasValue)
                        await bot.EditMessageText(chatId: chatId, messageId: messageId.Value, text: preview, replyMarkup: publishKb, cancellationToken: ct);
                    else
                        await bot.SendMessage(chatId: chatId, text: preview, replyMarkup: publishKb, cancellationToken: ct);
                    return;
                }

                var publishUc = scope.ServiceProvider.GetRequiredService<PublishProducerUpdateUseCase>();
                var msgText = parts[2] == "p"
                    ? await publishUc.PublishDraftAsync(draftId, chatId, ct)
                    : await publishUc.DiscardDraftAsync(draftId, chatId, ct);

                if (messageId.HasValue)
                {
                    await bot.EditMessageText(chatId: chatId, messageId: messageId.Value, text: msgText, cancellationToken: ct);
                }
                else
                {
                    await bot.SendMessage(chatId: chatId, text: msgText, cancellationToken: ct);
                }
                return;
            }
        }

        if (data is "a:today" or "a:week")
        {
            await bot.AnswerCallbackQuery(cb.Id, "Consultando agenda...", cancellationToken: ct);
            var days = data == "a:week" ? 7 : 2;
            await SendAgendaAsync(bot, scope.ServiceProvider, chatId, days, ct);
            return;
        }

        if (data == "a:close_today")
        {
            await bot.AnswerCallbackQuery(cb.Id, cancellationToken: ct);
            var confirmKb = new InlineKeyboardMarkup()
                .AddButton(InlineKeyboardButton.WithCallbackData("✅ Sí, cerrar hoy", "a:close_confirm"))
                .AddButton(InlineKeyboardButton.WithCallbackData("↩ Cancelar", "a:close_cancel"));

            await bot.SendMessage(
                chatId: chatId,
                text: "⚠️ ¿Confirmas cerrar todos tus cupos por el resto del día de hoy?",
                replyMarkup: confirmKb,
                cancellationToken: ct);
            return;
        }

        if (data == "a:close_confirm")
        {
            await bot.AnswerCallbackQuery(cb.Id, "Cerrando cupos...", cancellationToken: ct);
            var publishUc = scope.ServiceProvider.GetRequiredService<PublishProducerUpdateUseCase>();
            var msgText = await publishUc.CloseTodayAsync(chatId, ct);
            if (messageId.HasValue)
                await bot.EditMessageText(chatId: chatId, messageId: messageId.Value, text: msgText, cancellationToken: ct);
            else
                await bot.SendMessage(chatId: chatId, text: msgText, cancellationToken: ct);
            return;
        }

        if (data == "a:close_cancel")
        {
            await bot.AnswerCallbackQuery(cb.Id, "Cancelado", cancellationToken: ct);
            if (messageId.HasValue)
                await bot.EditMessageText(chatId: chatId, messageId: messageId.Value, text: "↩ Operación cancelada. Tus cupos siguen abiertos.", cancellationToken: ct);
            return;
        }

        await bot.AnswerCallbackQuery(cb.Id, cancellationToken: ct);
    }

    private async Task HandleMessageAsync(ITelegramBotClient bot, Message msg, CancellationToken ct)
    {
        var chatId = msg.Chat.Id;
        using var scope = _scopeFactory.CreateScope();
        var producerRepo = scope.ServiceProvider.GetRequiredService<IProducerRepository>();

        if (!string.IsNullOrWhiteSpace(msg.Text))
        {
            var text = msg.Text.Trim();

            if (text.StartsWith("/start", StringComparison.OrdinalIgnoreCase))
            {
                var parts = text.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
                if (parts.Length < 2)
                {
                    await bot.SendMessage(
                        chatId: chatId,
                        text: "👋 ¡Hola! Para vincular tu establecimiento envía /start TJA-BENIGNO-01 (sin comillas ni <>).",
                        cancellationToken: ct);
                    return;
                }

                var rawCode = parts[1].Trim().Trim('<', '>', '`', '"', '\'', '.', ',');
                var linkedPlace = await producerRepo.LinkProducerByCodeAsync(rawCode, chatId, ct);
                if (linkedPlace is null)
                {
                    await bot.SendMessage(
                        chatId: chatId,
                        text: $"⚠️ No encontramos ningún establecimiento con el código '{rawCode}'. Prueba por ejemplo: /start TJA-BENIGNO-01",
                        cancellationToken: ct);
                    return;
                }

                var welcomeKb = new InlineKeyboardMarkup()
                    .AddButton(InlineKeyboardButton.WithCallbackData("📅 Ver mi agenda de hoy", "a:today"))
                    .AddButton(InlineKeyboardButton.WithCallbackData("📆 Próximos 7 días", "a:week"));

                await bot.SendMessage(
                    chatId: chatId,
                    text: $"✅ ¡Vinculado correctamente a {linkedPlace.NameEs}!\n\nAquí recibirás solicitudes de reserva con 1 toque, podrás consultar tu agenda o enviar una nota de voz de 10s para anunciar tu plato/vino del día o cambiar tu cupo de hoy.",
                    replyMarkup: welcomeKb,
                    cancellationToken: ct);
                return;
            }

            if (text.StartsWith("/agenda", StringComparison.OrdinalIgnoreCase))
            {
                await SendAgendaAsync(bot, scope.ServiceProvider, chatId, 2, ct);
                return;
            }

            if (text.StartsWith("/semana", StringComparison.OrdinalIgnoreCase))
            {
                await SendAgendaAsync(bot, scope.ServiceProvider, chatId, 7, ct);
                return;
            }

            var linked = await producerRepo.GetPlaceByTelegramChatIdAsync(chatId, ct);
            if (linked is null)
            {
                await bot.SendMessage(
                    chatId: chatId,
                    text: "⚠️ Primero vincula tu establecimiento enviando `/start CODIGO`.",
                    cancellationToken: ct);
                return;
            }

            var ai = scope.ServiceProvider.GetRequiredService<IProducerAssistantAi>();
            if (!ai.IsConfigured)
            {
                await bot.SendMessage(
                    chatId: chatId,
                    text: "ℹ️ El asistente de texto/voz requiere configurar `Gemini:ApiKey`. Puedes usar /agenda o /semana.",
                    cancellationToken: ct);
                return;
            }

            try
            {
                var draftUc = scope.ServiceProvider.GetRequiredService<CreateProducerUpdateDraftUseCase>();
                var priceCompletion = await draftUc.TryCompletePendingPriceAsync(linked, text, ct);
                if (priceCompletion is not null)
                {
                    await SendDraftOutcomeReplyAsync(bot, chatId, priceCompletion, ct);
                    return;
                }

                var clock = scope.ServiceProvider.GetRequiredService<IClock>();
                var catalogRepo = scope.ServiceProvider.GetRequiredService<ICatalogRepository>();
                var city = await catalogRepo.GetCityByIdAsync(linked.CityId, ct);
                var today = clock.TodayInTimezone(city?.Timezone ?? "America/La_Paz");

                var existing = await producerRepo.FindDuplicateDailyDraftAsync(linked.Id, today, text, checkStructuredFields: false, ct: ct);
                if (existing is not null)
                {
                    await SendDuplicateDraftReplyAsync(bot, chatId, linked, today, existing, ct);
                    return;
                }

                var parsed = await ai.InterpretTextAsync(text, linked, today, ct);
                await RouteAssistantInterpretationAsync(bot, scope.ServiceProvider, chatId, linked, parsed, "telegram_text", ct);
            }
            catch (Exception ex)
            {
                _logger.LogWarning(ex, "Producer assistant failed for text message from chat {ChatId}", chatId);
                await bot.SendMessage(
                    chatId: chatId,
                    text: "⚠️ No pude procesar tu mensaje en este momento. Intenta de nuevo en unos segundos o usa /agenda.",
                    cancellationToken: ct);
            }
            return;
        }

        if (msg.Voice is { } voice)
        {
            var linked = await producerRepo.GetPlaceByTelegramChatIdAsync(chatId, ct);
            if (linked is null)
            {
                await bot.SendMessage(
                    chatId: chatId,
                    text: "⚠️ Primero vincula tu establecimiento enviando `/start CODIGO`.",
                    cancellationToken: ct);
                return;
            }

            if (voice.Duration > MaxVoiceDurationSeconds || (voice.FileSize.HasValue && voice.FileSize.Value > MaxVoiceBytes))
            {
                await bot.SendMessage(
                    chatId: chatId,
                    text: "⚠️ La nota de voz es muy larga (máximo 60 segundos / 2 MB). Intenta con un audio más corto.",
                    cancellationToken: ct);
                return;
            }

            var ai = scope.ServiceProvider.GetRequiredService<IProducerAssistantAi>();
            if (!ai.IsConfigured)
            {
                await bot.SendMessage(
                    chatId: chatId,
                    text: "ℹ️ El asistente de voz requiere configurar `Gemini:ApiKey`.",
                    cancellationToken: ct);
                return;
            }

            try
            {
                var clock = scope.ServiceProvider.GetRequiredService<IClock>();
                var catalogRepo = scope.ServiceProvider.GetRequiredService<ICatalogRepository>();
                var city = await catalogRepo.GetCityByIdAsync(linked.CityId, ct);
                var today = clock.TodayInTimezone(city?.Timezone ?? "America/La_Paz");

                using var ms = new MemoryStream();
                await bot.GetInfoAndDownloadFile(voice.FileId, ms, ct);
                ms.Position = 0;

                var parsed = await ai.InterpretVoiceOggAsync(ms.ToArray(), linked, today, ct);
                await RouteAssistantInterpretationAsync(bot, scope.ServiceProvider, chatId, linked, parsed, "telegram_voice", ct);
            }
            catch (Exception ex)
            {
                _logger.LogWarning(ex, "Producer assistant failed for voice message from chat {ChatId}", chatId);
                await bot.SendMessage(
                    chatId: chatId,
                    text: "⚠️ No pude procesar tu nota de voz en este momento. Intenta de nuevo en unos segundos o envíalo como texto.",
                    cancellationToken: ct);
            }
        }
    }

    private static async Task RouteAssistantInterpretationAsync(
        ITelegramBotClient bot,
        IServiceProvider sp,
        long chatId,
        Domain.Catalog.Place place,
        ProducerAssistantInterpretation parsed,
        string source,
        CancellationToken ct)
    {
        if (parsed.Intent == "query_agenda")
        {
            await SendAgendaAsync(bot, sp, chatId, parsed.AgendaDaysAhead, ct);
            return;
        }

        var draftUc = sp.GetRequiredService<CreateProducerUpdateDraftUseCase>();
        var outcome = await draftUc.ExecuteAsync(place, parsed, source, ct);
        await SendDraftOutcomeReplyAsync(bot, chatId, outcome, ct);
    }

    private static async Task SendDraftOutcomeReplyAsync(
        ITelegramBotClient bot,
        long chatId,
        ProducerDraftOutcome outcome,
        CancellationToken ct)
    {
        if (outcome.IsNoOp || outcome.IsAlreadyPublished)
        {
            await bot.SendMessage(chatId: chatId, text: outcome.PreviewText, cancellationToken: ct);
            return;
        }

        if (outcome.NeedsPriceClarification)
        {
            var askKb = new InlineKeyboardMarkup()
                .AddButton(InlineKeyboardButton.WithCallbackData("💵 Usar tarifa normal", $"u:{outcome.DraftId}:n"))
                .AddButton(InlineKeyboardButton.WithCallbackData("🗑 Descartar", $"u:{outcome.DraftId}:d"));

            await bot.SendMessage(chatId: chatId, text: outcome.PreviewText, replyMarkup: askKb, cancellationToken: ct);
            return;
        }

        var kb = new InlineKeyboardMarkup()
            .AddButton(InlineKeyboardButton.WithCallbackData("✅ Publicar en el mapa", $"u:{outcome.DraftId}:p"))
            .AddButton(InlineKeyboardButton.WithCallbackData("🗑 Descartar", $"u:{outcome.DraftId}:d"));

        await bot.SendMessage(chatId: chatId, text: outcome.PreviewText, replyMarkup: kb, cancellationToken: ct);
    }

    private static async Task SendDuplicateDraftReplyAsync(
        ITelegramBotClient bot,
        long chatId,
        Domain.Catalog.Place place,
        DateOnly today,
        ProducerDraftRecord existing,
        CancellationToken ct)
    {
        if (existing.Status == "published")
        {
            var whenLabel = CreateProducerUpdateDraftUseCase.FormatWhenLabel(existing.ValidDate, today);
            await bot.SendMessage(
                chatId: chatId,
                text: $"ℹ️ Ya tienes publicada esa misma novedad para {whenLabel} en {place.NameEs}. No se volvió a duplicar en la base de datos.",
                cancellationToken: ct);
            return;
        }

        if (!existing.PriceCentavos.HasValue && !string.IsNullOrWhiteSpace(existing.SpecialEs))
        {
            var missingMsg = CreateProducerUpdateDraftUseCase.BuildMissingPricePrompt(
                place.NameEs, existing.ValidDate, today, existing.SpecialEs);
            await SendDraftOutcomeReplyAsync(
                bot, chatId, new ProducerDraftOutcome(existing.Id, missingMsg, true, false, true), ct);
            return;
        }

        var preview = CreateProducerUpdateDraftUseCase.BuildPreviewText(
            place.NameEs,
            existing.ValidDate,
            today,
            existing.IsOpenToday,
            existing.CapacityOverride,
            existing.SpecialEs,
            existing.SpecialEn,
            existing.PriceCentavos,
            existing.AvailableUntil,
            existing.RawTranscript,
            "ℹ️ Ya tienes este borrador pendiente (no se creó un duplicado):");

        await SendDraftOutcomeReplyAsync(
            bot, chatId, new ProducerDraftOutcome(existing.Id, preview, true, false, false), ct);
    }

    private static async Task SendAgendaAsync(
        ITelegramBotClient bot,
        IServiceProvider sp,
        long chatId,
        int days,
        CancellationToken ct)
    {
        var agendaUc = sp.GetRequiredService<GetProducerAgendaUseCase>();
        var (place, text) = await agendaUc.ExecuteAsync(chatId, days, ct);

        InlineKeyboardMarkup? kb = place is null
            ? null
            : new InlineKeyboardMarkup()
                .AddButton(InlineKeyboardButton.WithCallbackData("🔒 Cerrar cupos por el resto de hoy", "a:close_today"))
                .AddNewRow()
                .AddButton(InlineKeyboardButton.WithCallbackData("📆 Próximos 7 días", "a:week"));

        await bot.SendMessage(chatId: chatId, text: text, replyMarkup: kb, cancellationToken: ct);
    }
}
