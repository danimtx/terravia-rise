namespace TerraVia.Domain.Common;

public readonly record struct Money(int Centavos) : IComparable<Money>
{
    public static Money Zero => new(0);

    public static Money FromCentavos(int centavos)
    {
        if (centavos < 0)
            throw new ArgumentOutOfRangeException(nameof(centavos), "Money cannot be negative.");
        return new Money(centavos);
    }

    public static Money FromBolivianos(int bolivianos)
    {
        if (bolivianos < 0)
            throw new ArgumentOutOfRangeException(nameof(bolivianos), "Money cannot be negative.");
        return new Money(checked(bolivianos * 100));
    }

    public decimal ToBolivianos() => Centavos / 100m;

    public int CompareTo(Money other) => Centavos.CompareTo(other.Centavos);

    public static Money operator +(Money a, Money b) => new(checked(a.Centavos + b.Centavos));
    public static Money operator -(Money a, Money b) => FromCentavos(checked(a.Centavos - b.Centavos));
    public static Money operator *(Money a, int factor) => FromCentavos(checked(a.Centavos * factor));
    public static Money operator *(int factor, Money a) => a * factor;
    public static bool operator >(Money a, Money b) => a.Centavos > b.Centavos;
    public static bool operator <(Money a, Money b) => a.Centavos < b.Centavos;
    public static bool operator >=(Money a, Money b) => a.Centavos >= b.Centavos;
    public static bool operator <=(Money a, Money b) => a.Centavos <= b.Centavos;
}
