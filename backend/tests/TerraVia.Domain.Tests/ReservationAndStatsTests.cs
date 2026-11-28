using System.Text;
using TerraVia.Application.Catalog;
using TerraVia.Domain.Reservations;

namespace TerraVia.Domain.Tests;

public class ReservationAndStatsTests
{
    [Fact]
    public void ReservationStateMachine_AllowsOnlyPendingTransitions()
    {
        Assert.True(ReservationStateMachine.CanTransition("pending", "confirmed"));
        Assert.True(ReservationStateMachine.CanTransition("pending", "rejected"));
        Assert.False(ReservationStateMachine.CanTransition("confirmed", "rejected"));
        Assert.False(ReservationStateMachine.CanTransition("rejected", "confirmed"));
    }

    [Fact]
    public void TelegramCallbackPayloads_StayStrictlyWithin64ByteLimit()
    {
        var guid = Guid.NewGuid();
        Assert.True(Encoding.UTF8.GetByteCount($"r:{guid}:c") <= 64);
        Assert.True(Encoding.UTF8.GetByteCount($"r:{guid}:x") <= 64);
        Assert.True(Encoding.UTF8.GetByteCount($"u:{guid}:p") <= 64);
        Assert.True(Encoding.UTF8.GetByteCount($"u:{guid}:d") <= 64);
        Assert.True(Encoding.UTF8.GetByteCount("a:today") <= 64);
        Assert.True(Encoding.UTF8.GetByteCount("a:close_confirm") <= 64);
    }

    [Fact]
    public void AggregateStats_ComputesConfirmedTotalsPendingAndSmallProducerShareBp()
    {
        var pFamily = Guid.NewGuid();
        var pInd = Guid.NewGuid();
        var today = new DateOnly(2026, 11, 28);

        var rows = new List<InstitutionalStatRow>
        {
            new("tarija", pFamily, "Don Benigno", "Don Benigno", "valle_concepcion", "winery", "family", today, "santa_cruz", "delegation", "confirmed", 2, 24),
            new("tarija", pInd, "Industrial", "Industrial", "valle_concepcion", "winery", "industrial", today, "la_paz", "operator", "confirmed", 1, 10),
            new("tarija", pFamily, "Don Benigno", "Don Benigno", "valle_concepcion", "winery", "family", today, "tarija", "independent", "pending", 3, 6)
        };

        var stats = GetCityStatsUseCase.AggregateStats("tarija", DateTimeOffset.UtcNow, rows);

        Assert.Equal(3, stats.TotalConfirmedVisits);
        Assert.Equal(34, stats.TotalConfirmedVisitors);
        Assert.Equal(3, stats.PendingRequestsCount);
        // 24 / 34 = 0.705882 -> 7059 bp
        Assert.Equal(7059, stats.SmallProducerVisitorShareBp);
        Assert.Equal(2, stats.ByOriginRegion.Count);
        Assert.Equal("santa_cruz", stats.ByOriginRegion[0].OriginRegion);
    }
}
