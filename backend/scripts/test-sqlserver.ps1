param([string]$SqlInstance = '.\SQLEXPRESS')

$ErrorActionPreference = 'Stop'
$db = 'AssetOneQa_' + [Guid]::NewGuid().ToString('N')
$root = Split-Path $PSScriptRoot -Parent
$schema = Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $root 'schema\assetone_sqlserver_fixed.sql')
$schema = $schema.Replace("DB_ID(N'AssetOne')", "DB_ID(N'$db')").Replace('[AssetOne]', "[$db]")
$tempSchema = Join-Path ([IO.Path]::GetTempPath()) "$db.sql"
[IO.File]::WriteAllText($tempSchema, $schema, [Text.UTF8Encoding]::new($false))

function Invoke-QASql($Database, $Arguments) {
    & sqlcmd.exe -S $SqlInstance -E -C -b -I -l 10 -f 65001 -d $Database @Arguments
    if ($LASTEXITCODE -ne 0) { throw "SQL Server QA failed (exit $LASTEXITCODE)." }
}

$created = $false
try {
    Invoke-QASql master @('-Q', "CREATE DATABASE [$db];")
    $created = $true
    Invoke-QASql $db @('-i', $tempSchema)
    foreach ($number in @('001_integrations', '002_portfolio', '003_account_deletion')) {
        Invoke-QASql $db @('-i', (Join-Path $root "migrations\$number.sql"))
    }
    Invoke-QASql $db @('-i', (Join-Path $root 'test\sqlserver-account.integration.sql'))
} finally {
    try {
        if ($created -and $db -match '^AssetOneQa_[0-9a-f]{32}$') {
            Invoke-QASql master @('-Q', "DROP DATABASE [$db];")
        }
    } finally {
        [IO.File]::Delete($tempSchema)
    }
}
