param(
    [string]$DatabaseUrl = $env:DATABASE_URL,
    [switch]$SkipSeed
)

if ([string]::IsNullOrWhiteSpace($DatabaseUrl)) {
    Write-Error "Falta DATABASE_URL (usa la cadena del Session Pooler puerto 5432)."
    exit 1
}

$files = Get-ChildItem -Path "$PSScriptRoot/migrations/*.sql" | Sort-Object Name
if (-not $SkipSeed) {
    $files += Get-ChildItem -Path "$PSScriptRoot/seed/*.sql" | Sort-Object Name
}

foreach ($f in $files) {
    Write-Host "Aplicando $($f.Name)..." -ForegroundColor Cyan
    psql $DatabaseUrl -v ON_ERROR_STOP=1 -f $f.FullName
    if ($LASTEXITCODE -ne 0) {
        Write-Error "Fallo al ejecutar $($f.Name)"
        exit $LASTEXITCODE
    }
}

Write-Host "Base de datos actualizada correctamente." -ForegroundColor Green
