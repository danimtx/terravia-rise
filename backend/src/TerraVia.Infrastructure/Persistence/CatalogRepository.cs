using System.Globalization;
using System.Text.Json;
using Dapper;
using Pgvector;
using TerraVia.Application.Catalog;
using TerraVia.Domain.Catalog;
using TerraVia.Domain.Common;
using TerraVia.Domain.Routes;

namespace TerraVia.Infrastructure.Persistence;

public sealed class CatalogRepository : ICatalogRepository
{
    private readonly NpgsqlConnectionFactory _connectionFactory;

    public CatalogRepository(NpgsqlConnectionFactory connectionFactory)
    {
        _connectionFactory = connectionFactory;
    }

    public bool IsConfigured => _connectionFactory.IsConfigured;

    public async Task<bool> PingDatabaseAsync(CancellationToken ct = default)
    {
        if (!IsConfigured)
            return false;

        try
        {
            await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
            var val = await conn.ExecuteScalarAsync<int>(new CommandDefinition("SELECT 1;", cancellationToken: ct));
            return val == 1;
        }
        catch
        {
            return false;
        }
    }

    public async Task<IReadOnlyList<City>> GetActiveCitiesAsync(CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT
              id,
              name_es,
              name_en,
              ST_Y(center::geometry) AS lat,
              ST_X(center::geometry) AS lng,
              default_zoom,
              timezone,
              is_active
            FROM public.cities
            WHERE is_active = true
            ORDER BY id;
            """;
        var rows = await conn.QueryAsync<CityRow>(new CommandDefinition(sql, cancellationToken: ct));
        return rows.Select(r => new City(r.Id, r.NameEs, r.NameEn, new LatLng(r.Lat ?? 0, r.Lng ?? 0), r.DefaultZoom, r.Timezone, r.IsActive)).ToList();
    }

    public async Task<City?> GetCityByIdAsync(string cityId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT
              id,
              name_es,
              name_en,
              ST_Y(center::geometry) AS lat,
              ST_X(center::geometry) AS lng,
              default_zoom,
              timezone,
              is_active
            FROM public.cities
            WHERE id = @CityId
            LIMIT 1;
            """;
        var r = await conn.QuerySingleOrDefaultAsync<CityRow>(new CommandDefinition(sql, new { CityId = cityId }, cancellationToken: ct));
        return r is null
            ? null
            : new City(r.Id, r.NameEs, r.NameEn, new LatLng(r.Lat ?? 0, r.Lng ?? 0), r.DefaultZoom, r.Timezone, r.IsActive);
    }

    public async Task<CatalogLoadResult?> LoadCityCatalogAsync(string cityId, DateOnly date, CancellationToken ct = default)
    {
        var city = await GetCityByIdAsync(cityId, ct);
        if (city is null)
            return null;

        var places = await GetActivePlacesAsync(cityId, ct);
        var lines = await GetTransportLinesByCityAsync(cityId, ct);
        var daily = await GetDailyUpdatesByCityAndDateAsync(cityId, date, ct);

        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string maxTsSql = """
            SELECT GREATEST(
              COALESCE((SELECT MAX(updated_at) FROM public.places WHERE city_id = @CityId AND is_active = true), '1970-01-01'::timestamptz),
              COALESCE((SELECT MAX(updated_at) FROM public.place_daily_updates WHERE city_id = @CityId AND valid_date = @ValidDate), '1970-01-01'::timestamptz)
            );
            """;
        var latest = await conn.ExecuteScalarAsync<DateTime>(
            new CommandDefinition(maxTsSql, new { CityId = cityId, ValidDate = date }, cancellationToken: ct));

        var latestOffset = new DateTimeOffset(DateTime.SpecifyKind(latest, DateTimeKind.Utc));
        return new CatalogLoadResult(city, places, lines, daily, latestOffset);
    }

    public async Task<IReadOnlyList<Place>> GetActivePlacesAsync(string? cityId = null, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT
              p.id,
              p.city_id,
              p.slug,
              p.zone,
              p.name_es,
              p.name_en,
              p.category,
              p.scale,
              p.max_capacity,
              p.description_es,
              p.description_en,
              p.tags,
              ST_Y(p.location::geometry) AS lat,
              ST_X(p.location::geometry) AS lng,
              p.price_per_person_centavos,
              p.avg_visit_min,
              p.opening_hours::text AS opening_hours_json,
              p.accepts_reservations,
              p.producer_telegram_chat_id,
              ns.stop_id AS nearest_stop_id,
              ns.line_id AS nearest_line_id,
              ns.walk_min AS nearest_walk_min,
              public.get_similar_places(p.id, 5) AS similar_place_ids,
              p.rating_avg,
              p.rating_count,
              COALESCE(vc.confirmed_visitors_count, 0) AS confirmed_visitors_count
            FROM public.places p
            LEFT JOIN public.place_nearest_stop ns ON ns.place_id = p.id
            LEFT JOIN public.place_visit_counts vc ON vc.place_id = p.id
            WHERE p.is_active = true
              AND (@CityId IS NULL OR p.city_id = @CityId)
            ORDER BY p.name_es;
            """;

        var rows = await conn.QueryAsync<PlaceRow>(new CommandDefinition(sql, new { CityId = cityId }, cancellationToken: ct));
        return rows.Select(MapPlace).ToList();
    }

    public async Task<Place?> GetPlaceByIdAsync(Guid placeId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT
              p.id,
              p.city_id,
              p.slug,
              p.zone,
              p.name_es,
              p.name_en,
              p.category,
              p.scale,
              p.max_capacity,
              p.description_es,
              p.description_en,
              p.tags,
              ST_Y(p.location::geometry) AS lat,
              ST_X(p.location::geometry) AS lng,
              p.price_per_person_centavos,
              p.avg_visit_min,
              p.opening_hours::text AS opening_hours_json,
              p.accepts_reservations,
              p.producer_telegram_chat_id,
              ns.stop_id AS nearest_stop_id,
              ns.line_id AS nearest_line_id,
              ns.walk_min AS nearest_walk_min,
              public.get_similar_places(p.id, 5) AS similar_place_ids,
              p.rating_avg,
              p.rating_count,
              COALESCE(vc.confirmed_visitors_count, 0) AS confirmed_visitors_count
            FROM public.places p
            LEFT JOIN public.place_nearest_stop ns ON ns.place_id = p.id
            LEFT JOIN public.place_visit_counts vc ON vc.place_id = p.id
            WHERE p.id = @PlaceId
            LIMIT 1;
            """;

        var row = await conn.QuerySingleOrDefaultAsync<PlaceRow>(new CommandDefinition(sql, new { PlaceId = placeId }, cancellationToken: ct));
        return row is null ? null : MapPlace(row);
    }

    public async Task<IReadOnlyList<TransportLine>> GetTransportLinesByCityAsync(string cityId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string linesSql = """
            SELECT
              l.id,
              l.city_id,
              l.name_es,
              l.name_en,
              l.origin_name,
              ST_Y(l.origin_location::geometry) AS origin_lat,
              ST_X(l.origin_location::geometry) AS origin_lng,
              l.fare_centavos,
              l.frequency_min,
              l.first_departure,
              l.last_departure,
              l.last_return_departure,
              l.avg_duration_min,
              ST_AsGeoJSON(l.path::geometry) AS path_geojson,
              l.service_status,
              l.status_message_es,
              l.status_message_en
            FROM public.transport_lines l
            WHERE l.city_id = @CityId
            ORDER BY l.id;
            """;

        const string stopsSql = """
            SELECT
              s.id,
              s.line_id,
              s.name,
              s.sequence,
              s.minutes_from_origin,
              ST_Y(s.location::geometry) AS lat,
              ST_X(s.location::geometry) AS lng
            FROM public.transport_stops s
            INNER JOIN public.transport_lines l ON l.id = s.line_id
            WHERE l.city_id = @CityId
            ORDER BY s.line_id, s.sequence ASC;
            """;

        var lineRows = (await conn.QueryAsync<TransportLineRow>(new CommandDefinition(linesSql, new { CityId = cityId }, cancellationToken: ct))).ToList();
        var stopRows = (await conn.QueryAsync<TransportStopRow>(new CommandDefinition(stopsSql, new { CityId = cityId }, cancellationToken: ct))).ToList();

        var stopsByLine = stopRows
            .GroupBy(s => s.LineId, StringComparer.Ordinal)
            .ToDictionary(
                g => g.Key,
                g => (IReadOnlyList<TransportStop>)g.Select(s => new TransportStop(
                    s.Id,
                    s.LineId,
                    s.Name,
                    s.Sequence,
                    s.MinutesFromOrigin,
                    new LatLng(s.Lat ?? 0, s.Lng ?? 0))).ToList(),
                StringComparer.Ordinal);

        return lineRows.Select(l => new TransportLine(
            l.Id,
            l.CityId,
            l.NameEs,
            l.NameEn,
            l.OriginName,
            new LatLng(l.OriginLat ?? 0, l.OriginLng ?? 0),
            l.FareCentavos,
            l.FrequencyMin,
            l.FirstDeparture,
            l.LastDeparture,
            l.LastReturnDeparture,
            l.AvgDurationMin,
            ParseGeoJsonLineString(l.PathGeojson),
            stopsByLine.GetValueOrDefault(l.Id, Array.Empty<TransportStop>()),
            l.ServiceStatus ?? "normal",
            l.StatusMessageEs,
            l.StatusMessageEn)).ToList();
    }

    public async Task<IReadOnlyList<DailySpecial>> GetDailyUpdatesByCityAndDateAsync(string cityId, DateOnly date, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT
              id,
              place_id,
              valid_date,
              is_open_today,
              capacity_override,
              special_es,
              special_en,
              price_centavos,
              available_until
            FROM public.place_daily_updates
            WHERE city_id = @CityId AND valid_date = @ValidDate
            ORDER BY published_at DESC;
            """;

        var rows = await conn.QueryAsync<DailySpecialRow>(
            new CommandDefinition(sql, new { CityId = cityId, ValidDate = date }, cancellationToken: ct));

        return rows.Select(r => new DailySpecial(
            r.Id,
            r.PlaceId,
            r.ValidDate,
            r.IsOpenToday,
            r.CapacityOverride,
            r.SpecialEs,
            r.SpecialEn,
            r.PriceCentavos,
            r.AvailableUntil)).ToList();
    }

    public async Task<IReadOnlyList<ExistingSlotReservation>> GetActiveReservationsByCityAndDateAsync(string cityId, DateOnly date, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT
              r.place_id,
              r.arrival_time,
              r.departure_time,
              r.party_size
            FROM public.reservations r
            INNER JOIN public.places p ON p.id = r.place_id
            WHERE p.city_id = @CityId
              AND r.visit_date = @VisitDate
              AND r.status IN ('pending', 'confirmed');
            """;

        var rows = await conn.QueryAsync<ExistingSlotReservationRow>(
            new CommandDefinition(sql, new { CityId = cityId, VisitDate = date }, cancellationToken: ct));

        return rows.Select(r => new ExistingSlotReservation(r.PlaceId, r.ArrivalTime, r.DepartureTime, r.PartySize)).ToList();
    }

    public async Task<IReadOnlyList<HybridMatchCandidate>> MatchPlacesHybridAsync(
        string cityId,
        float[]? queryEmbedding,
        int maxPricePerPersonCentavos,
        string mobility,
        int minUnitCapacity,
        int maxWalkMinutes,
        int limit,
        DateOnly visitDate,
        CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT
              place_id,
              zone,
              max_capacity,
              semantic_score,
              walk_min,
              line_id,
              stop_id
            FROM public.match_places_hybrid(
              @CityId,
              @QueryEmbedding,
              @MaxPricePp,
              @Mobility,
              @MinUnitCap,
              @MaxWalkMin,
              @Limit,
              @VisitDate
            );
            """;

        var vectorParam = queryEmbedding is { Length: > 0 } ? new Vector(queryEmbedding) : null;
        var rows = await conn.QueryAsync<HybridMatchCandidate>(
            new CommandDefinition(sql, new
            {
                CityId = cityId,
                QueryEmbedding = vectorParam,
                MaxPricePp = maxPricePerPersonCentavos,
                Mobility = mobility,
                MinUnitCap = minUnitCapacity,
                MaxWalkMin = maxWalkMinutes,
                Limit = limit,
                VisitDate = visitDate
            }, cancellationToken: ct));

        return rows.ToList();
    }

    public async Task<IReadOnlyList<Guid>> GetSimilarPlacesAsync(Guid placeId, int limit = 5, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = "SELECT public.get_similar_places(@PlaceId, @Limit);";
        var arr = await conn.ExecuteScalarAsync<Guid[]?>(
            new CommandDefinition(sql, new { PlaceId = placeId, Limit = limit }, cancellationToken: ct));
        return arr ?? Array.Empty<Guid>();
    }

    public async Task<int> UpdatePlaceEmbeddingAsync(Guid placeId, float[] embedding, string modelName, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            UPDATE public.places
            SET embedding = @Embedding,
                embedding_model = @ModelName
            WHERE id = @PlaceId;
            """;
        return await conn.ExecuteAsync(new CommandDefinition(
            sql,
            new { PlaceId = placeId, Embedding = new Vector(embedding), ModelName = modelName },
            cancellationToken: ct));
    }

    public async Task<IReadOnlyList<InstitutionalStatRow>> GetInstitutionalStatsRowsAsync(string cityId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT
              city_id,
              place_id,
              place_name_es,
              place_name_en,
              zone,
              category,
              scale,
              visit_date,
              origin_region,
              group_type,
              status,
              reservation_count,
              total_visitors
            FROM public.v_institutional_tourism_stats
            WHERE city_id = @CityId;
            """;

        var rows = await conn.QueryAsync<InstitutionalStatRow>(
            new CommandDefinition(sql, new { CityId = cityId }, cancellationToken: ct));
        return rows.ToList();
    }

    public async Task<DemoResetResult> ResetDemoStateAsync(bool clearItineraries, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = "SELECT * FROM public.reset_demo_state(@ClearItineraries);";
        return await conn.QuerySingleAsync<DemoResetResult>(
            new CommandDefinition(sql, new { ClearItineraries = clearItineraries }, cancellationToken: ct));
    }

    public async Task<bool> UpdateTransportLineStatusAsync(
        string lineId,
        string serviceStatus,
        string? statusMessageEs,
        string? statusMessageEn,
        CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            UPDATE public.transport_lines
            SET service_status = @ServiceStatus,
                status_message_es = @StatusMessageEs,
                status_message_en = @StatusMessageEn
            WHERE id = @LineId;
            """;
        var rows = await conn.ExecuteAsync(new CommandDefinition(
            sql,
            new
            {
                LineId = lineId,
                ServiceStatus = serviceStatus,
                StatusMessageEs = statusMessageEs,
                StatusMessageEn = statusMessageEn
            },
            cancellationToken: ct));
        return rows > 0;
    }

    private static Place MapPlace(PlaceRow r) => new(
        r.Id,
        r.CityId,
        r.Slug,
        r.Zone,
        r.NameEs,
        r.NameEn,
        r.Category,
        r.Scale,
        r.MaxCapacity,
        r.DescriptionEs,
        r.DescriptionEn,
        r.Tags ?? Array.Empty<string>(),
        new LatLng(r.Lat ?? 0, r.Lng ?? 0),
        r.PricePerPersonCentavos,
        r.AvgVisitMin,
        OpeningHours.FromJson(r.OpeningHoursJson),
        r.AcceptsReservations,
        r.ProducerTelegramChatId,
        r.NearestStopId.HasValue && r.NearestLineId is not null
            ? new NearestStopInfo(r.NearestStopId.Value, r.NearestLineId, r.NearestWalkMin ?? 1)
            : null,
        r.SimilarPlaceIds ?? Array.Empty<Guid>(),
        r.RatingAvg,
        r.RatingCount,
        r.ConfirmedVisitorsCount);

    private static IReadOnlyList<LatLng> ParseGeoJsonLineString(string? geojson)
    {
        if (string.IsNullOrWhiteSpace(geojson))
            return Array.Empty<LatLng>();

        try
        {
            using var doc = JsonDocument.Parse(geojson);
            if (!doc.RootElement.TryGetProperty("coordinates", out var coords) || coords.ValueKind != JsonValueKind.Array)
                return Array.Empty<LatLng>();

            var result = new List<LatLng>();
            foreach (var pt in coords.EnumerateArray())
            {
                if (pt.ValueKind == JsonValueKind.Array && pt.GetArrayLength() >= 2)
                {
                    var lng = pt[0].GetDouble();
                    var lat = pt[1].GetDouble();
                    result.Add(new LatLng(lat, lng));
                }
            }
            return result;
        }
        catch
        {
            return Array.Empty<LatLng>();
        }
    }

    private sealed class CityRow
    {
        public string Id { get; set; } = string.Empty;
        public string NameEs { get; set; } = string.Empty;
        public string NameEn { get; set; } = string.Empty;
        public double? Lat { get; set; }
        public double? Lng { get; set; }
        public int DefaultZoom { get; set; }
        public string Timezone { get; set; } = "America/La_Paz";
        public bool IsActive { get; set; }
    }

    private sealed class PlaceRow
    {
        public Guid Id { get; set; }
        public string CityId { get; set; } = string.Empty;
        public string Slug { get; set; } = string.Empty;
        public string Zone { get; set; } = string.Empty;
        public string NameEs { get; set; } = string.Empty;
        public string NameEn { get; set; } = string.Empty;
        public string Category { get; set; } = string.Empty;
        public string Scale { get; set; } = string.Empty;
        public int MaxCapacity { get; set; }
        public string DescriptionEs { get; set; } = string.Empty;
        public string DescriptionEn { get; set; } = string.Empty;
        public string[]? Tags { get; set; }
        public double? Lat { get; set; }
        public double? Lng { get; set; }
        public int PricePerPersonCentavos { get; set; }
        public int AvgVisitMin { get; set; }
        public string OpeningHoursJson { get; set; } = "{}";
        public bool AcceptsReservations { get; set; }
        public long? ProducerTelegramChatId { get; set; }
        public Guid? NearestStopId { get; set; }
        public string? NearestLineId { get; set; }
        public int? NearestWalkMin { get; set; }
        public Guid[]? SimilarPlaceIds { get; set; }
        public double RatingAvg { get; set; } = 4.8;
        public int RatingCount { get; set; }
        public int ConfirmedVisitorsCount { get; set; }
    }

    private sealed class TransportLineRow
    {
        public string Id { get; set; } = string.Empty;
        public string CityId { get; set; } = string.Empty;
        public string NameEs { get; set; } = string.Empty;
        public string NameEn { get; set; } = string.Empty;
        public string OriginName { get; set; } = string.Empty;
        public double? OriginLat { get; set; }
        public double? OriginLng { get; set; }
        public int FareCentavos { get; set; }
        public int FrequencyMin { get; set; }
        public TimeOnly FirstDeparture { get; set; }
        public TimeOnly LastDeparture { get; set; }
        public TimeOnly LastReturnDeparture { get; set; }
        public int AvgDurationMin { get; set; }
        public string? PathGeojson { get; set; }
        public string? ServiceStatus { get; set; }
        public string? StatusMessageEs { get; set; }
        public string? StatusMessageEn { get; set; }
    }

    private sealed class TransportStopRow
    {
        public Guid Id { get; set; }
        public string LineId { get; set; } = string.Empty;
        public string Name { get; set; } = string.Empty;
        public int Sequence { get; set; }
        public int MinutesFromOrigin { get; set; }
        public double? Lat { get; set; }
        public double? Lng { get; set; }
    }

    private sealed class DailySpecialRow
    {
        public Guid Id { get; set; }
        public Guid PlaceId { get; set; }
        public DateOnly ValidDate { get; set; }
        public bool IsOpenToday { get; set; }
        public int? CapacityOverride { get; set; }
        public string? SpecialEs { get; set; }
        public string? SpecialEn { get; set; }
        public int? PriceCentavos { get; set; }
        public TimeOnly? AvailableUntil { get; set; }
    }

    private sealed class ExistingSlotReservationRow
    {
        public Guid PlaceId { get; set; }
        public TimeOnly ArrivalTime { get; set; }
        public TimeOnly DepartureTime { get; set; }
        public int PartySize { get; set; }
    }
}
