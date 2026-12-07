function Get-FgoSupportSchema {
    param([int]$VersionCode, [string]$LibraryPath=$PSScriptRoot)
    if ($VersionCode -notin @(498,500,501,502,503,504,505,506)) {
        throw "Installed FGO versionCode $VersionCode is not supported by the support reader (supported: 498, 500, 501, 502, 503, 504, 505, 506)"
    }
    $path=Join-Path $LibraryPath "support-schema-$VersionCode.json"
    $schema=Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
    if ($schema.versionCode -ne $VersionCode -or -not $schema.classes) { throw 'Support schema version or classes do not match' }
    if ($VersionCode -in @(500,501,502,503,504,505,506) -and (-not $schema.metadataNames -or -not $schema.metadataTypes)) { throw 'Versioned metadata catalog is incomplete' }
    $schema
}
