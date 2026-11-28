using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.ModelBinding;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.Extensions.Options;
using Telegram.Bot.Types;
using TerraVia.Api.Middleware;
using TerraVia.Application.Catalog;
using TerraVia.Application.Common;
using TerraVia.Application.Reservations;
using TerraVia.Application.Routes;
using TerraVia.Domain.Common;
using TerraVia.Infrastructure.Telegram;

namespace TerraVia.Api.Controllers;

[ApiController]
[Route("api/v1/itineraries")]
public sealed class ItinerariesController : ControllerBase
{
    private readonly GetItineraryUseCase _getItinerary;
    private readonly GetItineraryReservationsUseCase _getReservations;
    private readonly ConfirmItineraryReservationsUseCase _confirmAll;
    private readonly IReplanStopUseCase _replanStop;
    private readonly ClientSessionContext _sessionContext;
    private readonly ISupabaseTokenBroker _tokenBroker;

    public ItinerariesController(
        GetItineraryUseCase getItinerary,
        GetItineraryReservationsUseCase getReservations,
        ConfirmItineraryReservationsUseCase confirmAll,
        IReplanStopUseCase replanStop,
        ClientSessionContext sessionContext,
        ISupabaseTokenBroker tokenBroker)
    {
        _getItinerary = getItinerary;
        _getReservations = getReservations;
        _confirmAll = confirmAll;
        _replanStop = replanStop;
        _sessionContext = sessionContext;
        _tokenBroker = tokenBroker;
    }

    [HttpGet("{itineraryId:guid}")]
    public async Task<ActionResult<ItineraryResponse>> GetItinerary(Guid itineraryId, CancellationToken ct)
        => Ok(await _getItinerary.ExecuteAsync(itineraryId, ct));

    [HttpGet("{itineraryId:guid}/reservations")]
    public async Task<ActionResult<ItineraryReservationsResponse>> GetItineraryReservations(Guid itineraryId, CancellationToken ct)
    {
        var sessionId = _sessionContext.RequireClientSessionId();
        return Ok(await _getReservations.ExecuteAsync(itineraryId, sessionId, ct));
    }

    [HttpPost("{itineraryId:guid}/confirm-all")]
    [EnableRateLimiting("reservations")]
    public async Task<ActionResult<BatchReservationsResponse>> ConfirmAll(
        Guid itineraryId,
        [FromBody(EmptyBodyBehavior = EmptyBodyBehavior.Allow)] ConfirmAllRequest? request,
        CancellationToken ct)
    {
        var sessionId = _sessionContext.RequireClientSessionId();
        var authUserId = await _sessionContext.ResolveAuthUserIdAsync(_tokenBroker, ct);
        var outcome = await _confirmAll.ExecuteAsync(itineraryId, request, sessionId, authUserId, ct);
        return outcome.CreatedAny ? StatusCode(201, outcome.Response) : Ok(outcome.Response);
    }

    [HttpPost("{itineraryId:guid}/replan-stop")]
    [EnableRateLimiting("routes")]
    public async Task<ActionResult<ReplanStopResponse>> ReplanStop(
        Guid itineraryId,
        [FromBody] ReplanStopRequest request,
        CancellationToken ct)
    {
        var result = await _replanStop.ExecuteAsync(itineraryId, request, _sessionContext.ClientSessionId, ct);
        return Ok(result);
    }
}

[ApiController]
[Route("api/v1/reservations")]
public sealed class ReservationsController : ControllerBase
{
    private readonly CreateReservationUseCase _createReservation;
    private readonly GetReservationStatusUseCase _getReservationStatus;
    private readonly RateReservationUseCase _rateReservation;
    private readonly ClientSessionContext _sessionContext;
    private readonly ISupabaseTokenBroker _tokenBroker;

    public ReservationsController(
        CreateReservationUseCase createReservation,
        GetReservationStatusUseCase getReservationStatus,
        RateReservationUseCase rateReservation,
        ClientSessionContext sessionContext,
        ISupabaseTokenBroker tokenBroker)
    {
        _createReservation = createReservation;
        _getReservationStatus = getReservationStatus;
        _rateReservation = rateReservation;
        _sessionContext = sessionContext;
        _tokenBroker = tokenBroker;
    }

    [HttpPost]
    [EnableRateLimiting("reservations")]
    public async Task<ActionResult<ReservationDto>> Create([FromBody] CreateReservationRequest request, CancellationToken ct)
    {
        var sessionId = _sessionContext.RequireClientSessionId();
        var authUserId = await _sessionContext.ResolveAuthUserIdAsync(_tokenBroker, ct);
        var created = await _createReservation.CreateSingleReservationAsync(request, sessionId, authUserId, ct);
        return StatusCode(201, created);
    }

    [HttpGet("{reservationId:guid}")]
    public async Task<ActionResult<ReservationDto>> GetById(Guid reservationId, CancellationToken ct)
    {
        var sessionId = _sessionContext.RequireClientSessionId();
        return Ok(await _getReservationStatus.ExecuteAsync(reservationId, sessionId, ct));
    }

    [HttpPost("{reservationId:guid}/rating")]
    public async Task<ActionResult<RateReservationResponse>> Rate(
        Guid reservationId,
        [FromBody] RateReservationRequest request,
        CancellationToken ct)
    {
        var sessionId = _sessionContext.RequireClientSessionId();
        var rated = await _rateReservation.ExecuteAsync(reservationId, request, sessionId, ct);
        return StatusCode(201, rated);
    }
}

[ApiController]
[Route("api/v1/webhooks/telegram")]
public sealed class TelegramWebhookController : ControllerBase
{
    private readonly Telegram.Bot.ITelegramBotClient? _botClient;
    private readonly TelegramUpdateHandler _updateHandler;
    private readonly IOptions<TelegramOptions> _options;

    public TelegramWebhookController(
        Telegram.Bot.ITelegramBotClient? botClient,
        TelegramUpdateHandler updateHandler,
        IOptions<TelegramOptions> options)
    {
        _botClient = botClient;
        _updateHandler = updateHandler;
        _options = options;
    }

    [HttpPost]
    public async Task<IActionResult> Receive([FromBody] Update update, CancellationToken ct)
    {
        var expected = _options.Value.WebhookSecret;
        if (!string.IsNullOrWhiteSpace(expected) && !expected.Contains('<'))
        {
            var provided = Request.Headers["X-Telegram-Bot-Api-Secret-Token"].FirstOrDefault();
            if (!SecurityHeaderHelper.ConstantTimeEquals(provided, expected))
                return Unauthorized();
        }

        if (_botClient is not null)
            await _updateHandler.HandleUpdateAsync(_botClient, update, ct);

        return Ok();
    }
}

[ApiController]
[Route("api/v1/admin")]
public sealed class AdminController : ControllerBase
{
    private readonly ResetDemoStateUseCase _resetDemo;
    private readonly RebuildEmbeddingsUseCase _rebuildEmbeddings;
    private readonly SetTransportLineStatusUseCase _setTransportStatus;
    private readonly IOptions<AdminOptions> _adminOptions;

    public AdminController(
        ResetDemoStateUseCase resetDemo,
        RebuildEmbeddingsUseCase rebuildEmbeddings,
        SetTransportLineStatusUseCase setTransportStatus,
        IOptions<AdminOptions> adminOptions)
    {
        _resetDemo = resetDemo;
        _rebuildEmbeddings = rebuildEmbeddings;
        _setTransportStatus = setTransportStatus;
        _adminOptions = adminOptions;
    }

    [HttpPost("demo/reset")]
    public async Task<ActionResult<DemoResetResult>> ResetDemo([FromBody] ResetDemoRequest? request, CancellationToken ct)
    {
        RequireAdminKey();
        return Ok(await _resetDemo.ExecuteAsync(request?.ClearItineraries ?? false, ct));
    }

    [HttpPost("embeddings/rebuild")]
    public async Task<ActionResult<RebuildEmbeddingsResponse>> RebuildEmbeddings(CancellationToken ct)
    {
        RequireAdminKey();
        return Ok(await _rebuildEmbeddings.ExecuteAsync(ct));
    }

    [HttpPost("transport/{lineId}/status")]
    public async Task<ActionResult<UpdateTransportStatusResponse>> UpdateTransportStatus(
        string lineId,
        [FromBody] UpdateTransportStatusRequest request,
        CancellationToken ct)
    {
        RequireAdminKey();
        return Ok(await _setTransportStatus.ExecuteAsync(lineId, request, ct));
    }

    private void RequireAdminKey()
    {
        var provided = Request.Headers["X-Admin-Key"].FirstOrDefault();
        if (!SecurityHeaderHelper.ConstantTimeEquals(provided, _adminOptions.Value.Key))
            throw new DomainException(401, ErrorCodes.AdminKeyInvalid, "Invalid admin key", "Header 'X-Admin-Key' is missing or invalid.");
    }
}
