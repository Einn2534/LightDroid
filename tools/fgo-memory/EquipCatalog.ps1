# Static JP names only. This module never contacts the network or the game.
function ConvertTo-FgoEquipNames {
    param([object]$Entries)
    if ($Entries -isnot [array] -or $Entries.Count -eq 0 -or $Entries.Count -gt 100000) {
        throw 'Equipment catalog must contain a non-empty array of entries'
    }
    $index=[Collections.Generic.Dictionary[int,string]]::new()
    foreach ($entry in $Entries) {
        if (($entry.id -isnot [int] -and $entry.id -isnot [long]) -or $entry.id -le 0 -or $entry.id -gt [int]::MaxValue -or
            $entry.name -isnot [string] -or [string]::IsNullOrWhiteSpace($entry.name) -or $entry.name.Length -gt 512) {
            throw 'Equipment catalog contains an invalid ID or name'
        }
        if ($index.ContainsKey([int]$entry.id)) { throw "Duplicate equipment ID: $($entry.id)" }
        $index.Add([int]$entry.id,$entry.name)
    }
    return ,$index
}

function Get-FgoEquipCatalog {
    param([Parameter(Mandatory)][string]$Path)
    $file=Get-Item -LiteralPath $Path -ErrorAction Stop
    if ($file.PSIsContainer -or $file.Length -gt 16MB) { throw 'Invalid equipment catalog file' }
    $catalog=Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8 | ConvertFrom-Json -ErrorAction Stop
    if ($catalog.schemaVersion -ne 1 -or $catalog.region -cne 'JP' -or
        $catalog.source -cne 'https://api.atlasacademy.io/export/JP/basic_equip.json' -or -not $catalog.retrievedAt) {
        throw 'Equipment catalog identity does not match the JP format'
    }
    $retrievedAt=[datetimeoffset]$catalog.retrievedAt
    return @{byId=(ConvertTo-FgoEquipNames $catalog.equipment);source=$catalog.source;retrievedAt=$retrievedAt.ToString('o')}
}

function Set-FgoEquipmentNames {
    param([AllowEmptyCollection()][object[]]$Candidates, [Parameter(Mandatory)][string]$CatalogPath)
    $catalog=$null;$reason=$null
    try { $catalog=Get-FgoEquipCatalog -Path $CatalogPath } catch { $reason=$_.Exception.Message }
    $unknown=[Collections.Generic.HashSet[int]]::new()
    foreach ($candidate in $Candidates) {
        foreach ($equip in $candidate.equipment) {
            $name=$null
            if ($catalog -and $catalog.byId.ContainsKey([int]$equip.id)) { $name=$catalog.byId[[int]$equip.id] }
            else { $unknown.Add([int]$equip.id) | Out-Null }
            $equip | Add-Member -NotePropertyName name -NotePropertyValue $name -Force
        }
    }
    return @{
        status=$(if (-not $catalog) {'unavailable'} elseif ($unknown.Count) {'partial'} else {'complete'})
        source='local-catalog'
        catalogUrl=$(if ($catalog) {$catalog.source} else {$null})
        retrievedAt=$(if ($catalog) {$catalog.retrievedAt} else {$null})
        unknownIds=@($unknown | Sort-Object)
        reason=$reason
    }
}
