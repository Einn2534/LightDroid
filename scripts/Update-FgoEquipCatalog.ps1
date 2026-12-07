#requires -Version 7.0
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
$lib=Join-Path $repo 'tools/fgo-memory'
. (Join-Path $lib 'EquipCatalog.ps1')
$source='https://api.atlasacademy.io/export/JP/basic_equip.json'
$path=Join-Path $lib 'equip-index.json'
$temporary=Join-Path $lib ('equip-index-'+[guid]::NewGuid().ToString('N')+'.tmp')
try {
    $download=Invoke-RestMethod -Uri $source -TimeoutSec 60 -ErrorAction Stop
    $index=ConvertTo-FgoEquipNames $download
    $entries=@($index.GetEnumerator() | Sort-Object Key | ForEach-Object { [ordered]@{id=$_.Key;name=$_.Value} })
    $catalog=[ordered]@{schemaVersion=1;region='JP';source=$source;retrievedAt=[DateTimeOffset]::UtcNow.ToString('o');equipment=$entries}
    [IO.File]::WriteAllText($temporary,($catalog | ConvertTo-Json -Depth 5),[Text.UTF8Encoding]::new($false))
    $verified=Get-FgoEquipCatalog -Path $temporary
    if ($verified.byId.Count -ne $index.Count) { throw 'Equipment catalog verification failed' }
    # Publish only a completely downloaded, validated file. Failure retains the old dictionary.
    [IO.File]::Move($temporary,$path,$true)
    @{status='updated';count=$index.Count;path=$path;source=$source;retrievedAt=$catalog.retrievedAt} | ConvertTo-Json
} finally {
    if (Test-Path -LiteralPath $temporary -PathType Leaf) { Remove-Item -LiteralPath $temporary -Force }
}
