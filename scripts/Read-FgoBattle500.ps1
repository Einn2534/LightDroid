#requires -Version 7
param([switch]$Cards,[switch]$NoCache,[string]$BaseUrl='http://127.0.0.1:5077')
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;$lib=Join-Path $repo 'tools/fgo-memory';$context=$null
try{
 . (Join-Path $lib 'Start-FgoAutomationSession.ps1')
 . (Join-Path $lib 'Get-FgoMemoryTarget.ps1')
 . (Join-Path $lib 'BattleRuntime500.ps1')
 $target=Get-FgoMemoryTarget -BaseUrl $BaseUrl
 $context=New-FgoBattleRuntime500 -Repo $repo -Target $target -NoCache:$NoCache
 $battle=$context.battle
 if($battle.Status -eq 'matched' -and $Cards){$battle=$context.session.Reader.ReadParty([ulong[]]$context.owners,$true,$true)}
 Assert-FgoAutomationProcess $context;Save-FgoBattleRuntime500 $context
 if($battle.Status -ne 'matched'){@{status=$battle.Status;reason=$battle.Reason;versionCode=$target.versionCode;environments=$battle.Environments;members=@();enemies=@()}|ConvertTo-Json -Depth 5;exit 2}
 $out=ConvertTo-FgoAutomationBattle $battle $context
 $out.versionCode=$target.versionCode;$out.cacheDecision=$context.cacheDecision;$out.source='host-memory';$out.capturedAt=[DateTimeOffset]::Now.ToString('o')
 $options=[Text.Json.JsonSerializerOptions]::new();$options.IncludeFields=$true;$options.PropertyNamingPolicy=[Text.Json.JsonNamingPolicy]::CamelCase
 $index=@{};(Get-Content (Join-Path $lib 'servant-index.json') -Raw | ConvertFrom-Json).servants | ForEach-Object {$index[[string]$_.id]=$_.name}
 $out.members=@([Text.Json.JsonSerializer]::Serialize($battle.Members,$options) | ConvertFrom-Json | ForEach-Object {$_ | Add-Member name $index[[string]$_.servantId] -PassThru})
 $out.enemies=[Text.Json.JsonSerializer]::Serialize($battle.Enemies,$options) | ConvertFrom-Json -NoEnumerate
 $out | ConvertTo-Json -Depth 8
}catch{@{status='unavailable';reason=$_.Exception.GetBaseException().Message;members=@();enemies=@()} | ConvertTo-Json;exit 2}
finally{if($context){$context.session.Dispose()}}
