namespace TerraVia.Domain.Common;

public readonly record struct LatLng(double Lat, double Lng)
{
    private const double EarthRadiusKm = 6371.0088;

    public double DistanceKmTo(LatLng other)
    {
        var dLat = ToRadians(other.Lat - Lat);
        var dLng = ToRadians(other.Lng - Lng);

        var a = Math.Sin(dLat / 2.0) * Math.Sin(dLat / 2.0)
              + Math.Cos(ToRadians(Lat)) * Math.Cos(ToRadians(other.Lat))
              * Math.Sin(dLng / 2.0) * Math.Sin(dLng / 2.0);

        var c = 2.0 * Math.Atan2(Math.Sqrt(a), Math.Sqrt(1.0 - a));
        return EarthRadiusKm * c;
    }

    public static LatLng Centroid(LatLng a, LatLng b)
        => new((a.Lat + b.Lat) / 2.0, (a.Lng + b.Lng) / 2.0);

    private static double ToRadians(double deg) => deg * (Math.PI / 180.0);
}
