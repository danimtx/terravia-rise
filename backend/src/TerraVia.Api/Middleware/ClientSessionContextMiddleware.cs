using System.Security.Claims;
using TerraVia.Application.Common;
using TerraVia.Domain.Common;

namespace TerraVia.Api.Middleware;

public sealed class ClientSessionContextMiddleware
{
    private readonly RequestDelegate _next;

    public ClientSessionContextMiddleware(RequestDelegate next)
    {
        _next = next;
    }

    public async Task InvokeAsync(HttpContext context, ClientSessionContext sessionContext)
    {
        if (context.Request.Headers.TryGetValue("X-Client-Session-Id", out var values))
        {
            sessionContext.HasClientSessionHeader = true;
            var raw = values.FirstOrDefault();
            if (Guid.TryParse(raw, out var parsed) && parsed != Guid.Empty)
            {
                sessionContext.ClientSessionId = parsed;
                sessionContext.IsClientSessionValid = true;
            }
        }

        var sub = context.User?.FindFirstValue(ClaimTypes.NameIdentifier)
                  ?? context.User?.FindFirstValue("sub");
        if (Guid.TryParse(sub, out var userId))
            sessionContext.JwtUserId = userId;

        await _next(context);
    }
}

public static class ClientSessionExtensions
{
    public static Guid RequireClientSessionId(this ClientSessionContext ctx)
    {
        if (!ctx.HasClientSessionHeader || !ctx.IsClientSessionValid || !ctx.ClientSessionId.HasValue)
        {
            throw new DomainException(
                400,
                ErrorCodes.ValidationFailed,
                "Missing or invalid X-Client-Session-Id",
                "Header 'X-Client-Session-Id' must be a valid non-empty UUID.");
        }
        return ctx.ClientSessionId.Value;
    }

    public static async Task<Guid?> ResolveAuthUserIdAsync(
        this ClientSessionContext ctx,
        ISupabaseTokenBroker tokenBroker,
        CancellationToken ct)
    {
        if (ctx.JwtUserId.HasValue)
            return ctx.JwtUserId;

        if (!tokenBroker.IsConfigured)
            return null;

        var session = await tokenBroker.GetSessionAsync(ct);
        return session.AuthUserId;
    }
}
