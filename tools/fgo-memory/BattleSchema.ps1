function Get-FgoBattleSchema {
 param([int]$VersionCode,[string]$LibraryPath=$PSScriptRoot)
 if($VersionCode -notin @(498,500,501,502,503,504,505,506)){throw "Unsupported FGO build: $VersionCode (supported: 498, 500, 501, 502, 503, 504, 505, 506)"}
 $path=Join-Path $LibraryPath "runtime-schema-$VersionCode.json"
 $schema=Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
 if($schema.versionCode -ne $VersionCode -or -not $schema.classes){throw 'Battle schema identity mismatch'}
 if($VersionCode -in @(500,501,502,503,504,505,506) -and (-not $schema.nameTable -or -not $schema.metadataTypes)){throw 'Versioned metadata catalog is incomplete'}
 $schema
}
function Test-FgoRuntimeCache {
 param($Saved,$Target,[string]$SchemaHash)
 if(-not $Saved -or $Saved.versionCode -ne $Target.versionCode -or $Saved.schemaHash -cne $SchemaHash){return $false}
 foreach($key in @('deviceId','hostPid','guestPid','guestStartTicks')){if($null -eq $Saved.$key -or [string]$Saved.$key -cne [string]$Target.$key){return $false}}
 try {return ([DateTimeOffset]$Saved.hostStartedAt).UtcDateTime -eq ([DateTimeOffset]$Target.hostStartedAt).UtcDateTime}catch{return $false}
}
