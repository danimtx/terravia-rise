using System.Text.Json;
using System.Text.Json.Serialization;
using Dapper;
using TerraVia.Application.Routes;

namespace TerraVia.Infrastructure.Persistence;

public sealed class ItineraryRepository : IItineraryRepository
{
    private readonly NpgsqlConnectionFactory _connectionFactory;

    public static readonly JsonSerializerOptions JsonOptions = CreateJsonOptions();

    public ItineraryRepository(NpgsqlConnectionFactory connectionFactory)
    {
        _connectionFactory = connectionFactory;
    }

    public async Task SaveItineraryAsync(
        Guid? clientSessionId,
        Guid? authUserId,
        RouteRequest request,
        ItineraryResponse response,
        CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            INSERT INTO public.itineraries (
              id, client_session_id, auth_user_id, city_id, engine,
              party_size, group_type, origin_region, replan_count,
              request, response, total_latency_ms, llm_latency_ms,
              prompt_tokens, output_tokens, estimated_cost_usd_micros
            )
            VALUES (
              @Id, @ClientSessionId, @AuthUserId, @CityId, @Engine,
              @PartySize, @GroupType, @OriginRegion, @ReplanCount,
              @RequestJson::jsonb, @ResponseJson::jsonb, @TotalLatencyMs, @LlmLatencyMs,
              @PromptTokens, @OutputTokens, @EstimatedCostUsdMicros
            );
            """;

        await conn.ExecuteAsync(new CommandDefinition(sql, new
        {
            Id = response.ItineraryId,
            ClientSessionId = clientSessionId,
            AuthUserId = authUserId,
            response.CityId,
            response.Engine,
            response.PartySize,
            response.GroupType,
            response.OriginRegion,
            response.ReplanCount,
            RequestJson = JsonSerializer.Serialize(request, JsonOptions),
            ResponseJson = JsonSerializer.Serialize(response, JsonOptions),
            response.Metrics.TotalLatencyMs,
            response.Metrics.LlmLatencyMs,
            response.Metrics.PromptTokens,
            response.Metrics.OutputTokens,
            response.Metrics.EstimatedCostUsdMicros
        }, cancellationToken: ct));
    }

    public async Task<PersistedItinerary?> GetItineraryAsync(Guid itineraryId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT
              id,
              client_session_id,
              auth_user_id,
              city_id,
              engine,
              replan_count,
              request::text AS request_json,
              response::text AS response_json
            FROM public.itineraries
            WHERE id = @Id
            LIMIT 1;
            """;

        var row = await conn.QuerySingleOrDefaultAsync<ItineraryRow>(
            new CommandDefinition(sql, new { Id = itineraryId }, cancellationToken: ct));

        if (row is null)
            return null;

        var req = JsonSerializer.Deserialize<RouteRequest>(row.RequestJson, JsonOptions)!;
        var res = JsonSerializer.Deserialize<ItineraryResponse>(row.ResponseJson, JsonOptions)!;

        // Keep top-level replan_count synced
        if (res.ReplanCount != row.ReplanCount)
            res = res with { ReplanCount = row.ReplanCount };

        return new PersistedItinerary(
            row.Id,
            row.ClientSessionId,
            row.AuthUserId,
            row.CityId,
            row.Engine,
            row.ReplanCount,
            req,
            res);
    }

    public async Task<int> UpdateItineraryAfterReplanAsync(
        Guid itineraryId,
        ItineraryResponse updatedResponse,
        CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            UPDATE public.itineraries
            SET replan_count = replan_count + 1,
                response = jsonb_set(@ResponseJson::jsonb, '{replanCount}', to_jsonb(replan_count + 1))
            WHERE id = @Id
            RETURNING replan_count;
            """;

        return await conn.ExecuteScalarAsync<int>(new CommandDefinition(
            sql,
            new
            {
                Id = itineraryId,
                ResponseJson = JsonSerializer.Serialize(updatedResponse, JsonOptions)
            },
            cancellationToken: ct));
    }

    public async Task<IReadOnlySet<Guid>> GetRejectedPlaceIdsForItineraryAsync(Guid itineraryId, CancellationToken ct = default)
    {
        await using var conn = await _connectionFactory.OpenConnectionAsync(ct);
        const string sql = """
            SELECT DISTINCT place_id
            FROM public.reservations
            WHERE itinerary_id = @ItineraryId AND status IN ('rejected', 'cancelled', 'expired');
            """;
        var ids = await conn.QueryAsync<Guid>(
            new CommandDefinition(sql, new { ItineraryId = itineraryId }, cancellationToken: ct));
        return ids.ToHashSet();
    }

    private static JsonSerializerOptions CreateJsonOptions()
    {
        var opts = new JsonSerializerOptions(JsonSerializerDefaults.Web);
        opts.Converters.Add(new TimeOnlyJsonConverter());
        opts.Converters.Add(new DateOnlyJsonConverter());
        return opts;
    }

    private sealed class ItineraryRow
    {
        public Guid Id { get; set; }
        public Guid? ClientSessionId { get; set; }
        public Guid? AuthUserId { get; set; }
        public string CityId { get; set; } = string.Empty;
        public string Engine { get; set; } = string.Empty;
        public int ReplanCount { get; set; }
        public string RequestJson { get; set; } = "{}";
        public string ResponseJson { get; set; } = "{}";
    }
}

public sealed class TimeOnlyJsonConverter : JsonConverter<TimeOnly>
{
    public override TimeOnly Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
        => TimeOnly.ParseExact(reader.GetString()!, "HH:mm");

    public override void Write(Utf8JsonWriter writer, TimeOnly value, JsonSerializerOptions options)
        => writer.WriteStringValue(value.ToString("HH:mm"));
}

public sealed class DateOnlyJsonConverter : JsonConverter<DateOnly>
{
    public override DateOnly Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options)
        => DateOnly.ParseExact(reader.GetString()!, "yyyy-MM-dd");

    public override void Write(Utf8JsonWriter writer, DateOnly value, JsonSerializerOptions options)
        => writer.WriteStringValue(value.ToString("yyyy-MM-dd"));
}
