using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.Extensions.Options;
using TerraVia.Api.Middleware;
using TerraVia.Application.Common;
using TerraVia.Application.Routes;
using TerraVia.Domain.Common;

namespace TerraVia.Api.Controllers;

[ApiController]
[Route("api/v1/routes")]
[EnableRateLimiting("routes")]
public sealed class RoutesController : ControllerBase
{
    private readonly GenerateBaselineRouteUseCase _baseline;
    private readonly GenerateAiRouteUseCase _ai;
    private readonly GenerateRawLlmRouteUseCase _rawLlm;
    private readonly ClientSessionContext _sessionContext;
    private readonly ISupabaseTokenBroker _tokenBroker;
    private readonly IOptions<EvaluationOptions> _evalOptions;

    public RoutesController(
        GenerateBaselineRouteUseCase baseline,
        GenerateAiRouteUseCase ai,
        GenerateRawLlmRouteUseCase rawLlm,
        ClientSessionContext sessionContext,
        ISupabaseTokenBroker tokenBroker,
        IOptions<EvaluationOptions> evalOptions)
    {
        _baseline = baseline;
        _ai = ai;
        _rawLlm = rawLlm;
        _sessionContext = sessionContext;
        _tokenBroker = tokenBroker;
        _evalOptions = evalOptions;
    }

    [HttpPost("generate-baseline")]
    public async Task<ActionResult<ItineraryResponse>> GenerateBaseline([FromBody] RouteRequest request, CancellationToken ct)
    {
        var authUserId = await _sessionContext.ResolveAuthUserIdAsync(_tokenBroker, ct);
        var result = await _baseline.ExecuteAsync(request, _sessionContext.ClientSessionId, authUserId, ct);
        return Ok(result);
    }

    [HttpPost("generate-ai")]
    public async Task<ActionResult<ItineraryResponse>> GenerateAi([FromBody] RouteRequest request, CancellationToken ct)
    {
        var authUserId = await _sessionContext.ResolveAuthUserIdAsync(_tokenBroker, ct);
        var result = await _ai.ExecuteAsync(request, _sessionContext.ClientSessionId, authUserId, ct);
        return Ok(result);
    }

    [HttpPost("generate-llm-only")]
    public async Task<ActionResult<RawLlmRouteResponse>> GenerateLlmOnly([FromBody] RouteRequest request, CancellationToken ct)
    {
        var opts = _evalOptions.Value;
        var evalKey = Request.Headers["X-Eval-Key"].FirstOrDefault();
        if (!opts.Enabled || !SecurityHeaderHelper.ConstantTimeEquals(evalKey, opts.Key))
        {
            throw new DomainException(401, ErrorCodes.EvalKeyInvalid, "Invalid evaluation key", "Header 'X-Eval-Key' is missing or invalid.");
        }

        var result = await _rawLlm.ExecuteAsync(request, ct);
        return Ok(result);
    }
}
