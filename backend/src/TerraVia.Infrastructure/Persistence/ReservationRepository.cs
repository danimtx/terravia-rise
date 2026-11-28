using Dapper;
using TerraVia.Application.Reservations;
using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;
using TerraVia.Domain.Reservations;

namespace TerraVia.Infrastructure.Persistence;

public sealed class ReservationRepository : IReservationRepository
{
    private readonly NpgsqlConnectionFactory _connectionFactory;

    public ReservationRepository(NpgsqlConnectionFactory connectionFactory)
    {
        _connectionFactory = connectionFactory;
    }

    public async Task<Reservation?> GetByIdAsync(Guid reservationId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT
              id, itinerary_id, stop_order, place_id, client_session_id, auth_user_id,
              visit_date, arrival_time, departure_time, party_size, subgroup_label,
              group_type, origin_region, tourist_language, note, status,
              replaced_by_place_id, is_seed_history, telegram_message_id,
              producer_responded_at, created_at, updated_at
            FROM public.reservations
            WHERE id = @Id
            LIMIT 1;
            """;

        return await conn.QuerySingleOrDefaultAsync<Reservation>(
            new CommandDefinition(sql, new { Id = reservationId }, cancellationToken: ct));
    }

    public async Task<IReadOnlyList<Reservation>> GetByItineraryAsync(Guid itineraryId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT
              id, itinerary_id, stop_order, place_id, client_session_id, auth_user_id,
              visit_date, arrival_time, departure_time, party_size, subgroup_label,
              group_type, origin_region, tourist_language, note, status,
              replaced_by_place_id, is_seed_history, telegram_message_id,
              producer_responded_at, created_at, updated_at
            FROM public.reservations
            WHERE itinerary_id = @ItineraryId
            ORDER BY stop_order ASC NULLS LAST, subgroup_label ASC NULLS LAST, created_at ASC;
            """;

        var rows = await conn.QueryAsync<Reservation>(
            new CommandDefinition(sql, new { ItineraryId = itineraryId }, cancellationToken: ct));
        return rows.ToList();
    }

    public async Task<(Reservation Created, int OccupiedAfter)> CreateSingleTransactionalAsync(
        Place place,
        Guid? itineraryId,
        int? stopOrder,
        string? subgroupLabel,
        Guid clientSessionId,
        Guid? authUserId,
        DateOnly visitDate,
        TimeOnly arrivalTime,
        TimeOnly departureTime,
        int partySize,
        string groupType,
        string originRegion,
        string touristLanguage,
        string? note,
        CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        await using var tx = await conn.BeginTransactionAsync(ct);

        await conn.ExecuteAsync(new CommandDefinition(
            "SELECT pg_advisory_xact_lock(hashtext(@LockKey));",
            new { LockKey = $"{place.Id}:{visitDate:yyyy-MM-dd}" },
            tx,
            cancellationToken: ct));

        var effectiveCap = await GetEffectiveMaxCapacityAsync(conn, tx, place.Id, place.MaxCapacity, visitDate, ct);
        var occupied = await conn.ExecuteScalarAsync<int>(new CommandDefinition(
            "SELECT public.get_place_occupied_spots(@PlaceId, @VisitDate, @Arrival, @Departure);",
            new { PlaceId = place.Id, VisitDate = visitDate, Arrival = arrivalTime, Departure = departureTime },
            tx,
            cancellationToken: ct));

        if (occupied + partySize > effectiveCap)
        {
            throw new DomainException(
                409,
                ErrorCodes.CapacityExceeded,
                "Capacity exceeded",
                $"'{place.NameEs}' only has {Math.Max(0, effectiveCap - occupied)} spot(s) remaining in {arrivalTime:HH\\:mm}–{departureTime:HH\\:mm}.");
        }

        const string insertSql = """
            INSERT INTO public.reservations (
              itinerary_id, stop_order, place_id, client_session_id, auth_user_id,
              visit_date, arrival_time, departure_time, party_size, subgroup_label,
              group_type, origin_region, tourist_language, note, status
            )
            VALUES (
              @ItineraryId, @StopOrder, @PlaceId, @ClientSessionId, @AuthUserId,
              @VisitDate, @ArrivalTime, @DepartureTime, @PartySize, @SubgroupLabel,
              @GroupType, @OriginRegion, @TouristLanguage, @Note, 'pending'
            )
            RETURNING
              id, itinerary_id, stop_order, place_id, client_session_id, auth_user_id,
              visit_date, arrival_time, departure_time, party_size, subgroup_label,
              group_type, origin_region, tourist_language, note, status,
              replaced_by_place_id, is_seed_history, telegram_message_id,
              producer_responded_at, created_at, updated_at;
            """;

        var created = await conn.QuerySingleAsync<Reservation>(new CommandDefinition(
            insertSql,
            new
            {
                ItineraryId = itineraryId,
                StopOrder = stopOrder,
                PlaceId = place.Id,
                ClientSessionId = clientSessionId,
                AuthUserId = authUserId,
                VisitDate = visitDate,
                ArrivalTime = arrivalTime,
                DepartureTime = departureTime,
                PartySize = partySize,
                SubgroupLabel = subgroupLabel,
                GroupType = groupType,
                OriginRegion = originRegion,
                TouristLanguage = touristLanguage,
                Note = note
            },
            tx,
            cancellationToken: ct));

        await tx.CommitAsync(ct);
        return (created, occupied + partySize);
    }

    public async Task<BatchInsertResult> CreateBatchTransactionalAsync(
        Guid itineraryId,
        Guid clientSessionId,
        Guid? authUserId,
        IReadOnlyList<BatchReservationCandidate> candidates,
        CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        await using var tx = await conn.BeginTransactionAsync(ct);

        // Acquire advisory locks in deterministic ascending PlaceId order to prevent deadlocks
        var sorted = candidates.OrderBy(c => c.PlaceId).ThenBy(c => c.StopOrder).ToList();
        foreach (var item in sorted)
        {
            await conn.ExecuteAsync(new CommandDefinition(
                "SELECT pg_advisory_xact_lock(hashtext(@LockKey));",
                new { LockKey = $"{item.PlaceId}:{item.VisitDate:yyyy-MM-dd}" },
                tx,
                cancellationToken: ct));
        }

        const string existingSql = """
            SELECT
              id, itinerary_id, stop_order, place_id, client_session_id, auth_user_id,
              visit_date, arrival_time, departure_time, party_size, subgroup_label,
              group_type, origin_region, tourist_language, note, status,
              replaced_by_place_id, is_seed_history, telegram_message_id,
              producer_responded_at, created_at, updated_at
            FROM public.reservations
            WHERE itinerary_id = @ItineraryId
              AND status IN ('pending', 'confirmed');
            """;

        var existingActive = (await conn.QueryAsync<Reservation>(
            new CommandDefinition(existingSql, new { ItineraryId = itineraryId }, tx, cancellationToken: ct))).ToList();

        var existingKeys = existingActive
            .Select(r => (r.PlaceId, r.StopOrder ?? 0))
            .ToHashSet();

        var toInsert = sorted.Where(c => !existingKeys.Contains((c.PlaceId, c.StopOrder))).ToList();
        var created = new List<Reservation>(toInsert.Count);

        foreach (var cand in toInsert)
        {
            var effectiveCap = await GetEffectiveMaxCapacityAsync(conn, tx, cand.PlaceId, cand.EffectiveMaxCapacity, cand.VisitDate, ct);
            var occupied = await conn.ExecuteScalarAsync<int>(new CommandDefinition(
                "SELECT public.get_place_occupied_spots(@PlaceId, @VisitDate, @Arrival, @Departure);",
                new { cand.PlaceId, cand.VisitDate, Arrival = cand.ArrivalTime, Departure = cand.DepartureTime },
                tx,
                cancellationToken: ct));

            if (occupied + cand.PartySize > effectiveCap)
            {
                throw new DomainException(
                    409,
                    ErrorCodes.CapacityExceeded,
                    "Capacity exceeded",
                    $"'{cand.PlaceNameEs}' no longer has {cand.PartySize} free spots in {cand.ArrivalTime:HH\\:mm}–{cand.DepartureTime:HH\\:mm}.");
            }

            const string insertSql = """
                INSERT INTO public.reservations (
                  itinerary_id, stop_order, place_id, client_session_id, auth_user_id,
                  visit_date, arrival_time, departure_time, party_size, subgroup_label,
                  group_type, origin_region, tourist_language, note, status
                )
                VALUES (
                  @ItineraryId, @StopOrder, @PlaceId, @ClientSessionId, @AuthUserId,
                  @VisitDate, @ArrivalTime, @DepartureTime, @PartySize, @SubgroupLabel,
                  @GroupType, @OriginRegion, @TouristLanguage, @Note, 'pending'
                )
                RETURNING
                  id, itinerary_id, stop_order, place_id, client_session_id, auth_user_id,
                  visit_date, arrival_time, departure_time, party_size, subgroup_label,
                  group_type, origin_region, tourist_language, note, status,
                  replaced_by_place_id, is_seed_history, telegram_message_id,
                  producer_responded_at, created_at, updated_at;
                """;

            var row = await conn.QuerySingleAsync<Reservation>(new CommandDefinition(
                insertSql,
                new
                {
                    ItineraryId = itineraryId,
                    cand.StopOrder,
                    cand.PlaceId,
                    ClientSessionId = clientSessionId,
                    AuthUserId = authUserId,
                    cand.VisitDate,
                    cand.ArrivalTime,
                    cand.DepartureTime,
                    cand.PartySize,
                    cand.SubgroupLabel,
                    cand.GroupType,
                    cand.OriginRegion,
                    cand.TouristLanguage,
                    cand.Note
                },
                tx,
                cancellationToken: ct));

            created.Add(row);
        }

        await tx.CommitAsync(ct);

        var allActive = existingActive.Concat(created).ToList();
        return new BatchInsertResult(created, allActive);
    }

    public async Task UpdateTelegramMessageIdAsync(Guid reservationId, long messageId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = "UPDATE public.reservations SET telegram_message_id = @MessageId WHERE id = @Id;";
        await conn.ExecuteAsync(new CommandDefinition(sql, new { Id = reservationId, MessageId = messageId }, cancellationToken: ct));
    }

    public async Task<bool> ConfirmReservationIdempotentAsync(Guid reservationId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            UPDATE public.reservations
            SET status = 'confirmed',
                producer_responded_at = now()
            WHERE id = @Id AND status = 'pending';
            """;
        var rows = await conn.ExecuteAsync(new CommandDefinition(sql, new { Id = reservationId }, cancellationToken: ct));
        return rows > 0;
    }

    public async Task<bool> RejectReservationAtomicAsync(Guid reservationId, Guid? replacedByPlaceId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            UPDATE public.reservations
            SET status = 'rejected',
                producer_responded_at = now(),
                replaced_by_place_id = @ReplacementPlaceId
            WHERE id = @Id AND status = 'pending';
            """;
        var rows = await conn.ExecuteAsync(new CommandDefinition(
            sql,
            new { Id = reservationId, ReplacementPlaceId = replacedByPlaceId },
            cancellationToken: ct));
        return rows > 0;
    }

    public async Task<IReadOnlyList<ExpiredOrCancelledReservationInfo>> ExpirePendingReservationsAsync(
        TimeSpan maxAge,
        CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            UPDATE public.reservations r
            SET status = 'expired'
            FROM public.places p
            WHERE p.id = r.place_id
              AND r.status = 'pending'
              AND r.is_seed_history = false
              AND r.created_at < (now() - @CutoffInterval)
            RETURNING
              r.id AS reservation_id,
              r.place_id,
              p.name_es AS place_name_es,
              p.producer_telegram_chat_id,
              r.telegram_message_id,
              r.visit_date,
              r.arrival_time,
              r.departure_time,
              r.party_size,
              r.subgroup_label;
            """;
        var rows = await conn.QueryAsync<ExpiredOrCancelledReservationInfo>(new CommandDefinition(
            sql,
            new { CutoffInterval = maxAge },
            cancellationToken: ct));
        return rows.ToList();
    }

    public async Task<IReadOnlyList<ExpiredOrCancelledReservationInfo>> CancelActiveItineraryStopReservationsAsync(
        Guid itineraryId,
        Guid placeId,
        string? subgroupLabel,
        Guid? replacedByPlaceId,
        CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            UPDATE public.reservations r
            SET status = 'cancelled',
                replaced_by_place_id = COALESCE(@ReplacedByPlaceId, r.replaced_by_place_id)
            FROM public.places p
            WHERE p.id = r.place_id
              AND r.itinerary_id = @ItineraryId
              AND r.place_id = @PlaceId
              AND (@SubgroupLabel IS NULL OR r.subgroup_label = @SubgroupLabel)
              AND r.status IN ('pending', 'confirmed')
            RETURNING
              r.id AS reservation_id,
              r.place_id,
              p.name_es AS place_name_es,
              p.producer_telegram_chat_id,
              r.telegram_message_id,
              r.visit_date,
              r.arrival_time,
              r.departure_time,
              r.party_size,
              r.subgroup_label;
            """;
        var rows = await conn.QueryAsync<ExpiredOrCancelledReservationInfo>(new CommandDefinition(
            sql,
            new
            {
                ItineraryId = itineraryId,
                PlaceId = placeId,
                SubgroupLabel = subgroupLabel,
                ReplacedByPlaceId = replacedByPlaceId
            },
            cancellationToken: ct));
        return rows.ToList();
    }

    public async Task<(double NewRatingAvg, int NewRatingCount)> InsertPlaceRatingAsync(
        Guid placeId,
        Guid reservationId,
        Guid clientSessionId,
        int stars,
        string? comment,
        CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);

        const string insertSql = """
            INSERT INTO public.place_ratings (
              place_id, reservation_id, client_session_id, stars, comment, is_seed
            )
            VALUES (
              @PlaceId, @ReservationId, @ClientSessionId, @Stars, @Comment, false
            );
            """;

        try
        {
            await conn.ExecuteAsync(new CommandDefinition(
                insertSql,
                new
                {
                    PlaceId = placeId,
                    ReservationId = reservationId,
                    ClientSessionId = clientSessionId,
                    Stars = stars,
                    Comment = comment
                },
                cancellationToken: ct));
        }
        catch (Npgsql.PostgresException ex) when (ex.SqlState == "23505")
        {
            throw new DomainException(
                409,
                ErrorCodes.ReservationAlreadyRated,
                "Reservation already rated",
                $"Reservation '{reservationId}' has already been rated.");
        }

        const string summarySql = """
            SELECT rating_avg, rating_count
            FROM public.places
            WHERE id = @PlaceId
            LIMIT 1;
            """;

        var summary = await conn.QuerySingleAsync<(double RatingAvg, int RatingCount)>(
            new CommandDefinition(summarySql, new { PlaceId = placeId }, cancellationToken: ct));

        return (summary.RatingAvg, summary.RatingCount);
    }

    private static async Task<int> GetEffectiveMaxCapacityAsync(
        Npgsql.NpgsqlConnection conn,
        Npgsql.NpgsqlTransaction tx,
        Guid placeId,
        int baseMaxCapacity,
        DateOnly visitDate,
        CancellationToken ct)
    {
        const string sql = """
            SELECT COALESCE(du.capacity_override, p.max_capacity)
            FROM public.places p
            LEFT JOIN public.place_daily_updates du
              ON du.place_id = p.id AND du.valid_date = @VisitDate
            WHERE p.id = @PlaceId
            LIMIT 1;
            """;
        var cap = await conn.ExecuteScalarAsync<int?>(
            new CommandDefinition(sql, new { PlaceId = placeId, VisitDate = visitDate }, tx, cancellationToken: ct));
        return cap ?? baseMaxCapacity;
    }
}
