using TerraVia.Domain.Routes;

namespace TerraVia.Application.Common;

public sealed class SupabaseOptions
{
    public const string SectionName = "Supabase";
    public string Url { get; set; } = string.Empty;
    public string PublishableKey { get; set; } = string.Empty;
    public string AppUserEmail { get; set; } = string.Empty;
    public string AppUserPassword { get; set; } = string.Empty;
}

public sealed class GeminiOptions
{
    public const string SectionName = "Gemini";
    public string ApiKey { get; set; } = string.Empty;
    public string Model { get; set; } = "gemini-3.5-flash-lite";
    public string EmbeddingModel { get; set; } = "gemini-embedding-001";
    public int TimeoutSeconds { get; set; } = 8;
    public double PriceInputPerMTokUsd { get; set; } = 0.30;
    public double PriceOutputPerMTokUsd { get; set; } = 2.50;
}

public sealed class TelegramOptions
{
    public const string SectionName = "Telegram";
    public string BotToken { get; set; } = string.Empty;
    public string Mode { get; set; } = "polling";
    public string WebhookSecret { get; set; } = string.Empty;
    public string PublicWebhookUrl { get; set; } = string.Empty;
    public int PendingReservationTimeoutMinutes { get; set; } = 15;
    public int ExpirationCheckIntervalSeconds { get; set; } = 60;
}

public sealed class RankingOptions
{
    public const string SectionName = "Ranking";
    public double WeightSemantic { get; set; } = 0.50;
    public double WeightProximity { get; set; } = 0.20;
    public double WeightFairness { get; set; } = 0.15;
    public double WeightBudgetFit { get; set; } = 0.15;
}

public sealed class RoutingOptions
{
    public const string SectionName = "Routing";
    public int MaxTransitWalkMinutes { get; set; } = 20;
    public int TaxiCentavosPerKm { get; set; } = 600;
    public int CharterMinibusCap { get; set; } = 15;
    public int CharterMinibusCentavosPerKm { get; set; } = 900;
    public int CharterMinibusBaseCentavos { get; set; } = 18000;
    public int GroupBoardingBufferMinutes { get; set; } = 8;
    public double SubgroupClusterMaxKm { get; set; } = 2.0;
    public double ReplanSubgroupClusterMaxKm { get; set; } = 2.5;

    public RoutingConfig ToDomainConfig(RankingOptions ranking) => new()
    {
        MaxTransitWalkMinutes = MaxTransitWalkMinutes,
        TaxiCentavosPerKm = TaxiCentavosPerKm,
        CharterMinibusCap = CharterMinibusCap,
        CharterMinibusCentavosPerKm = CharterMinibusCentavosPerKm,
        CharterMinibusBaseCentavos = CharterMinibusBaseCentavos,
        GroupBoardingBufferMinutes = GroupBoardingBufferMinutes,
        SubgroupClusterMaxKm = SubgroupClusterMaxKm,
        ReplanSubgroupClusterMaxKm = ReplanSubgroupClusterMaxKm,
        WeightSemantic = ranking.WeightSemantic,
        WeightProximity = ranking.WeightProximity,
        WeightFairness = ranking.WeightFairness,
        WeightBudgetFit = ranking.WeightBudgetFit
    };
}

public sealed class AdminOptions
{
    public const string SectionName = "Admin";
    public string Key { get; set; } = string.Empty;
}

public sealed class EvaluationOptions
{
    public const string SectionName = "Evaluation";
    public bool Enabled { get; set; } = true;
    public string Key { get; set; } = string.Empty;
}

public sealed class CorsOptions
{
    public const string SectionName = "Cors";
    public string AllowedOrigins { get; set; } = "*";
}
