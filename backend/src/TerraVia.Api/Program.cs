using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.OpenApi.Models;
using TerraVia.Api.Controllers;
using TerraVia.Api.Middleware;
using TerraVia.Application.Common;
using TerraVia.Infrastructure;
using TerraVia.Infrastructure.Persistence;

LoadDotEnv();

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddInfrastructureCore(builder.Configuration);
builder.Services.AddRoutingModule();
builder.Services.AddTelegramModule();

builder.Services.AddScoped<ClientSessionContext>();

builder.Services
    .AddControllers()
    .AddJsonOptions(opts =>
    {
        opts.JsonSerializerOptions.PropertyNamingPolicy = System.Text.Json.JsonNamingPolicy.CamelCase;
        opts.JsonSerializerOptions.Converters.Add(new TimeOnlyJsonConverter());
        opts.JsonSerializerOptions.Converters.Add(new DateOnlyJsonConverter());
    });

builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen(c =>
{
    c.SwaggerDoc("v1", new OpenApiInfo
    {
        Title = "TerraVia Backend API",
        Version = "v1",
        Description = "ASP.NET Core (.NET 10) orchestrator for TerraVia P5 & P4"
    });
});

var supabaseUrl = builder.Configuration["Supabase:Url"];
if (!string.IsNullOrWhiteSpace(supabaseUrl) &&
    !supabaseUrl.Contains('<') &&
    Uri.TryCreate(supabaseUrl, UriKind.Absolute, out _))
{
    builder.Services
        .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
        .AddJwtBearer(options =>
        {
            options.MetadataAddress = $"{supabaseUrl.TrimEnd('/')}/auth/v1/.well-known/openid-configuration";
            options.TokenValidationParameters.ValidateAudience = true;
            options.TokenValidationParameters.ValidAudience = "authenticated";
        });
}
else
{
    builder.Services.AddAuthentication();
}

builder.Services.AddAuthorization();

var corsOrigins = builder.Configuration["Cors:AllowedOrigins"] ?? "*";
builder.Services.AddCors(options =>
{
    options.AddDefaultPolicy(policy =>
    {
        if (corsOrigins.Trim() == "*")
        {
            policy.AllowAnyOrigin().AllowAnyHeader().AllowAnyMethod();
        }
        else
        {
            var origins = corsOrigins.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
            policy.WithOrigins(origins).AllowAnyHeader().AllowAnyMethod();
        }
    });
});

var adminKey = builder.Configuration["Admin:Key"];
var evalKey = builder.Configuration["Evaluation:Key"];

builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = 429;
    options.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(httpContext =>
    {
        if (IsInternalExempt(httpContext, adminKey, evalKey))
            return RateLimitPartition.GetNoLimiter("internal");

        var ip = httpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown";
        return RateLimitPartition.GetFixedWindowLimiter($"reads:{ip}", _ => new FixedWindowRateLimiterOptions
        {
            PermitLimit = 120,
            Window = TimeSpan.FromMinutes(1),
            QueueLimit = 0
        });
    });

    options.AddPolicy("routes", httpContext =>
    {
        if (IsInternalExempt(httpContext, adminKey, evalKey))
            return RateLimitPartition.GetNoLimiter("internal");

        var ip = httpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown";
        return RateLimitPartition.GetFixedWindowLimiter($"routes:{ip}", _ => new FixedWindowRateLimiterOptions
        {
            PermitLimit = 30,
            Window = TimeSpan.FromMinutes(1),
            QueueLimit = 0
        });
    });

    options.AddPolicy("reservations", httpContext =>
    {
        if (IsInternalExempt(httpContext, adminKey, evalKey))
            return RateLimitPartition.GetNoLimiter("internal");

        var ip = httpContext.Connection.RemoteIpAddress?.ToString() ?? "unknown";
        return RateLimitPartition.GetFixedWindowLimiter($"reservations:{ip}", _ => new FixedWindowRateLimiterOptions
        {
            PermitLimit = 20,
            Window = TimeSpan.FromMinutes(1),
            QueueLimit = 0
        });
    });
});

var app = builder.Build();

app.UseMiddleware<ExceptionHandlingMiddleware>();
app.UseSwagger();
app.UseSwaggerUI();
app.UseCors();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();
app.UseMiddleware<ClientSessionContextMiddleware>();
app.MapControllers();

app.Run();

static bool IsInternalExempt(HttpContext ctx, string? adminKey, string? evalKey)
{
    var providedAdmin = ctx.Request.Headers["X-Admin-Key"].FirstOrDefault();
    if (SecurityHeaderHelper.ConstantTimeEquals(providedAdmin, adminKey))
        return true;

    var providedEval = ctx.Request.Headers["X-Eval-Key"].FirstOrDefault();
    return SecurityHeaderHelper.ConstantTimeEquals(providedEval, evalKey);
}

static void LoadDotEnv()
{
    var candidates = new[]
    {
        Path.Combine(Directory.GetCurrentDirectory(), ".env"),
        Path.Combine(Directory.GetCurrentDirectory(), "backend", ".env"),
        Path.Combine(Directory.GetCurrentDirectory(), "..", "..", ".env")
    };

    var envFile = candidates.FirstOrDefault(File.Exists);
    if (envFile is null)
        return;

    foreach (var rawLine in File.ReadAllLines(envFile))
    {
        var line = rawLine.Trim();
        if (line.Length == 0 || line.StartsWith('#'))
            continue;

        var eqIdx = line.IndexOf('=');
        if (eqIdx <= 0)
            continue;

        var key = line[..eqIdx].Trim();
        var value = line[(eqIdx + 1)..].Trim();

        // Strip inline comments outside quotes, then outer quotes
        if (value.StartsWith('"'))
        {
            var endQuote = value.IndexOf('"', 1);
            if (endQuote > 0)
                value = value[1..endQuote];
        }
        else if (value.StartsWith('\''))
        {
            var endQuote = value.IndexOf('\'', 1);
            if (endQuote > 0)
                value = value[1..endQuote];
        }
        else
        {
            var commentIdx = value.IndexOf('#');
            if (commentIdx >= 0)
                value = value[..commentIdx].Trim();
        }

        if (string.IsNullOrEmpty(Environment.GetEnvironmentVariable(key)))
            Environment.SetEnvironmentVariable(key, value);
    }
}
