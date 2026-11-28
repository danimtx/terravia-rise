using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Telegram.Bot;
using Telegram.Bot.Polling;
using Telegram.Bot.Types.Enums;
using TerraVia.Application.Common;
using TerraVia.Application.Reservations;

namespace TerraVia.Infrastructure.Telegram;

public sealed class TelegramPollingHostedService : BackgroundService
{
    private readonly ITelegramBotClient? _botClient;
    private readonly TelegramUpdateHandler _updateHandler;
    private readonly IOptions<TelegramOptions> _options;
    private readonly ILogger<TelegramPollingHostedService> _logger;

    public TelegramPollingHostedService(
        ITelegramBotClient? botClient,
        TelegramUpdateHandler updateHandler,
        IOptions<TelegramOptions> options,
        ILogger<TelegramPollingHostedService> logger)
    {
        _botClient = botClient;
        _updateHandler = updateHandler;
        _options = options;
        _logger = logger;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        var opts = _options.Value;
        if (_botClient is null || string.IsNullOrWhiteSpace(opts.BotToken) || opts.BotToken.Contains('<'))
        {
            _logger.LogInformation("Telegram bot token not configured; TelegramPollingHostedService is idle.");
            return;
        }

        if (string.Equals(opts.Mode, "webhook", StringComparison.OrdinalIgnoreCase))
        {
            if (!string.IsNullOrWhiteSpace(opts.PublicWebhookUrl))
            {
                try
                {
                    var webhookUrl = $"{opts.PublicWebhookUrl.TrimEnd('/')}/api/v1/webhooks/telegram";
                    await _botClient.SetWebhook(
                        url: webhookUrl,
                        allowedUpdates: [UpdateType.Message, UpdateType.CallbackQuery],
                        secretToken: string.IsNullOrWhiteSpace(opts.WebhookSecret) ? null : opts.WebhookSecret,
                        cancellationToken: stoppingToken);
                    _logger.LogInformation("Telegram webhook configured at {WebhookUrl}", webhookUrl);
                }
                catch (Exception ex)
                {
                    _logger.LogWarning(ex, "Failed to configure Telegram webhook on startup.");
                }
            }
            return;
        }

        try
        {
            await _botClient.DeleteWebhook(cancellationToken: stoppingToken);
        }
        catch (Exception ex)
        {
            _logger.LogWarning(ex, "Could not delete existing Telegram webhook before starting polling.");
        }

        var receiverOptions = new ReceiverOptions
        {
            AllowedUpdates = [UpdateType.Message, UpdateType.CallbackQuery]
        };

        _logger.LogInformation("Starting Telegram bot in polling mode...");
        _botClient.StartReceiving(
            updateHandler: _updateHandler.HandleUpdateAsync,
            errorHandler: (_, ex, _) =>
            {
                _logger.LogWarning(ex, "Telegram polling error.");
                return Task.CompletedTask;
            },
            receiverOptions: receiverOptions,
            cancellationToken: stoppingToken);

        await Task.Delay(Timeout.Infinite, stoppingToken);
    }
}

public sealed class ReservationExpirationHostedService : BackgroundService
{
    private readonly IServiceScopeFactory _scopeFactory;
    private readonly ILogger<ReservationExpirationHostedService> _logger;

    public ReservationExpirationHostedService(
        IServiceScopeFactory scopeFactory,
        ILogger<ReservationExpirationHostedService> logger)
    {
        _scopeFactory = scopeFactory;
        _logger = logger;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        using var timer = new PeriodicTimer(TimeSpan.FromMinutes(2));
        while (await timer.WaitForNextTickAsync(stoppingToken))
        {
            try
            {
                using var scope = _scopeFactory.CreateScope();
                var repo = scope.ServiceProvider.GetRequiredService<IReservationRepository>();
                var expired = await repo.ExpirePendingReservationsAsync(TimeSpan.FromMinutes(30), stoppingToken);
                if (expired > 0)
                    _logger.LogInformation("Expired {Count} stale pending reservations.", expired);
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
            catch (Exception ex)
            {
                _logger.LogDebug(ex, "Reservation expiration sweep skipped (DB may be unconfigured or temporarily unavailable).");
            }
        }
    }
}
