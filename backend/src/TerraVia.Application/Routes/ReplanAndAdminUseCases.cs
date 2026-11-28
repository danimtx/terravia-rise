using System.Diagnostics;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using TerraVia.Application.Catalog;
using TerraVia.Application.Common;
using TerraVia.Application.Reservations;
using TerraVia.Domain.Common;
using TerraVia.Domain.Routes;

namespace TerraVia.Application.Routes;

public sealed class GetItineraryUseCase
{
    private readonly IItineraryRepository _itineraryRepository;

    public GetItineraryUseCase(IItineraryRepository itineraryRepository)
    {
        _itineraryRepository = itineraryRepository;
    }

    public async Task<ItineraryResponse> ExecuteAsync(Guid itineraryId, CancellationToken ct = default)
    {
        var item = await _itineraryRepository.GetItineraryAsync(itineraryId, ct);
        if (item is null)
            throw new DomainException(404, ErrorCodes.ItineraryNotFound, "Itinerary not found", $"Itinerary '{itineraryId}' was not found.");

        return item.Response;
    }
}

public sealed class ReplanStopUseCase : IReplanStopUseCase
{
    private readonly IItineraryRepository _itineraryRepository;
    private readonly ICatalogRepository _catalogRepository;
    private readonly IItineraryPlannerAi _plannerAi;
    private readonly IReservationService? _reservationService;
    private readonly IOptions<RoutingOptions> _routingOptions;
    private readonly IOptions<RankingOptions> _rankingOptions;
    private readonly ILogger<ReplanStopUseCase> _logger;

    public ReplanStopUseCase(
        IItineraryRepository itineraryRepository,
        ICatalogRepository catalogRepository,
        IItineraryPlannerAi plannerAi,
        IOptions<RoutingOptions> routingOptions,
        IOptions<RankingOptions> rankingOptions,
        ILogger<ReplanStopUseCase> logger,
        IReservationService? reservationService = null)
    {
        _itineraryRepository = itineraryRepository;
        _catalogRepository = catalogRepository;
        _plannerAi = plannerAi;
        _routingOptions = routingOptions;
        _rankingOptions = rankingOptions;
        _logger = logger;
        _reservationService = reservationService;
    }

    public async Task<ReplanStopResponse> ExecuteAsync(
        Guid itineraryId,
        ReplanStopRequest request,
        Guid? clientSessionId,
        CancellationToken ct = default)
    {
        var persisted = await _itineraryRepository.GetItineraryAsync(itineraryId, ct);
        if (persisted is null)
            throw new DomainException(404, ErrorCodes.ItineraryNotFound, "Itinerary not found", $"Itinerary '{itineraryId}' was not found.");

        var city = await _catalogRepository.GetCityByIdAsync(persisted.CityId, ct)
            ?? throw new DomainException(404, ErrorCodes.CityNotFound, "City not found", $"City '{persisted.CityId}' was not found.");

        var cityPlaces = await _catalogRepository.GetActivePlacesAsync(persisted.CityId, ct);
        var lines = await _catalogRepository.GetTransportLinesByCityAsync(persisted.CityId, ct);
        var dailyUpdates = await _catalogRepository.GetDailyUpdatesByCityAndDateAsync(persisted.CityId, persisted.Response.Date, ct);
        var activeReservations = await _catalogRepository.GetActiveReservationsByCityAndDateAsync(persisted.CityId, persisted.Response.Date, ct);
        var previouslyRejected = await _itineraryRepository.GetRejectedPlaceIdsForItineraryAsync(itineraryId, ct);
        var similarIds = await _catalogRepository.GetSimilarPlacesAsync(request.RejectedPlaceId, 15, ct);

        var lineMap = lines.ToDictionary(l => l.Id, StringComparer.Ordinal);
        var dailyMap = dailyUpdates.ToDictionary(d => d.PlaceId);
        var config = _routingOptions.Value.ToDomainConfig(_rankingOptions.Value);

        var mobility = persisted.Request.Mobility;
        var domainItinerary = ItineraryMapper.ToDomain(persisted.Response, mobility);

        var outcome = StopReplanner.Replan(
            domainItinerary,
            city,
            request.RejectedPlaceId,
            request.SubgroupLabel,
            mobility,
            cityPlaces,
            lineMap,
            dailyMap,
            activeReservations,
            previouslyRejected,
            similarIds,
            config);

        var updatedStops = outcome.UpdatedItinerary.Stops.ToList();
        var stopIdx = updatedStops.FindIndex(s => s.PlaceId == outcome.ReplacementPlace.Id);

        if (stopIdx >= 0 && _plannerAi.IsConfigured)
        {
            try
            {
                using var reasonCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
                reasonCts.CancelAfter(TimeSpan.FromMilliseconds(1500));

                var oldStop = domainItinerary.Stops.First(s => s.PlaceId == request.RejectedPlaceId);
                var savedCentavos = Math.Max(0, oldStop.ActivityCostCentavos - updatedStops[stopIdx].ActivityCostCentavos);
                var aiReasons = await _plannerAi.GenerateReplanReasonAsync(
                    outcome.PreviousPlace.NameEs,
                    outcome.PreviousPlace.NameEn,
                    outcome.ReplacementPlace,
                    updatedStops[stopIdx].ArrivalTime,
                    savedCentavos,
                    reasonCts.Token);

                if (aiReasons is not null)
                {
                    updatedStops[stopIdx] = updatedStops[stopIdx] with
                    {
                        ReasonEs = aiReasons.Value.ReasonEs,
                        ReasonEn = aiReasons.Value.ReasonEn
                    };
                }
            }
            catch (Exception ex)
            {
                _logger.LogDebug(ex, "Replan contextual Gemini copy skipped; deterministic copy preserved.");
            }
        }

        var finalDomain = outcome.UpdatedItinerary with { Stops = updatedStops };
        var updatedDto = ItineraryMapper.ToDto(finalDomain, persisted.Response.Metrics);

        var persistedReplanCount = await _itineraryRepository.UpdateItineraryAfterReplanAsync(itineraryId, updatedDto, ct);
        updatedDto = updatedDto with { ReplanCount = persistedReplanCount };

        Guid? newReservationId = null;
        if (request.AutoDispatchNotification && clientSessionId.HasValue && _reservationService is not null && stopIdx >= 0)
        {
            var newStop = updatedDto.Stops[stopIdx];
            var created = await _reservationService.CreateSingleReservationAsync(
                new CreateReservationRequest(
                    newStop.PlaceId,
                    itineraryId,
                    newStop.Order,
                    newStop.SubgroupLabel,
                    updatedDto.Date,
                    newStop.ArrivalTime,
                    newStop.AssignedPartySize,
                    updatedDto.GroupType,
                    updatedDto.OriginRegion,
                    persisted.Request.Language,
                    request.Reason),
                clientSessionId.Value,
                persisted.AuthUserId,
                ct);
            newReservationId = created.ReservationId;
        }

        return new ReplanStopResponse(
            itineraryId,
            persistedReplanCount,
            outcome.StopOrder,
            outcome.SubgroupLabel,
            outcome.PreviousPlace.Id,
            outcome.ReplacementPlace.Id,
            outcome.BannerEs,
            outcome.BannerEn,
            newReservationId,
            updatedDto);
    }
}

public sealed class GenerateRawLlmRouteUseCase
{
    private readonly IItineraryPlannerAi _plannerAi;

    public GenerateRawLlmRouteUseCase(IItineraryPlannerAi plannerAi)
    {
        _plannerAi = plannerAi;
    }

    public Task<RawLlmRouteResponse> ExecuteAsync(RouteRequest rawRequest, CancellationToken ct = default)
    {
        var req = RouteRequestValidator.Validate(rawRequest);
        return _plannerAi.GenerateRawLlmRouteAsync(req, ct);
    }
}

public sealed class RebuildEmbeddingsUseCase
{
    private readonly ICatalogRepository _catalogRepository;
    private readonly IEmbeddingProvider _embeddingProvider;

    public RebuildEmbeddingsUseCase(ICatalogRepository catalogRepository, IEmbeddingProvider embeddingProvider)
    {
        _catalogRepository = catalogRepository;
        _embeddingProvider = embeddingProvider;
    }

    public async Task<RebuildEmbeddingsResponse> ExecuteAsync(CancellationToken ct = default)
    {
        if (!_embeddingProvider.IsConfigured)
            throw new DomainException(503, ErrorCodes.InternalError, "AI not configured", "Gemini:ApiKey is required to rebuild embeddings.");

        var sw = Stopwatch.StartNew();
        var places = await _catalogRepository.GetActivePlacesAsync(null, ct);
        var updated = 0;

        foreach (var place in places)
        {
            var text = $"{place.NameEs} | {place.NameEn} | {place.Category} | {place.Scale} | {place.Zone} | {place.DescriptionEs} | {place.DescriptionEn} | {string.Join(", ", place.Tags)}";
            var vector = await _embeddingProvider.EmbedAsync(text, ct);
            updated += await _catalogRepository.UpdatePlaceEmbeddingAsync(place.Id, vector, _embeddingProvider.ModelName, ct);
        }

        sw.Stop();
        return new RebuildEmbeddingsResponse(
            _embeddingProvider.ModelName,
            768,
            places.Count,
            updated,
            (int)sw.ElapsedMilliseconds);
    }
}
