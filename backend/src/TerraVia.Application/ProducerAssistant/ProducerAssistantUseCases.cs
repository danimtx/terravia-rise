using TerraVia.Application.Catalog;
using TerraVia.Application.Common;
using TerraVia.Domain.Catalog;
using TerraVia.Domain.Reservations;

namespace TerraVia.Application.ProducerAssistant;

public sealed record ProducerAssistantInterpretation(
    string Intent,
    int AgendaDaysAhead,
    bool IsOpenToday,
    int? CapacityOverride,
    string? SpecialEs,
    string? SpecialEn,
    int? PriceCentavos,
    TimeOnly? AvailableUntil,
    string Transcript,
    int TargetDateOffsetDays = 0);

public sealed record ProducerDraftRecord(
    Guid Id,
    Guid PlaceId,
    string CityId,
    DateOnly ValidDate,
    bool IsOpenToday,
    int? CapacityOverride,
    string? SpecialEs,
    string? SpecialEn,
    int? PriceCentavos,
    TimeOnly? AvailableUntil,
    string Source,
    string RawTranscript,
    string Status);

public sealed record ProducerDraftOutcome(
    Guid DraftId,
    string PreviewText,
    bool IsDuplicate,
    bool IsAlreadyPublished);

public interface IProducerRepository
{
    Task<Place?> LinkProducerByCodeAsync(string linkCode, long chatId, CancellationToken ct = default);
    Task<Place?> GetPlaceByTelegramChatIdAsync(long chatId, CancellationToken ct = default);
    Task<IReadOnlyList<ProducerAgendaSlot>> GetProducerAgendaAsync(Guid placeId, DateOnly fromDate, int days, CancellationToken ct = default);
    Task<DailySpecial?> GetTodayDailyUpdateAsync(Guid placeId, DateOnly validDate, CancellationToken ct = default);
    Task<IReadOnlyDictionary<DateOnly, DailySpecial>> GetDailyUpdatesInRangeAsync(Guid placeId, DateOnly fromDate, DateOnly toDate, CancellationToken ct = default);
    Task<ProducerDraftRecord?> FindDuplicateDailyDraftAsync(
        Guid placeId,
        DateOnly validDate,
        string transcript,
        bool checkStructuredFields = false,
        bool isOpenToday = true,
        int? capacityOverride = null,
        string? specialEs = null,
        int? priceCentavos = null,
        TimeOnly? availableUntil = null,
        CancellationToken ct = default);
    Task<Guid> CreateDailyDraftAsync(ProducerDraftRecord draft, CancellationToken ct = default);
    Task<ProducerDraftRecord?> GetDailyDraftAsync(Guid draftId, CancellationToken ct = default);
    Task<bool> PublishDailyDraftAsync(Guid draftId, CancellationToken ct = default);
    Task<bool> DiscardDailyDraftAsync(Guid draftId, CancellationToken ct = default);
    Task ClosePlaceTodayAsync(Guid placeId, string cityId, DateOnly validDate, CancellationToken ct = default);
}

public interface IProducerAssistantAi
{
    bool IsConfigured { get; }
    Task<ProducerAssistantInterpretation> InterpretTextAsync(string text, Place place, DateOnly today, CancellationToken ct = default);
    Task<ProducerAssistantInterpretation> InterpretVoiceOggAsync(byte[] oggBytes, Place place, DateOnly today, CancellationToken ct = default);
}

public sealed class GetProducerAgendaUseCase
{
    private readonly IProducerRepository _producerRepository;
    private readonly ICatalogRepository _catalogRepository;
    private readonly IClock _clock;

    public GetProducerAgendaUseCase(
        IProducerRepository producerRepository,
        ICatalogRepository catalogRepository,
        IClock clock)
    {
        _producerRepository = producerRepository;
        _catalogRepository = catalogRepository;
        _clock = clock;
    }

    public async Task<(Place? Place, string Text)> ExecuteAsync(long chatId, int days, CancellationToken ct = default)
    {
        var place = await _producerRepository.GetPlaceByTelegramChatIdAsync(chatId, ct);
        if (place is null)
            return (null, "⚠️ Tu chat aún no está vinculado a un establecimiento. Envía /start <codigo> primero.");

        var city = await _catalogRepository.GetCityByIdAsync(place.CityId, ct);
        var today = _clock.TodayInTimezone(city?.Timezone ?? "America/La_Paz");
        var clampedDays = Math.Clamp(days, 1, 14);

        var slots = await _producerRepository.GetProducerAgendaAsync(place.Id, today, clampedDays, ct);
        var updates = await _producerRepository.GetDailyUpdatesInRangeAsync(place.Id, today, today.AddDays(clampedDays - 1), ct);

        var text = ProducerAgendaFormatter.FormatAgenda(place, today, clampedDays, slots, updates);
        return (place, text);
    }
}

public sealed class CreateProducerUpdateDraftUseCase
{
    private readonly IProducerRepository _producerRepository;
    private readonly ICatalogRepository _catalogRepository;
    private readonly IClock _clock;

    public CreateProducerUpdateDraftUseCase(
        IProducerRepository producerRepository,
        ICatalogRepository catalogRepository,
        IClock clock)
    {
        _producerRepository = producerRepository;
        _catalogRepository = catalogRepository;
        _clock = clock;
    }

    public async Task<ProducerDraftOutcome> ExecuteAsync(
        Place place,
        ProducerAssistantInterpretation parsed,
        string source,
        CancellationToken ct = default)
    {
        var city = await _catalogRepository.GetCityByIdAsync(place.CityId, ct);
        var today = _clock.TodayInTimezone(city?.Timezone ?? "America/La_Paz");
        var targetDate = today.AddDays(Math.Clamp(parsed.TargetDateOffsetDays, 0, 14));

        var existing = await _producerRepository.FindDuplicateDailyDraftAsync(
            place.Id,
            targetDate,
            parsed.Transcript,
            checkStructuredFields: true,
            parsed.IsOpenToday,
            parsed.CapacityOverride,
            parsed.SpecialEs,
            parsed.PriceCentavos,
            parsed.AvailableUntil,
            ct);

        if (existing is not null)
        {
            if (existing.Status == "published")
            {
                var whenLabel = FormatWhenLabel(existing.ValidDate, today);
                return new ProducerDraftOutcome(
                    existing.Id,
                    $"ℹ️ Ya tienes publicada esa misma novedad para {whenLabel} en {place.NameEs}. No se volvió a duplicar en la base de datos.",
                    IsDuplicate: true,
                    IsAlreadyPublished: true);
            }

            var dupPreview = BuildPreviewText(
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

            return new ProducerDraftOutcome(
                existing.Id,
                dupPreview,
                IsDuplicate: true,
                IsAlreadyPublished: false);
        }

        var draftId = Guid.NewGuid();
        var record = new ProducerDraftRecord(
            draftId,
            place.Id,
            place.CityId,
            targetDate,
            parsed.IsOpenToday,
            parsed.CapacityOverride,
            parsed.SpecialEs,
            parsed.SpecialEn,
            parsed.PriceCentavos,
            parsed.AvailableUntil,
            source,
            parsed.Transcript,
            "draft");

        await _producerRepository.CreateDailyDraftAsync(record, ct);

        var preview = BuildPreviewText(
            place.NameEs,
            targetDate,
            today,
            parsed.IsOpenToday,
            parsed.CapacityOverride,
            parsed.SpecialEs,
            parsed.SpecialEn,
            parsed.PriceCentavos,
            parsed.AvailableUntil,
            parsed.Transcript);

        return new ProducerDraftOutcome(draftId, preview, IsDuplicate: false, IsAlreadyPublished: false);
    }

    public static string FormatWhenLabel(DateOnly targetDate, DateOnly today)
    {
        if (targetDate == today)
            return $"HOY ({targetDate:dd/MM})";

        var es = System.Globalization.CultureInfo.GetCultureInfo("es-BO");
        var dayText = targetDate.ToString("ddd dd/MM", es);
        return $"{char.ToUpper(dayText[0])}{dayText[1..]}";
    }

    public static string BuildPreviewText(
        string placeNameEs,
        DateOnly targetDate,
        DateOnly today,
        bool isOpenToday,
        int? capacityOverride,
        string? specialEs,
        string? specialEn,
        int? priceCentavos,
        TimeOnly? availableUntil,
        string transcript,
        string? header = null)
    {
        var isToday = targetDate == today;
        var whenLabel = FormatWhenLabel(targetDate, today);
        var top = header ?? $"📝 Borrador listo para {placeNameEs} — {whenLabel}:";
        var openText = isOpenToday
            ? (isToday ? "✅ Abierto hoy" : $"✅ Abierto el {targetDate:dd/MM}")
            : (isToday ? "🔒 Cerrado hoy" : $"🔒 Cerrado el {targetDate:dd/MM}");
        var capText = capacityOverride.HasValue
            ? (isToday ? $"\n👥 Aforo hoy: {capacityOverride} personas" : $"\n👥 Aforo ({targetDate:dd/MM}): {capacityOverride} personas")
            : string.Empty;
        var specEs = !string.IsNullOrWhiteSpace(specialEs) ? $"\n🔥 Especial (ES): {specialEs}" : string.Empty;
        var specEn = !string.IsNullOrWhiteSpace(specialEn) ? $"\n🌎 English: {specialEn}" : string.Empty;
        var price = priceCentavos.HasValue ? $"\n💵 Precio: Bs {priceCentavos.Value / 100m:0.##}" : string.Empty;
        var until = availableUntil.HasValue ? $"\n⏰ Disponible hasta: {availableUntil.Value:HH\\:mm}" : string.Empty;
        var publishQuestion = isToday
            ? "¿Publicamos esta actualización en el mapa en vivo?"
            : $"¿Guardamos esta novedad programada para el {whenLabel}?";

        return $"{top}\n{openText}{capText}{specEs}{specEn}{price}{until}\n\n🎙️ \"{transcript}\"\n\n{publishQuestion}";
    }
}

public sealed class PublishProducerUpdateUseCase
{
    private readonly IProducerRepository _producerRepository;
    private readonly ICatalogRepository _catalogRepository;
    private readonly IClock _clock;

    public PublishProducerUpdateUseCase(
        IProducerRepository producerRepository,
        ICatalogRepository catalogRepository,
        IClock clock)
    {
        _producerRepository = producerRepository;
        _catalogRepository = catalogRepository;
        _clock = clock;
    }

    public async Task<string> PublishDraftAsync(Guid draftId, long chatId, CancellationToken ct = default)
    {
        var place = await _producerRepository.GetPlaceByTelegramChatIdAsync(chatId, ct);
        var draft = await _producerRepository.GetDailyDraftAsync(draftId, ct);
        if (place is null || draft is null || draft.PlaceId != place.Id)
            return "⚠️ Borrador no encontrado o no pertenece a tu establecimiento.";

        var published = await _producerRepository.PublishDailyDraftAsync(draftId, ct);
        if (!published)
            return "ℹ️ Este borrador ya había sido procesado.";

        var city = await _catalogRepository.GetCityByIdAsync(place.CityId, ct);
        var today = _clock.TodayInTimezone(city?.Timezone ?? "America/La_Paz");

        return draft.ValidDate == today
            ? $"✅ ¡Publicado en la aplicacion terravia para HOY ({draft.ValidDate:dd/MM})! — {place.NameEs}"
            : $"✅ ¡Programado para el {CreateProducerUpdateDraftUseCase.FormatWhenLabel(draft.ValidDate, today)}! Ese día aparecerá automáticamente como HOY en el mapa. — {place.NameEs}";
    }

    public async Task<string> DiscardDraftAsync(Guid draftId, long chatId, CancellationToken ct = default)
    {
        var place = await _producerRepository.GetPlaceByTelegramChatIdAsync(chatId, ct);
        var draft = await _producerRepository.GetDailyDraftAsync(draftId, ct);
        if (place is null || draft is null || draft.PlaceId != place.Id)
            return "⚠️ Borrador no encontrado.";

        var discarded = await _producerRepository.DiscardDailyDraftAsync(draftId, ct);
        return discarded
            ? "🗑 Borrador descartado. No se hicieron cambios en el mapa."
            : "ℹ️ Este borrador ya había sido procesado.";
    }

    public async Task<string> CloseTodayAsync(long chatId, CancellationToken ct = default)
    {
        var place = await _producerRepository.GetPlaceByTelegramChatIdAsync(chatId, ct);
        if (place is null)
            return "⚠️ Chat no vinculado a ningún establecimiento.";

        var city = await _catalogRepository.GetCityByIdAsync(place.CityId, ct);
        var today = _clock.TodayInTimezone(city?.Timezone ?? "America/La_Paz");
        await _producerRepository.ClosePlaceTodayAsync(place.Id, place.CityId, today, ct);
        return $"🔒 Cupos cerrados por el resto de hoy ({today:dd/MM}) para {place.NameEs}. Ya no recibirás nuevos grupos hoy.";
    }
}
