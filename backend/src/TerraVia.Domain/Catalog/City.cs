using TerraVia.Domain.Common;

namespace TerraVia.Domain.Catalog;

public sealed record City(
    string Id,
    string NameEs,
    string NameEn,
    LatLng Center,
    int DefaultZoom,
    string Timezone,
    bool IsActive);
