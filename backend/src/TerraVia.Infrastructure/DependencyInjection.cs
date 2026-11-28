using Dapper;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
using Npgsql;
using Pgvector.Dapper;
using Telegram.Bot;
using TerraVia.Application.Auth;
using TerraVia.Application.Catalog;
using TerraVia.Application.Common;
using TerraVia.Application.ProducerAssistant;
using TerraVia.Application.Reservations;
using TerraVia.Application.Routes;
using TerraVia.Infrastructure.Ai;
using TerraVia.Infrastructure.Auth;
using TerraVia.Infrastructure.Persistence;
using TerraVia.Infrastructure.Telegram;
using TerraVia.Infrastructure.Time;

namespace TerraVia.Infrastructure;

public static class DependencyInjection
{
    public static IServiceCollection AddInfrastructureCore(this IServiceCollection services, IConfiguration configuration)
    {
        services.Configure<SupabaseOptions>(configuration.GetSection(SupabaseOptions.SectionName));
        services.Configure<GeminiOptions>(configuration.GetSection(GeminiOptions.SectionName));
        services.Configure<TelegramOptions>(configuration.GetSection(TelegramOptions.SectionName));
        services.Configure<RankingOptions>(configuration.GetSection(RankingOptions.SectionName));
        services.Configure<RoutingOptions>(configuration.GetSection(RoutingOptions.SectionName));
        services.Configure<AdminOptions>(configuration.GetSection(AdminOptions.SectionName));
        services.Configure<EvaluationOptions>(configuration.GetSection(EvaluationOptions.SectionName));
        services.Configure<CorsOptions>(configuration.GetSection(CorsOptions.SectionName));

        DefaultTypeMap.MatchNamesWithUnderscores = true;
        SqlMapper.AddTypeHandler(new VectorTypeHandler());
        SqlMapper.AddTypeHandler(new SafeDateOnlyTypeHandler());
        SqlMapper.AddTypeHandler(new SafeTimeOnlyTypeHandler());
        SqlMapper.AddTypeHandler(new SafeDateTimeOffsetTypeHandler());

        var connectionString = configuration.GetConnectionString("Postgres");
        if (!string.IsNullOrWhiteSpace(connectionString) && !connectionString.Contains("<password>", StringComparison.OrdinalIgnoreCase))
        {
            var dataSourceBuilder = new NpgsqlDataSourceBuilder(connectionString);
            dataSourceBuilder.UseVector();
            var dataSource = dataSourceBuilder.Build();
            services.AddSingleton(dataSource);
        }
        else
        {
            services.AddSingleton<NpgsqlDataSource>(_ => null!);
        }

        services.AddSingleton<NpgsqlConnectionFactory>();
        services.AddSingleton<IClock, CityClock>();
        services.AddHttpClient("SupabaseAuth", client => client.Timeout = TimeSpan.FromSeconds(10));
        services.AddSingleton<ISupabaseTokenBroker, CachedSupabaseTokenBroker>();

        services.AddScoped<ICatalogRepository, CatalogRepository>();
        services.AddScoped<GetAppSessionUseCase>();
        services.AddScoped<GetCitiesUseCase>();
        services.AddScoped<GetCityStatsUseCase>();
        services.AddScoped<ResetDemoStateUseCase>();
        services.AddScoped<SetTransportLineStatusUseCase>();

        return services;
    }

    public static IServiceCollection AddRoutingModule(this IServiceCollection services)
    {
        services.AddSingleton<GeminiClientFactory>();
        services.AddSingleton<IEmbeddingProvider, GeminiEmbeddingProvider>();
        services.AddSingleton<IItineraryPlannerAi, GeminiItineraryPlanner>();

        services.AddScoped<IItineraryRepository, ItineraryRepository>();
        services.AddScoped<GetCityCatalogUseCase>();
        services.AddScoped<GetItineraryUseCase>();
        services.AddScoped<GenerateBaselineRouteUseCase>();
        services.AddScoped<GenerateAiRouteUseCase>();
        services.AddScoped<GenerateRawLlmRouteUseCase>();
        services.AddScoped<RebuildEmbeddingsUseCase>();
        services.AddScoped<IReplanStopUseCase, ReplanStopUseCase>();

        return services;
    }

    public static IServiceCollection AddTelegramModule(this IServiceCollection services)
    {
        services.AddSingleton<ITelegramBotClient>(sp =>
        {
            var opts = sp.GetRequiredService<IOptions<TelegramOptions>>().Value;
            if (string.IsNullOrWhiteSpace(opts.BotToken) || opts.BotToken.Contains('<'))
                return null!;
            return new TelegramBotClient(opts.BotToken);
        });

        services.AddSingleton<IProducerAssistantAi, GeminiProducerAssistant>();
        services.AddSingleton<INotificationProvider, TelegramNotificationProvider>();
        services.AddSingleton<TelegramUpdateHandler>();

        services.AddScoped<IReservationRepository, ReservationRepository>();
        services.AddScoped<IProducerRepository, ProducerRepository>();
        services.AddScoped<GetReservationStatusUseCase>();
        services.AddScoped<GetItineraryReservationsUseCase>();
        services.AddScoped<CreateReservationUseCase>();
        services.AddScoped<IReservationService>(sp => sp.GetRequiredService<CreateReservationUseCase>());
        services.AddScoped<ConfirmItineraryReservationsUseCase>();
        services.AddScoped<HandleProducerDecisionUseCase>();
        services.AddScoped<RateReservationUseCase>();
        services.AddScoped<GetProducerAgendaUseCase>();
        services.AddScoped<CreateProducerUpdateDraftUseCase>();
        services.AddScoped<PublishProducerUpdateUseCase>();

        services.AddHostedService<TelegramPollingHostedService>();
        services.AddHostedService<ReservationExpirationHostedService>();

        return services;
    }
}
