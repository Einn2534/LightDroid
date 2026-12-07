[CmdletBinding()]
param(
    [string]$RepositoryRoot = (Get-Location),
    [string]$OutputPath = (Join-Path (Get-Location) 'artifacts\evidence-manifest.json')
)

$ErrorActionPreference = 'Stop'
$resolvedRepository = [IO.Path]::GetFullPath($RepositoryRoot)
$resolvedOutput = [IO.Path]::GetFullPath($OutputPath)
$repositoryUri = New-Object Uri(($resolvedRepository.TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar))
$candidates = [System.Collections.Generic.List[IO.FileInfo]]::new()

$artifactRoot = Join-Path $resolvedRepository 'artifacts'
if (Test-Path -LiteralPath $artifactRoot) {
    Get-ChildItem -LiteralPath $artifactRoot -Recurse -File | Where-Object {
        $_.FullName -ne $resolvedOutput -and
        $_.FullName -notmatch '[\\/](runtime-data|data)[\\/]' -and
        ($_.Name -in @('unit-results.json','host-capability.json','results.json','result.json','windows-ocr.json','build-receipt.json','resource-samples.jsonl') -or $_.Extension -eq '.png')
    } | ForEach-Object { $candidates.Add($_) }
}

$playwrightRoot = Join-Path $resolvedRepository 'output\playwright'
if (Test-Path -LiteralPath $playwrightRoot) {
    Get-ChildItem -LiteralPath $playwrightRoot -Recurse -File -Filter '*.png' | ForEach-Object { $candidates.Add($_) }
}

$records = foreach ($file in $candidates | Sort-Object FullName -Unique) {
    $relative = [Uri]::UnescapeDataString($repositoryUri.MakeRelativeUri((New-Object Uri($file.FullName))).ToString())
    $outcome = $null
    $evidenceClass = $null
    if ($file.Extension -eq '.json') {
        try {
            $payload = Get-Content -Raw -LiteralPath $file.FullName | ConvertFrom-Json
            $outcome = $payload.outcome
            $evidenceClass = $payload.evidenceClass
            if (-not $outcome -and $null -ne $payload.failed) {
                $outcome = $(if ([int]$payload.failed -eq 0) { 'pass' } else { 'fail' })
            }
        }
        catch {
            $outcome = 'invalid-json'
        }
    }
    [ordered]@{
        path = $relative
        sizeBytes = $file.Length
        sha256 = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
        lastWriteUtc = $file.LastWriteTimeUtc.ToString('o')
        outcome = $outcome
        evidenceClass = $evidenceClass
    }
}

$manifest = [ordered]@{
    generatedAt = [DateTimeOffset]::UtcNow.ToString('o')
    repositoryRoot = $resolvedRepository
    note = 'Hashes inventory evidence only. Named requirements remain unverified unless the referenced artifact uses the required real environment and scope.'
    artifactCount = @($records).Count
    artifacts = @($records)
}
New-Item -ItemType Directory -Force -Path ([IO.Path]::GetDirectoryName($resolvedOutput)) | Out-Null
$manifest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $resolvedOutput -Encoding UTF8
$manifest | ConvertTo-Json -Depth 8
Write-Output "Manifest: $resolvedOutput"
