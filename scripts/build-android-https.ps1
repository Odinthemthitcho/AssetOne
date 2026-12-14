param(
    [Parameter(Mandatory = $true)]
    [string] $ApiDomain,

    [string] $Flutter = 'flutter',

    [switch] $Release
)

$ErrorActionPreference = 'Stop'
$ApiDomain = $ApiDomain.Trim().ToLowerInvariant()
if ($ApiDomain.Length -gt 253 -or
    $ApiDomain -notmatch '^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z](?:[a-z0-9-]{0,61}[a-z0-9])?$' -or
    $ApiDomain -match '\.(localhost|local|internal|test|invalid|example)$') {
    throw 'Set -ApiDomain to the HTTPS server hostname, without a scheme, port or path.'
}

$buildOptions = @(
    '--dart-define=APP_ENV=production'
    '--dart-define=USE_DEMO_DATA=false'
    "--dart-define=ASSETONE_API_BASE_URL=https://$ApiDomain"
)

$oldPreview = $env:ASSETONE_PREVIEW_BUILD
$oldSignRelease = $env:ASSETONE_SIGN_RELEASE
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
    if ($Release) {
        foreach ($name in @(
            'ASSETONE_UPLOAD_STORE_FILE', 'ASSETONE_UPLOAD_STORE_PASSWORD',
            'ASSETONE_UPLOAD_KEY_ALIAS', 'ASSETONE_UPLOAD_KEY_PASSWORD'
        )) {
            if ([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($name))) {
                throw "Set $name before building a signed release."
            }
        }
        $env:ASSETONE_PREVIEW_BUILD = 'false'
        $env:ASSETONE_SIGN_RELEASE = 'true'
        $mode = '--release'
        $timestamp = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ')
        $buildOptions += '--obfuscate', "--split-debug-info=build/assetone-symbols/$timestamp"
    } else {
        $env:ASSETONE_PREVIEW_BUILD = 'true'
        $env:ASSETONE_SIGN_RELEASE = 'false'
        $mode = '--debug'
    }

    & $Flutter --suppress-analytics build apk $mode @buildOptions
    if ($LASTEXITCODE -ne 0) {
        throw "Flutter build failed with exit code $LASTEXITCODE."
    }
} finally {
    $env:ASSETONE_PREVIEW_BUILD = $oldPreview
    $env:ASSETONE_SIGN_RELEASE = $oldSignRelease
    Pop-Location
}
