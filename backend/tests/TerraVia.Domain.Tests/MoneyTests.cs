using TerraVia.Domain.Common;

namespace TerraVia.Domain.Tests;

public class MoneyTests
{
    [Fact]
    public void Money_UsesExactIntegerCentavos()
    {
        var a = Money.FromBolivianos(25);
        var b = Money.FromCentavos(750);
        var sum = a + b;

        Assert.Equal(2500, a.Centavos);
        Assert.Equal(3250, sum.Centavos);
        Assert.Equal(32.50m, sum.ToBolivianos());
        Assert.Equal(6500, (sum * 2).Centavos);
    }

    [Fact]
    public void Money_NegativeThrows()
    {
        Assert.Throws<ArgumentOutOfRangeException>(() => Money.FromCentavos(-1));
        Assert.Throws<ArgumentOutOfRangeException>(() => Money.FromCentavos(100) - Money.FromCentavos(200));
    }
}
