using System.Diagnostics;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TerraVia.Application.Catalog;
using TerraVia.Application.Common;
using TerraVia.Domain.Common;
using TerraVia.Domain.Routes;

namespace TerraVia.Application.Routes;

public sealed class GenerateBaselineRouteUseCase
{
    private readonly ICatalogRepository _catalogRepository;
    private readonly IItineraryRepository _itineraryRepository;
    private readonly IOptions<RoutingOptions> _routingOptions;
    private readonly IOptions<RankingOptions> _rankingOptions;

    public GenerateBaselineRouteUseCase(
        ICatalogRepository catalogRepository,
        IItineraryRepository itineraryRepository,
        IOptions<RoutingOptions> routingOptions,
        IOptions<RankingOptions> rankingOptions)
    {
        _catalogRepository = catalogRepository;
        _itineraryRepository = itineraryRepository;
        _routingOptions = routingOptions;
        _rankingOptions = rankingOptions;
    }

    public async Task<ItineraryResponse> ExecuteAsync(
        RouteRequest rawRequest,
        Guid? clientSessionId,
        Guid? authUserId,
        CancellationToken ct = default)
    {
        var sw = Stopwatch.StartNew();
        var req = RouteRequestValidator.Validate(rawRequest);

        var city = await _catalogRepository.GetCityByIdAsync(req.CityId, ct);
        if (city is null || !city.IsActive)
            throw new DomainException(404, ErrorCodes.CityNotFound, "City not found", $"City '{req.CityId}' does not exist or is inactive.");

        var places = await _catalogRepository.GetActivePlacesAsync(req.CityId, ct);
        var lines = await _catalogRepository.GetTransportLinesByCityAsync(req.CityId, ct);
        var dailyUpdates = await _catalogRepository.GetDailyUpdatesByCityAndDateAsync(req.CityId, req.Date, ct);
        var activeReservations = await _catalogRepository.GetActiveReservationsByCityAndDateAsync(req.CityId, req.Date, ct);

        var lineMap = lines.ToDictionary(l => l.Id, StringComparer.Ordinal);
        var dailyMap = dailyUpdates.ToDictionary(d => d.PlaceId);
        var config = _routingOptions.Value.ToDomainConfig(_rankingOptions.Value);

        var scheduled = ItineraryScheduler.BuildBaselineItinerary(
            city,
            req.Date,
            req.StartTime,
            req.EndTime,
            req.BudgetCentavos,
            req.PartySize,
            req.GroupType,
            req.OriginRegion,
            req.Mobility,
            req.Intent,
            places,
            lineMap,
            dailyMap,
            activeReservations,
            req.ExcludePlaceIds,
            config);

        sw.Stop();
        var metrics = new RouteMetricsDto(
            (int)sw.ElapsedMilliseconds,
            0,
            0,
            0,
            0,
            0,
            null,
            scheduled.CandidatesConsidered,
            scheduled.ValidationRepairs);

        var dto = ItineraryMapper.ToDto(scheduled, metrics);
        await _itineraryRepository.SaveItineraryAsync(clientSessionId, authUserId, rawRequest, dto, ct);
        return dto;
    }
}

public sealed class GenerateAiRouteUseCase
{
    private readonly ICatalogRepository _catalogRepository;
    private readonly IItineraryRepository _itineraryRepository;
    private readonly IEmbeddingProvider _embeddingProvider;
    private readonly IItineraryPlannerAi _plannerAi;
    private readonly IOptions<GeminiOptions> _geminiOptions;
    private readonly IOptions<RoutingOptions> _routingOptions;
    private readonly IOptions<RankingOptions> _rankingOptions;
    private readonly ILogger<GenerateAiRouteUseCase> _logger;

    public GenerateAiRouteUseCase(
        ICatalogRepository catalogRepository,
        IItineraryRepository itineraryRepository,
        IEmbeddingProvider embeddingProvider,
        IItineraryPlannerAi plannerAi,
        IOptions<GeminiOptions> geminiOptions,
        IOptions<RoutingOptions> routingOptions,
        IOptions<RankingOptions> rankingOptions,
        ILogger<GenerateAiRouteUseCase> logger)
    {
        _catalogRepository = catalogRepository;
        _itineraryRepository = itineraryRepository;
        _embeddingProvider = embeddingProvider;
        _plannerAi = plannerAi;
        _geminiOptions = geminiOptions;
        _routingOptions = routingOptions;
        _rankingOptions = rankingOptions;
        _logger = logger;
    }

    public async Task<ItineraryResponse> ExecuteAsync(
        RouteRequest rawRequest,
        Guid? clientSessionId,
        Guid? authUserId,
        CancellationToken ct = default)
    {
        var totalSw = Stopwatch.StartNew();
        var req = RouteRequestValidator.Validate(rawRequest);

        var city = await _catalogRepository.GetCityByIdAsync(req.CityId, ct);
        if (city is null || !city.IsActive)
            throw new DomainException(404, ErrorCodes.CityNotFound, "City not found", $"City '{req.CityId}' does not exist or is inactive.");

        var places = await _catalogRepository.GetActivePlacesAsync(req.CityId, ct);
        var lines = await _catalogRepository.GetTransportLinesByCityAsync(req.CityId, ct);
        var dailyUpdates = await _catalogRepository.GetDailyUpdatesByCityAndDateAsync(req.CityId, req.Date, ct);
        var activeReservations = await _catalogRepository.GetActiveReservationsByCityAndDateAsync(req.CityId, req.Date, ct);

        var lineMap = lines.ToDictionary(l => l.Id, StringComparer.Ordinal);
        var dailyMap = dailyUpdates.ToDictionary(d => d.PlaceId);
        var config = _routingOptions.Value.ToDomainConfig(_rankingOptions.Value);

        var timeoutSec = Math.Max(2, _geminiOptions.Value.TimeoutSeconds);
        using var aiCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
        aiCts.CancelAfter(TimeSpan.FromSeconds(timeoutSec));

        var embeddingLatencyMs = 0;
        var llmLatencyMs = 0;
        var promptTokens = 0;
        var outputTokens = 0;
        var costMicros = 0;
        string? modelUsed = null;
        IReadOnlyDictionary<Guid, double>? semanticScores = null;
        var warnings = new List<string>();

        if (_plannerAi.IsConfigured)
        {
            try
            {
                float[]? queryEmbedding = null;
                if (_embeddingProvider.IsConfigured && !string.IsNullOrWhiteSpace(req.Intent))
                {
                    var embSw = Stopwatch.StartNew();
                    queryEmbedding = await _embeddingProvider.EmbedAsync(req.Intent, aiCts.Token);
                    embSw.Stop();
                    embeddingLatencyMs = (int)embSw.ElapsedMilliseconds;
                }

                var minUnitCapacity = req.PartySize >= 8
                    ? (int)Math.Ceiling(req.PartySize / 2.0)
                    : req.PartySize;

                var maxPpBudget = Math.Max(0, req.BudgetCentavos / Math.Max(1, req.PartySize));
                var hybridMatches = await _catalogRepository.MatchPlacesHybridAsync(
                    req.CityId,
                    queryEmbedding,
                    maxPpBudget,
                    req.Mobility,
                    minUnitCapacity,
                    config.MaxTransitWalkMinutes,
                    28,
                    req.Date,
                    aiCts.Token);

                semanticScores = hybridMatches.ToDictionary(m => m.PlaceId, m => m.SemanticScore);

                // Filter open & capacity-eligible candidates for Top 14 LLM prompt
                var day = req.Date.DayOfWeek;
                var candidatePlaces = hybridMatches
                    .Select(m => places.FirstOrDefault(p => p.Id == m.PlaceId))
                    .Where(p => p is not null && !req.ExcludePlaceIds.Contains(p.Id))
                    .Cast<TerraVia.Domain.Catalog.Place>()
                    .ToList();

                if (candidatePlaces.Count == 0)
                    candidatePlaces = places.Where(p => !req.ExcludePlaceIds.Contains(p.Id)).ToList();

                var ranked = CandidateRanker.Rank(
                    candidatePlaces,
                    city.Center,
                    req.BudgetCentavos,
                    req.PartySize,
                    req.Intent,
                    dailyMap,
                    semanticScores,
                    config);

                var top14 = new List<AiPlannerCandidate>(14);
                foreach (var r in ranked)
                {
                    dailyMap.TryGetValue(r.Place.Id, out var du);
                    if (du is { IsOpenToday: false })
                        continue;

                    if (req.Mobility == "transit" && (r.Place.NearestStop is null || r.Place.NearestStop.WalkMin > config.MaxTransitWalkMinutes))
                        continue;

                    var avail = CapacityChecker.GetAvailableSpots(r.Place, du, req.StartTime, req.EndTime, activeReservations);
                    var needed = req.PartySize >= 8 ? (int)Math.Ceiling(req.PartySize / 2.0) : req.PartySize;
                    if (avail < needed && r.Place.Category != "restaurant")
                        continue;

                    // Ensure at least open on that day
                    if (!r.Place.OpeningHours.IsOpenDuring(day, req.StartTime, req.StartTime.AddMinutes(Math.Min(r.Place.AvgVisitMin, 60)), du) &&
                        !r.Place.OpeningHours.IsOpenDuring(day, req.StartTime.AddMinutes(60), req.StartTime.AddMinutes(120), du))
                    {
                        // Still include if open later in window
                        var openAny = false;
                        for (var m = 0; m <= 240; m += 60)
                        {
                            if (ItineraryScheduler.TryAddMinutesSafe(req.StartTime, m, out var a) &&
                                ItineraryScheduler.TryAddMinutesSafe(a, r.Place.AvgVisitMin, out var d) &&
                                d <= req.EndTime &&
                                r.Place.OpeningHours.IsOpenDuring(day, a, d, du))
                            {
                                openAny = true;
                                break;
                            }
                        }
                        if (!openAny) continue;
                    }

                    top14.Add(new AiPlannerCandidate(
                        r.Place,
                        avail,
                        r.Place.EffectivePricePerPersonCentavos(du),
                        r.TotalScore,
                        r.SemanticScore));

                    if (top14.Count >= 14)
                        break;
                }

                if (top14.Count > 0)
                {
                    var aiSelection = await _plannerAi.SelectStopsAsync(req, top14, aiCts.Token);
                    llmLatencyMs = aiSelection.LlmLatencyMs;
                    promptTokens = aiSelection.PromptTokens;
                    outputTokens = aiSelection.OutputTokens;
                    costMicros = aiSelection.EstimatedCostUsdMicros;
                    modelUsed = aiSelection.Model;

                    var scheduledAi = ItineraryScheduler.ScheduleAndValidateAiSelection(
                        city,
                        req.Date,
                        req.StartTime,
                        req.EndTime,
                        req.BudgetCentavos,
                        req.PartySize,
                        req.GroupType,
                        req.OriginRegion,
                        req.Mobility,
                        req.Intent,
                        aiSelection.Stops,
                        aiSelection.SummaryEs,
                        aiSelection.SummaryEn,
                        places,
                        lineMap,
                        dailyMap,
                        activeReservations,
                        req.ExcludePlaceIds,
                        config,
                        top14.Count,
                        aiSelection.AssistantMessageEs,
                        aiSelection.AssistantMessageEn);

                    totalSw.Stop();
                    var aiMetrics = new RouteMetricsDto(
                        (int)totalSw.ElapsedMilliseconds,
                        llmLatencyMs,
                        embeddingLatencyMs,
                        promptTokens,
                        outputTokens,
                        costMicros,
                        modelUsed,
                        scheduledAi.CandidatesConsidered,
                        scheduledAi.ValidationRepairs);

                    var aiDto = ItineraryMapper.ToDto(scheduledAi, aiMetrics);
                    await _itineraryRepository.SaveItineraryAsync(clientSessionId, authUserId, rawRequest, aiDto, ct);
                    return aiDto;
                }
            }
            catch (OperationCanceledException) when (!ct.IsCancellationRequested)
            {
                _logger.LogWarning("Gemini route generation timed out after {TimeoutSeconds}s; activating baseline fallback.", timeoutSec);
                warnings.Add($"AI planner timed out after {timeoutSec}s; deterministic fallback used.");
            }
            catch (Exception ex) when (ex is not DomainException || ((DomainException)ex).StatusCode != 400)
            {
                _logger.LogWarning(ex, "AI route generation failed; activating baseline fallback.");
                warnings.Add("AI planner unavailable or returned invalid plan; deterministic fallback used.");
            }
        }
        else
        {
            warnings.Add("Gemini API key is not configured; deterministic fallback used.");
        }

        var fallback = ItineraryScheduler.BuildBaselineItinerary(
            city,
            req.Date,
            req.StartTime,
            req.EndTime,
            req.BudgetCentavos,
            req.PartySize,
            req.GroupType,
            req.OriginRegion,
            req.Mobility,
            req.Intent,
            places,
            lineMap,
            dailyMap,
            activeReservations,
            req.ExcludePlaceIds,
            config,
            semanticScores,
            engine: "ai_fallback_baseline",
            initialWarnings: warnings);

        totalSw.Stop();
        var fallbackMetrics = new RouteMetricsDto(
            (int)totalSw.ElapsedMilliseconds,
            llmLatencyMs,
            embeddingLatencyMs,
            promptTokens,
            outputTokens,
            costMicros,
            modelUsed,
            fallback.CandidatesConsidered,
            fallback.ValidationRepairs);

        var fallbackDto = ItineraryMapper.ToDto(fallback, fallbackMetrics);
        await _itineraryRepository.SaveItineraryAsync(clientSessionId, authUserId, rawRequest, fallbackDto, ct);
        return fallbackDto;
    }
}
