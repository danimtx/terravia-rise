using Npgsql;
using TerraVia.Domain.Common;

namespace TerraVia.Infrastructure.Persistence;

public sealed class NpgsqlConnectionFactory
{
    private readonly NpgsqlDataSource? _dataSource;

    public NpgsqlConnectionFactory(NpgsqlDataSource? dataSource)
    {
        _dataSource = dataSource;
    }

    public bool IsConfigured => _dataSource is not null;

    public async Task<NpgsqlConnection> OpenConnectionAsync(CancellationToken ct = default)
    {
        if (_dataSource is null)
        {
            throw new DomainException(
                503,
                ErrorCodes.DatabaseUnavailable,
                "Database unavailable",
                "PostgreSQL connection string is not configured.");
        }

        return await _dataSource.OpenConnectionAsync(ct);
    }
}
