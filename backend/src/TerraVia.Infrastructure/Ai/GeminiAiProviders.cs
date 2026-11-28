using System.Diagnostics;
using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Google.GenAI;
using Google.GenAI.Types;
using TerraVia.Application.Common;
using TerraVia.Application.ProducerAssistant;
using TerraVia.Application.Routes;
using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;
using TerraVia.Domain.Routes;

namespace TerraVia.Infrastructure.Ai;

public sealed class GeminiClientFactory
{
    private readonly IOptions<GeminiOptions> _options;

    public GeminiClientFactory(IOptions<GeminiOptions> options)
    {
        _options = options;
    }

    public bool IsConfigured
    {
        get
        {
            var key = _options.Value.ApiKey;
            return !string.IsNullOrWhiteSpace(key) && !key.Contains('<') && !key.Contains('>');
        }
    }

    public Client CreateClient()
    {
        if (!IsConfigured)
            throw new DomainException(503, ErrorCodes.InternalError, "Gemini not configured", "Gemini:ApiKey is not configured.");

        return new Client(apiKey: _options.Value.ApiKey);
    }
}

public sealed class GeminiEmbeddingProvider : IEmbeddingProvider
{
    private readonly GeminiClientFactory _factory;
    private readonly IOptions<GeminiOptions> _options;

    public GeminiEmbeddingProvider(GeminiClientFactory factory, IOptions<GeminiOptions> options)
    {
        _factory = factory;
        _options = options;
    }

    public bool IsConfigured => _factory.IsConfigured;
    public string ModelName => _options.Value.EmbeddingModel;

    public async Task<float[]> EmbedAsync(string text, CancellationToken ct = default)
    {
        var client = _factory.CreateClient();
        var response = await client.Models.EmbedContentAsync(
            model: _options.Value.EmbeddingModel,
            contents: text,
            config: new EmbedContentConfig { OutputDimensionality = 768 },
            cancellationToken: ct);

        var values = response.Embeddings?.FirstOrDefault()?.Values;
        if (values is null || values.Count == 0)
            throw new DomainException(502, ErrorCodes.InternalError, "Embedding failed", "Gemini returned an empty embedding vector.");

        var result = new float[values.Count];
        for (var i = 0; i < values.Count; i++)
            result[i] = (float)values[i];
        return result;
    }
}

public sealed class GeminiItineraryPlanner : IItineraryPlannerAi
{
    private static readonly JsonSerializerOptions JsonOpts = new(JsonSerializerDefaults.Web);

    private readonly GeminiClientFactory _factory;
    private readonly IOptions<GeminiOptions> _options;
    private readonly ILogger<GeminiItineraryPlanner> _logger;

    public GeminiItineraryPlanner(
        GeminiClientFactory factory,
        IOptions<GeminiOptions> options,
        ILogger<GeminiItineraryPlanner> logger)
    {
        _factory = factory;
        _options = options;
        _logger = logger;
    }

    public bool IsConfigured => _factory.IsConfigured;

    public async Task<AiSelectionResult> SelectStopsAsync(
        ValidatedRouteRequest request,
        IReadOnlyList<AiPlannerCandidate> topCandidates,
        CancellationToken ct = default)
    {
        var client = _factory.CreateClient();
        var opts = _options.Value;
        var sw = Stopwatch.StartNew();

        var allowedIds = topCandidates.Select(c => c.Place.Id.ToString()).ToArray();
        var schema = BuildSelectionJsonSchema(allowedIds);

        var prompt = BuildSelectionPrompt(request, topCandidates);
        var config = new GenerateContentConfig
        {
            Temperature = 0.2,
            ThinkingConfig = BuildThinkingConfig(opts.Model),
            ResponseMimeType = "application/json",
            ResponseJsonSchema = schema,
            SystemInstruction = new Content
            {
                Parts =
                [
                    new Part
                    {
                        Text = "You are TerraVia's rural tourism itinerary planner in Bolivia. " +
                               "Select ONLY from the provided placeIds. Never invent places. " +
                               "Check BudgetCentavos carefully: sum(pricePpCentavos * partySize) plus transport must stay within BudgetCentavos. " +
                               "When partySize >= 8 and small wineries/farms have capacity < partySize, pair two nearby wineries/farms of the same zone/category as subgroup 'A' and 'B', followed by a restaurant with subgroup null that fits the full partySize. " +
                               "STRICT HONESTY RULE for summaryEs/summaryEn and assistantMessageEs/assistantMessageEn (1-2 short sentences, max 240 chars): " +
                               "Count the EXACT stops you selected. NEVER say you included 2 wineries or a viewpoint unless those exact stops are in your 'stops' array and fit BudgetCentavos. " +
                               "If the traveler's Intent asked for something (e.g. 2 wineries, a viewpoint/mirador, lodging, etc.) that you could NOT fully satisfy because of BudgetCentavos, schedule, capacity, or missing candidates, apologize politely and state the REAL reason (e.g. 'Por tu presupuesto solo te propongo 1 bodega y 1 mirador...' or 'Lo siento, no hay un mirador al paso disponible, así que te propongo...'). " +
                               "Only celebrate fulfilling the full request when EVERY requested category and quantity is truly present in your selected stops."
                    }
                ]
            }
        };

        var response = await client.Models.GenerateContentAsync(
            model: opts.Model,
            contents: prompt,
            config: config,
            cancellationToken: ct);

        sw.Stop();
        var rawJson = ExtractText(response);
        var parsed = JsonSerializer.Deserialize<AiSelectionJson>(rawJson, JsonOpts)
            ?? throw new InvalidOperationException("Gemini returned empty selection JSON.");

        var stops = new List<AiStopChoice>(parsed.Stops.Count);
        foreach (var s in parsed.Stops)
        {
            if (Guid.TryParse(s.PlaceId, out var pid))
            {
                stops.Add(new AiStopChoice(
                    pid,
                    string.IsNullOrWhiteSpace(s.Subgroup) ? null : s.Subgroup,
                    s.ReasonEs,
                    s.ReasonEn,
                    (IReadOnlyList<string>?)s.MatchedIntentTags ?? Array.Empty<string>()));
            }
        }

        var (promptTokens, outputTokens, costMicros) = ExtractUsage(response, opts);

        return new AiSelectionResult(
            parsed.SummaryEs,
            parsed.SummaryEn,
            stops,
            promptTokens,
            outputTokens,
            costMicros,
            (int)sw.ElapsedMilliseconds,
            opts.Model,
            string.IsNullOrWhiteSpace(parsed.AssistantMessageEs) ? null : parsed.AssistantMessageEs.Trim(),
            string.IsNullOrWhiteSpace(parsed.AssistantMessageEn) ? null : parsed.AssistantMessageEn.Trim());
    }

    public async Task<(string ReasonEs, string ReasonEn)?> GenerateReplanReasonAsync(
        string previousPlaceNameEs,
        string previousPlaceNameEn,
        Place replacementPlace,
        TimeOnly arrivalTime,
        int savedCentavos,
        CancellationToken ct = default)
    {
        if (!IsConfigured)
            return null;

        try
        {
            var client = _factory.CreateClient();
            var schema = new
            {
                type = "object",
                properties = new
                {
                    reasonEs = new { type = "string", maxLength = 180 },
                    reasonEn = new { type = "string", maxLength = 180 }
                },
                required = new[] { "reasonEs", "reasonEn" }
            };

            var prompt = $"Original place '{previousPlaceNameEs}' ({previousPlaceNameEn}) had no capacity. " +
                         $"Replaced with '{replacementPlace.NameEs}' ({replacementPlace.NameEn}) in zone '{replacementPlace.Zone}' at {arrivalTime:HH\\:mm}. " +
                         $"Saved {savedCentavos / 100m:0.##} Bs. Write concise bilingual reasons.";

            var response = await client.Models.GenerateContentAsync(
                model: _options.Value.Model,
                contents: prompt,
                config: new GenerateContentConfig
                {
                    Temperature = 0.2,
                    ThinkingConfig = BuildThinkingConfig(_options.Value.Model),
                    ResponseMimeType = "application/json",
                    ResponseJsonSchema = schema
                },
                cancellationToken: ct);

            var parsed = JsonSerializer.Deserialize<ReplanCopyJson>(ExtractText(response), JsonOpts);
            if (parsed is not null && !string.IsNullOrWhiteSpace(parsed.ReasonEs) && !string.IsNullOrWhiteSpace(parsed.ReasonEn))
                return (parsed.ReasonEs, parsed.ReasonEn);
        }
        catch (Exception ex)
        {
            _logger.LogDebug(ex, "Gemini replan reason generation failed.");
        }

        return null;
    }

    public async Task<RawLlmRouteResponse> GenerateRawLlmRouteAsync(ValidatedRouteRequest request, CancellationToken ct = default)
    {
        var totalSw = Stopwatch.StartNew();
        var client = _factory.CreateClient();
        var opts = _options.Value;

        var schema = new
        {
            type = "object",
            properties = new
            {
                stops = new
                {
                    type = "array",
                    minItems = 1,
                    maxItems = 5,
                    items = new
                    {
                        type = "object",
                        properties = new
                        {
                            order = new { type = "integer" },
                            placeName = new { type = "string" },
                            category = new { type = "string" },
                            assignedPartySize = new { type = "integer" },
                            estimatedPricePerPersonCentavos = new { type = "integer" },
                            arrivalTime = new { type = "string", pattern = "^([01]\\d|2[0-3]):[0-5]\\d$" },
                            departureTime = new { type = "string", pattern = "^([01]\\d|2[0-3]):[0-5]\\d$" },
                            reason = new { type = "string" }
                        },
                        required = new[] { "order", "placeName", "category", "assignedPartySize", "estimatedPricePerPersonCentavos", "arrivalTime", "departureTime", "reason" }
                    }
                },
                estimatedTotalCentavos = new { type = "integer" }
            },
            required = new[] { "stops", "estimatedTotalCentavos" }
        };

        var prompt = $"Plan a rural tourism itinerary in '{request.CityId}', Bolivia on {request.Date:yyyy-MM-dd} " +
                     $"from {request.StartTime:HH\\:mm} to {request.EndTime:HH\\:mm} for {request.PartySize} guests " +
                     $"with mobility '{request.Mobility}' and total budget {request.BudgetCentavos} centavos ({request.BudgetCentavos / 100m:0.##} Bs). " +
                     $"Intent: '{request.Intent ?? "local wineries and traditional food"}'.";

        var llmSw = Stopwatch.StartNew();
        var response = await client.Models.GenerateContentAsync(
            model: opts.Model,
            contents: prompt,
            config: new GenerateContentConfig
            {
                Temperature = 0.4,
                ThinkingConfig = BuildThinkingConfig(opts.Model),
                ResponseMimeType = "application/json",
                ResponseJsonSchema = schema
            },
            cancellationToken: ct);
        llmSw.Stop();

        var raw = JsonSerializer.Deserialize<RawLlmJson>(ExtractText(response), JsonOpts)
            ?? throw new DomainException(502, ErrorCodes.InternalError, "LLM returned empty payload");

        var stops = raw.Stops.Select(s => new RawLlmStopDto(
            s.Order,
            s.PlaceName,
            s.Category,
            s.AssignedPartySize,
            s.EstimatedPricePerPersonCentavos,
            TimeOnly.TryParseExact(s.ArrivalTime, "HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out var arr) ? arr : request.StartTime,
            TimeOnly.TryParseExact(s.DepartureTime, "HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out var dep) ? dep : request.StartTime.AddHours(1),
            s.Reason)).ToList();

        var (promptTokens, outputTokens, costMicros) = ExtractUsage(response, opts);
        totalSw.Stop();

        return new RawLlmRouteResponse(
            request.CityId,
            opts.Model,
            stops,
            raw.EstimatedTotalCentavos,
            new RawLlmMetricsDto(
                (int)totalSw.ElapsedMilliseconds,
                (int)llmSw.ElapsedMilliseconds,
                promptTokens,
                outputTokens,
                costMicros));
    }

    private static string BuildSelectionPrompt(ValidatedRouteRequest request, IReadOnlyList<AiPlannerCandidate> candidates)
    {
        var sb = new StringBuilder();
        var availableCategories = candidates.Select(c => c.Place.Category).Distinct(StringComparer.Ordinal).OrderBy(x => x).ToList();
        sb.AppendLine($"City: {request.CityId} | Date: {request.Date:yyyy-MM-dd} | Window: {request.StartTime:HH\\:mm}-{request.EndTime:HH\\:mm}");
        sb.AppendLine($"PartySize: {request.PartySize} | Mobility: {request.Mobility} | BudgetCentavos: {request.BudgetCentavos} | Language: {request.Language}");
        sb.AppendLine($"Intent: {request.Intent ?? "authentic local experience"}");
        sb.AppendLine($"Available categories in verified candidates: [{string.Join(", ", availableCategories)}]");
        sb.AppendLine("Verified Candidates:");

        foreach (var c in candidates)
        {
            var p = c.Place;
            sb.AppendLine($"- placeId={p.Id} | nameEs={p.NameEs} | category={p.Category} | scale={p.Scale} | zone={p.Zone} | maxCap={p.MaxCapacity} | avail={c.AvailableSpots} | pricePpCentavos={c.EffectivePricePerPersonCentavos} | avgMin={p.AvgVisitMin} | tags=[{string.Join(',', p.Tags)}]");
        }

        return sb.ToString();
    }

    private static object BuildSelectionJsonSchema(string[] allowedIds) => new
    {
        type = "object",
        properties = new
        {
            summaryEs = new { type = "string", maxLength = 240 },
            summaryEn = new { type = "string", maxLength = 240 },
            assistantMessageEs = new { type = "string", maxLength = 260 },
            assistantMessageEn = new { type = "string", maxLength = 260 },
            stops = new
            {
                type = "array",
                minItems = 1,
                maxItems = 5,
                items = new
                {
                    type = "object",
                    properties = new
                    {
                        placeId = new { type = "string", @enum = allowedIds },
                        subgroup = new { type = new[] { "string", "null" }, @enum = new object?[] { "A", "B", null } },
                        reasonEs = new { type = "string", maxLength = 180 },
                        reasonEn = new { type = "string", maxLength = 180 },
                        matchedIntentTags = new { type = "array", items = new { type = "string" } }
                    },
                    required = new[] { "placeId", "subgroup", "reasonEs", "reasonEn", "matchedIntentTags" }
                }
            }
        },
        required = new[] { "summaryEs", "summaryEn", "assistantMessageEs", "assistantMessageEn", "stops" }
    };

    internal static ThinkingConfig? BuildThinkingConfig(string model)
        => model.Contains("2.5", StringComparison.OrdinalIgnoreCase)
            ? new ThinkingConfig { ThinkingBudget = 0 }
            : null;

    private static string ExtractText(GenerateContentResponse response)
        => response.Candidates?.FirstOrDefault()?.Content?.Parts?.FirstOrDefault(p => !string.IsNullOrWhiteSpace(p.Text))?.Text
           ?? throw new InvalidOperationException("Gemini response did not contain text.");

    private static (int PromptTokens, int OutputTokens, int CostMicros) ExtractUsage(GenerateContentResponse response, GeminiOptions opts)
    {
        var prompt = response.UsageMetadata?.PromptTokenCount ?? 0;
        var output = response.UsageMetadata?.CandidatesTokenCount ?? 0;
        var usd = (prompt * opts.PriceInputPerMTokUsd / 1_000_000.0) +
                  (output * opts.PriceOutputPerMTokUsd / 1_000_000.0);
        var micros = (int)Math.Round(usd * 1_000_000.0, MidpointRounding.AwayFromZero);
        return (prompt, output, Math.Max(0, micros));
    }

    private sealed class AiSelectionJson
    {
        public string SummaryEs { get; set; } = string.Empty;
        public string SummaryEn { get; set; } = string.Empty;
        public string? AssistantMessageEs { get; set; }
        public string? AssistantMessageEn { get; set; }
        public List<AiSelectionStopJson> Stops { get; set; } = new();
    }

    private sealed class AiSelectionStopJson
    {
        public string PlaceId { get; set; } = string.Empty;
        public string? Subgroup { get; set; }
        public string ReasonEs { get; set; } = string.Empty;
        public string ReasonEn { get; set; } = string.Empty;
        public List<string>? MatchedIntentTags { get; set; }
    }

    private sealed class ReplanCopyJson
    {
        public string ReasonEs { get; set; } = string.Empty;
        public string ReasonEn { get; set; } = string.Empty;
    }

    private sealed class RawLlmJson
    {
        public List<RawLlmStopJson> Stops { get; set; } = new();
        public int EstimatedTotalCentavos { get; set; }
    }

    private sealed class RawLlmStopJson
    {
        public int Order { get; set; }
        public string PlaceName { get; set; } = string.Empty;
        public string Category { get; set; } = string.Empty;
        public int AssignedPartySize { get; set; }
        public int EstimatedPricePerPersonCentavos { get; set; }
        public string ArrivalTime { get; set; } = "10:00";
        public string DepartureTime { get; set; } = "11:00";
        public string Reason { get; set; } = string.Empty;
    }
}

public sealed class GeminiProducerAssistant : IProducerAssistantAi
{
    private static readonly JsonSerializerOptions JsonOpts = new(JsonSerializerDefaults.Web);

    private readonly GeminiClientFactory _factory;
    private readonly IOptions<GeminiOptions> _options;

    public GeminiProducerAssistant(GeminiClientFactory factory, IOptions<GeminiOptions> options)
    {
        _factory = factory;
        _options = options;
    }

    public bool IsConfigured => _factory.IsConfigured;

    public Task<ProducerAssistantInterpretation> InterpretTextAsync(string text, Place place, DateOnly today, CancellationToken ct = default)
        => InterpretContentAsync(new Content { Parts = [new Part { Text = BuildPrompt(place, text, today) }] }, text, ct);

    public Task<ProducerAssistantInterpretation> InterpretVoiceOggAsync(byte[] oggBytes, Place place, DateOnly today, CancellationToken ct = default)
    {
        var content = new Content
        {
            Parts =
            [
                new Part { Text = BuildPrompt(place, null, today) },
                new Part { InlineData = new Blob { MimeType = "audio/ogg", Data = oggBytes } }
            ]
        };
        return InterpretContentAsync(content, null, ct);
    }

    private async Task<ProducerAssistantInterpretation> InterpretContentAsync(Content content, string? originalText, CancellationToken ct)
    {
        var client = _factory.CreateClient();
        var schema = new
        {
            type = "object",
            properties = new
            {
                intent = new { type = "string", @enum = new[] { "query_agenda", "update_daily_status" } },
                agendaDaysAhead = new { type = "integer", minimum = 1, maximum = 14 },
                targetDateOffsetDays = new { type = "integer", minimum = 0, maximum = 14 },
                isOpenToday = new { type = "boolean" },
                capacityOverride = new { type = new[] { "integer", "null" }, minimum = 1, maximum = 200 },
                specialEs = new { type = new[] { "string", "null" }, maxLength = 140 },
                specialEn = new { type = new[] { "string", "null" }, maxLength = 140 },
                priceCentavos = new { type = new[] { "integer", "null" } },
                availableUntil = new { type = new[] { "string", "null" }, pattern = "^([01]\\d|2[0-3]):[0-5]\\d$" },
                transcript = new { type = "string" }
            },
            required = new[]
            {
                "intent", "agendaDaysAhead", "targetDateOffsetDays", "isOpenToday", "capacityOverride",
                "specialEs", "specialEn", "priceCentavos", "availableUntil", "transcript"
            }
        };

        var response = await client.Models.GenerateContentAsync(
            model: _options.Value.Model,
            contents: content,
            config: new GenerateContentConfig
            {
                Temperature = 0.0,
                ThinkingConfig = GeminiItineraryPlanner.BuildThinkingConfig(_options.Value.Model),
                ResponseMimeType = "application/json",
                ResponseJsonSchema = schema
            },
            cancellationToken: ct);

        var text = response.Candidates?.FirstOrDefault()?.Content?.Parts?.FirstOrDefault(p => !string.IsNullOrWhiteSpace(p.Text))?.Text
                   ?? throw new InvalidOperationException("Gemini producer assistant returned empty text.");

        var parsed = JsonSerializer.Deserialize<ProducerJson>(text, JsonOpts)
            ?? throw new InvalidOperationException("Could not parse Gemini producer assistant JSON.");

        TimeOnly? until = null;
        if (!string.IsNullOrWhiteSpace(parsed.AvailableUntil) &&
            TimeOnly.TryParseExact(parsed.AvailableUntil, "HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out var parsedUntil))
        {
            until = parsedUntil;
        }

        // Deterministic anti-hallucination guard: never allow LLM-invented prices, capacities, or closing times
        var evidenceText = string.IsNullOrWhiteSpace(originalText) ? parsed.Transcript : $"{originalText} {parsed.Transcript}";
        var safePriceCentavos = HasExplicitPriceMention(evidenceText) ? parsed.PriceCentavos : null;
        var safeCapacityOverride = HasExplicitCapacityMention(evidenceText) ? parsed.CapacityOverride : null;
        var safeUntil = HasExplicitTimeMention(evidenceText) ? until : null;

        return new ProducerAssistantInterpretation(
            parsed.Intent,
            Math.Clamp(parsed.AgendaDaysAhead, 1, 14),
            parsed.IsOpenToday,
            safeCapacityOverride,
            parsed.SpecialEs,
            parsed.SpecialEn,
            safePriceCentavos,
            safeUntil,
            parsed.Transcript,
            Math.Clamp(parsed.TargetDateOffsetDays, 0, 14));
    }

    public static bool HasExplicitTimeMention(string text)
    {
        if (string.IsNullOrWhiteSpace(text))
            return false;

        return Regex.IsMatch(text, @"\b\d{1,2}:\d{2}\b") ||
               Regex.IsMatch(text, @"\b\d{1,2}\s*(am|pm|a\.m\.|p\.m\.|hrs?|horas?)\b", RegexOptions.IgnoreCase) ||
               Regex.IsMatch(text, @"\b((hasta|a)\s+las?\s+\d{1,2}|(hasta|a)\s+la\s+una|de\s+la\s+tarde|de\s+la\s+mañana|de\s+la\s+noche|mediod[ií]a|medianoche)\b", RegexOptions.IgnoreCase);
    }

    public static bool HasExplicitPriceMention(string text)
    {
        if (string.IsNullOrWhiteSpace(text))
            return false;

        if (Regex.IsMatch(text, @"\b(gratis|gratuito|gratuita|sin\s+costo|free)\b", RegexOptions.IgnoreCase))
            return true;

        var cleaned = Regex.Replace(text, @"\b\d{1,2}:\d{2}\b", " ");
        cleaned = Regex.Replace(cleaned, @"\b\d{1,2}/\d{1,2}\b", " ");
        cleaned = Regex.Replace(cleaned, @"\b\d+\s*(personas?|pers|pax|cupos?|lugares?|espacios?|asientos?)\b", " ", RegexOptions.IgnoreCase);

        return Regex.IsMatch(cleaned, @"\d") ||
               Regex.IsMatch(cleaned, @"\b(diez|quince|veinte|veinticinco|treinta|cuarenta|cincuenta|sesenta|setenta|ochenta|noventa|cien|ciento)\b", RegexOptions.IgnoreCase);
    }

    public static bool HasExplicitCapacityMention(string text)
    {
        if (string.IsNullOrWhiteSpace(text))
            return false;

        var cleaned = Regex.Replace(text, @"\b\d{1,2}:\d{2}\b", " ");
        cleaned = Regex.Replace(cleaned, @"\b\d{1,2}/\d{1,2}\b", " ");
        return Regex.IsMatch(cleaned, @"\d") ||
               Regex.IsMatch(cleaned, @"\b(personas?|cupos?|pax|aforo|capacidad)\b", RegexOptions.IgnoreCase);
    }

    private static string BuildPrompt(Place place, string? text, DateOnly today)
    {
        var basePrompt = $"You are the assistant for rural host '{place.NameEs}' (base maxCapacity: {place.MaxCapacity}, city: {place.CityId}). " +
                         $"Today's date is {today:yyyy-MM-dd} ({today.DayOfWeek}). " +
                         "Classify whether the host is asking about their reservation schedule ('query_agenda') or updating capacity/menu/status ('update_daily_status'). " +
                         "Set targetDateOffsetDays = 0 if the update applies to today (or no date is mentioned), 1 if it applies to tomorrow ('mañana'), or N (0..14) days from today if they mention another upcoming day (e.g. Sunday/lunes/etc.). " +
                         "STRICT ANTI-HALLUCINATION RULE: NEVER invent, estimate, or use the venue's base price when the host did not explicitly state a price. If the host did NOT mention a price, you MUST return priceCentavos = null. If they did NOT mention a capacity limit, return capacityOverride = null. If they did NOT mention a closing hour, return availableUntil = null. " +
                         "Only when a price in Bolivianos (Bs) IS explicitly stated, convert it into integer centavos (1 Bs = 100 centavos). Translate any special dish/experience into concise Spanish (specialEs) and English (specialEn).";

        return string.IsNullOrWhiteSpace(text)
            ? basePrompt + " Transcribe the attached OGG audio and extract the structured JSON."
            : basePrompt + $"\nHost message: \"{text}\"";
    }

    private sealed class ProducerJson
    {
        public string Intent { get; set; } = "update_daily_status";
        public int AgendaDaysAhead { get; set; } = 2;
        public int TargetDateOffsetDays { get; set; } = 0;
        public bool IsOpenToday { get; set; } = true;
        public int? CapacityOverride { get; set; }
        public string? SpecialEs { get; set; }
        public string? SpecialEn { get; set; }
        public int? PriceCentavos { get; set; }
        public string? AvailableUntil { get; set; }
        public string Transcript { get; set; } = string.Empty;
    }
}
