using Dapper;
using TerraVia.Application.ProducerAssistant;
using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;
using TerraVia.Domain.Reservations;

namespace TerraVia.Infrastructure.Persistence;

public sealed class ProducerRepository : IProducerRepository
{
    private readonly NpgsqlConnectionFactory _connectionFactory;

    public ProducerRepository(NpgsqlConnectionFactory connectionFactory)
    {
        _connectionFactory = connectionFactory;
    }

    public async Task<Place?> LinkProducerByCodeAsync(string linkCode, long chatId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        await using var tx = await conn.BeginTransactionAsync(ct);

        const string clearSql = """
            UPDATE public.places
            SET producer_telegram_chat_id = NULL
            WHERE producer_telegram_chat_id = @ChatId
              AND (producer_link_code IS DISTINCT FROM @Code);
            """;
        await conn.ExecuteAsync(new CommandDefinition(clearSql, new { ChatId = chatId, Code = linkCode }, tx, cancellationToken: ct));

        const string linkSql = """
            UPDATE public.places
            SET producer_telegram_chat_id = @ChatId
            WHERE UPPER(producer_link_code) = UPPER(@Code)
              AND is_active = true
            RETURNING id;
            """;
        var placeId = await conn.ExecuteScalarAsync<Guid?>(new CommandDefinition(linkSql, new { ChatId = chatId, Code = linkCode }, tx, cancellationToken: ct));

        await tx.CommitAsync(ct);
        if (!placeId.HasValue)
            return null;

        return await GetPlaceByIdInternalAsync(placeId.Value, ct);
    }

    public async Task<Place?> GetPlaceByTelegramChatIdAsync(long chatId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT id
            FROM public.places
            WHERE producer_telegram_chat_id = @ChatId AND is_active = true
            LIMIT 1;
            """;
        var placeId = await conn.ExecuteScalarAsync<Guid?>(new CommandDefinition(sql, new { ChatId = chatId }, cancellationToken: ct));
        if (!placeId.HasValue)
            return null;

        return await GetPlaceByIdInternalAsync(placeId.Value, ct);
    }

    public async Task<IReadOnlyList<ProducerAgendaSlot>> GetProducerAgendaAsync(Guid placeId, DateOnly fromDate, int days, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = "SELECT * FROM public.get_producer_agenda(@PlaceId, @FromDate, @Days);";
        var rows = await conn.QueryAsync<ProducerAgendaSlot>(
            new CommandDefinition(sql, new { PlaceId = placeId, FromDate = fromDate, Days = days }, cancellationToken: ct));
        return rows.ToList();
    }

    public async Task<DailySpecial?> GetTodayDailyUpdateAsync(Guid placeId, DateOnly validDate, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT id, place_id, valid_date, is_open_today, capacity_override,
                   special_es, special_en, price_centavos, available_until
            FROM public.place_daily_updates
            WHERE place_id = @PlaceId AND valid_date = @ValidDate
            LIMIT 1;
            """;
        return await conn.QuerySingleOrDefaultAsync<DailySpecial>(
            new CommandDefinition(sql, new { PlaceId = placeId, ValidDate = validDate }, cancellationToken: ct));
    }

    public async Task<IReadOnlyDictionary<DateOnly, DailySpecial>> GetDailyUpdatesInRangeAsync(
        Guid placeId,
        DateOnly fromDate,
        DateOnly toDate,
        CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT id, place_id, valid_date, is_open_today, capacity_override,
                   special_es, special_en, price_centavos, available_until
            FROM public.place_daily_updates
            WHERE place_id = @PlaceId
              AND valid_date BETWEEN @FromDate AND @ToDate;
            """;
        var rows = await conn.QueryAsync<DailySpecial>(
            new CommandDefinition(sql, new { PlaceId = placeId, FromDate = fromDate, ToDate = toDate }, cancellationToken: ct));
        return rows.ToDictionary(r => r.ValidDate);
    }

    public async Task<ProducerDraftRecord?> FindDuplicateDailyDraftAsync(
        Guid placeId,
        DateOnly validDate,
        string transcript,
        bool checkStructuredFields = false,
        bool isOpenToday = true,
        int? capacityOverride = null,
        string? specialEs = null,
        int? priceCentavos = null,
        TimeOnly? availableUntil = null,
        CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT id, place_id, city_id, valid_date, is_open_today, capacity_override,
                   special_es, special_en, price_centavos, available_until,
                   source, raw_transcript, status
            FROM public.place_daily_drafts
            WHERE place_id = @PlaceId
              AND (
                (@CheckFields = false AND valid_date >= @ValidDate)
                OR (@CheckFields = true AND valid_date = @ValidDate)
              )
              AND status IN ('draft', 'published')
              AND (
                LOWER(BTRIM(raw_transcript)) = LOWER(BTRIM(@Transcript))
                OR (
                  @CheckFields = true
                  AND is_open_today = @IsOpenToday
                  AND capacity_override IS NOT DISTINCT FROM @CapacityOverride
                  AND LOWER(COALESCE(BTRIM(special_es), '')) = LOWER(COALESCE(BTRIM(@SpecialEs), ''))
                  AND price_centavos IS NOT DISTINCT FROM @PriceCentavos
                  AND available_until IS NOT DISTINCT FROM @AvailableUntil
                )
              )
            ORDER BY created_at DESC
            LIMIT 1;
            """;

        return await conn.QuerySingleOrDefaultAsync<ProducerDraftRecord>(new CommandDefinition(
            sql,
            new
            {
                PlaceId = placeId,
                ValidDate = validDate,
                Transcript = transcript,
                CheckFields = checkStructuredFields,
                IsOpenToday = isOpenToday,
                CapacityOverride = capacityOverride,
                SpecialEs = specialEs,
                PriceCentavos = priceCentavos,
                AvailableUntil = availableUntil
            },
            cancellationToken: ct));
    }

    public async Task<ProducerDraftRecord?> GetLatestDraftAwaitingPriceAsync(Guid placeId, TimeSpan maxAge, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT id, place_id, city_id, valid_date, is_open_today, capacity_override,
                   special_es, special_en, price_centavos, available_until,
                   source, raw_transcript, status
            FROM public.place_daily_drafts
            WHERE place_id = @PlaceId
              AND status = 'draft'
              AND special_es IS NOT NULL
              AND price_centavos IS NULL
              AND created_at >= (now() - @MaxAge)
            ORDER BY created_at DESC
            LIMIT 1;
            """;

        return await conn.QuerySingleOrDefaultAsync<ProducerDraftRecord>(
            new CommandDefinition(sql, new { PlaceId = placeId, MaxAge = maxAge }, cancellationToken: ct));
    }

    public async Task<ProducerDraftRecord?> UpdateDraftPriceAsync(
        Guid draftId,
        int? priceCentavos,
        string updatedTranscript,
        CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            UPDATE public.place_daily_drafts
            SET price_centavos = @PriceCentavos,
                raw_transcript = @UpdatedTranscript
            WHERE id = @Id AND status = 'draft'
            RETURNING id, place_id, city_id, valid_date, is_open_today, capacity_override,
                      special_es, special_en, price_centavos, available_until,
                      source, raw_transcript, status;
            """;

        return await conn.QuerySingleOrDefaultAsync<ProducerDraftRecord>(
            new CommandDefinition(sql, new { Id = draftId, PriceCentavos = priceCentavos, UpdatedTranscript = updatedTranscript }, cancellationToken: ct));
    }

    public async Task<Guid> CreateDailyDraftAsync(ProducerDraftRecord draft, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            INSERT INTO public.place_daily_drafts (
              id, place_id, city_id, valid_date, is_open_today, capacity_override,
              special_es, special_en, price_centavos, available_until,
              source, raw_transcript, status
            )
            VALUES (
              @Id, @PlaceId, @CityId, @ValidDate, @IsOpenToday, @CapacityOverride,
              @SpecialEs, @SpecialEn, @PriceCentavos, @AvailableUntil,
              @Source, @RawTranscript, 'draft'
            );
            """;
        await conn.ExecuteAsync(new CommandDefinition(sql, draft, cancellationToken: ct));
        return draft.Id;
    }

    public async Task<ProducerDraftRecord?> GetDailyDraftAsync(Guid draftId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT id, place_id, city_id, valid_date, is_open_today, capacity_override,
                   special_es, special_en, price_centavos, available_until,
                   source, raw_transcript, status
            FROM public.place_daily_drafts
            WHERE id = @Id
            LIMIT 1;
            """;
        return await conn.QuerySingleOrDefaultAsync<ProducerDraftRecord>(
            new CommandDefinition(sql, new { Id = draftId }, cancellationToken: ct));
    }

    public async Task<bool> PublishDailyDraftAsync(Guid draftId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        await using var tx = await conn.BeginTransactionAsync(ct);

        const string updateDraftSql = """
            UPDATE public.place_daily_drafts
            SET status = 'published',
                decided_at = now()
            WHERE id = @Id AND status = 'draft'
            RETURNING id, place_id, city_id, valid_date, is_open_today, capacity_override,
                      special_es, special_en, price_centavos, available_until,
                      source, raw_transcript, status;
            """;

        var draft = await conn.QuerySingleOrDefaultAsync<ProducerDraftRecord>(
            new CommandDefinition(updateDraftSql, new { Id = draftId }, tx, cancellationToken: ct));

        if (draft is null)
        {
            await tx.RollbackAsync(ct);
            return false;
        }

        const string upsertSql = """
            INSERT INTO public.place_daily_updates (
              place_id, city_id, valid_date, is_open_today, capacity_override,
              special_es, special_en, price_centavos, available_until, source
            )
            VALUES (
              @PlaceId, @CityId, @ValidDate, @IsOpenToday, @CapacityOverride,
              @SpecialEs, @SpecialEn, @PriceCentavos, @AvailableUntil, @Source
            )
            ON CONFLICT (place_id, valid_date) DO UPDATE SET
              is_open_today = EXCLUDED.is_open_today,
              capacity_override = COALESCE(EXCLUDED.capacity_override, public.place_daily_updates.capacity_override),
              special_es = COALESCE(EXCLUDED.special_es, public.place_daily_updates.special_es),
              special_en = COALESCE(EXCLUDED.special_en, public.place_daily_updates.special_en),
              price_centavos = COALESCE(EXCLUDED.price_centavos, public.place_daily_updates.price_centavos),
              available_until = COALESCE(EXCLUDED.available_until, public.place_daily_updates.available_until),
              source = EXCLUDED.source;
            """;

        await conn.ExecuteAsync(new CommandDefinition(upsertSql, draft, tx, cancellationToken: ct));
        await tx.CommitAsync(ct);
        return true;
    }

    public async Task<bool> DiscardDailyDraftAsync(Guid draftId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            UPDATE public.place_daily_drafts
            SET status = 'discarded',
                decided_at = now()
            WHERE id = @Id AND status = 'draft';
            """;
        var rows = await conn.ExecuteAsync(new CommandDefinition(sql, new { Id = draftId }, cancellationToken: ct));
        return rows > 0;
    }

    public async Task ClosePlaceTodayAsync(Guid placeId, string cityId, DateOnly validDate, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            INSERT INTO public.place_daily_updates (
              place_id, city_id, valid_date, is_open_today, source
            )
            VALUES (
              @PlaceId, @CityId, @ValidDate, false, 'telegram_text'
            )
            ON CONFLICT (place_id, valid_date) DO UPDATE SET
              is_open_today = false;
            """;
        await conn.ExecuteAsync(new CommandDefinition(sql, new { PlaceId = placeId, CityId = cityId, ValidDate = validDate }, cancellationToken: ct));
    }

    private async Task<Place?> GetPlaceByIdInternalAsync(Guid placeId, CancellationToken ct)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT
              p.id, p.city_id, p.slug, p.zone, p.name_es, p.name_en,
              p.category, p.scale, p.max_capacity, p.description_es, p.description_en,
              p.tags, ST_Y(p.location::geometry) AS lat, ST_X(p.location::geometry) AS lng,
              p.price_per_person_centavos, p.avg_visit_min, p.opening_hours::text AS opening_hours_json,
              p.accepts_reservations, p.producer_telegram_chat_id
            FROM public.places p
            WHERE p.id = @PlaceId
            LIMIT 1;
            """;

        var r = await conn.QuerySingleOrDefaultAsync<dynamic>(new CommandDefinition(sql, new { PlaceId = placeId }, cancellationToken: ct));
        if (r is null)
            return null;

        return new Place(
            (Guid)r.id,
            (string)r.city_id,
            (string)r.slug,
            (string)r.zone,
            (string)r.name_es,
            (string)r.name_en,
            (string)r.category,
            (string)r.scale,
            (int)r.max_capacity,
            (string)r.description_es,
            (string)r.description_en,
            (string[])r.tags ?? Array.Empty<string>(),
            new LatLng((double?)r.lat ?? 0, (double?)r.lng ?? 0),
            (int)r.price_per_person_centavos,
            (int)r.avg_visit_min,
            OpeningHours.FromJson((string)r.opening_hours_json),
            (bool)r.accepts_reservations,
            (long?)r.producer_telegram_chat_id,
            null,
            Array.Empty<Guid>());
    }
}
