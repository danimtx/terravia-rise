using System.Text.Json;
using Microsoft.AspNetCore.Mvc;
using Npgsql;
using TerraVia.Domain.Common;

namespace TerraVia.Api.Middleware;

public sealed class ExceptionHandlingMiddleware
{
    private readonly RequestDelegate _next;
    private readonly ILogger<ExceptionHandlingMiddleware> _logger;

    public ExceptionHandlingMiddleware(RequestDelegate next, ILogger<ExceptionHandlingMiddleware> logger)
    {
        _next = next;
        _logger = logger;
    }

    public async Task InvokeAsync(HttpContext context)
    {
        try
        {
            await _next(context);
        }
        catch (DomainException ex)
        {
            await WriteProblemDetailsAsync(context, ex.StatusCode, ex.Code, ex.Title, ex.Message);
        }
        catch (PostgresException pgEx)
        {
            var (status, code, title) = pgEx.SqlState switch
            {
                "23505" => (409, ErrorCodes.CapacityExceeded, "Conflict"),
                "23503" => (404, ErrorCodes.PlaceNotFound, "Related resource not found"),
                "23514" => (400, ErrorCodes.ValidationFailed, "Constraint validation failed"),
                _ => (503, ErrorCodes.DatabaseUnavailable, "Database error")
            };
            _logger.LogWarning(pgEx, "PostgreSQL error {SqlState}", pgEx.SqlState);
            await WriteProblemDetailsAsync(context, status, code, title, pgEx.MessageText);
        }
        catch (NpgsqlException npgEx)
        {
            _logger.LogError(npgEx, "Database connectivity failure.");
            await WriteProblemDetailsAsync(context, 503, ErrorCodes.DatabaseUnavailable, "Database unavailable", "Could not connect to PostgreSQL.");
        }
        catch (JsonException jsonEx)
        {
            await WriteProblemDetailsAsync(context, 400, ErrorCodes.ValidationFailed, "Invalid JSON payload", jsonEx.Message);
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Unhandled exception");
            await WriteProblemDetailsAsync(context, 500, ErrorCodes.InternalError, "Internal server error", "An unexpected error occurred.");
        }
    }

    private static async Task WriteProblemDetailsAsync(
        HttpContext context,
        int statusCode,
        string code,
        string title,
        string detail)
    {
        if (context.Response.HasStarted)
            return;

        context.Response.StatusCode = statusCode;
        context.Response.ContentType = "application/problem+json";

        var problem = new ProblemDetails
        {
            Status = statusCode,
            Title = title,
            Detail = detail,
            Instance = context.Request.Path
        };
        problem.Extensions["code"] = code;
        problem.Extensions["traceId"] = context.TraceIdentifier;

        await context.Response.WriteAsJsonAsync(problem);
    }
}
