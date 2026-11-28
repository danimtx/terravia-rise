namespace TerraVia.Domain.Routes;

public sealed record RoutingConfig
{
    public int MaxTransitWalkMinutes { get; init; } = 20;
    public int TaxiCentavosPerKm { get; init; } = 600;
    public int CharterMinibusCap { get; init; } = 15;
    public int CharterMinibusCentavosPerKm { get; init; } = 900;
    public int CharterMinibusBaseCentavos { get; init; } = 18000;
    public int GroupBoardingBufferMinutes { get; init; } = 8;
    public double SubgroupClusterMaxKm { get; init; } = 2.0;
    public double ReplanSubgroupClusterMaxKm { get; init; } = 2.5;
    public double WeightSemantic { get; init; } = 0.50;
    public double WeightProximity { get; init; } = 0.20;
    public double WeightFairness { get; init; } = 0.15;
    public double WeightBudgetFit { get; init; } = 0.15;
}
