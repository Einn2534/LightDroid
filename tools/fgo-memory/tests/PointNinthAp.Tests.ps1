#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent
. (Join-Path $lib 'EventPointFarm.ps1');. (Join-Path $lib 'EventListStorySkip.ps1');. (Join-Path $lib 'SilverAp.ps1')
$script:checks=0
function Check($x){if(-not $x){throw 'FAIL'};$script:checks++}
function Reject([scriptblock]$b,[string]$pattern){try{& $b}catch{Check ($_.Exception.GetBaseException().Message -match $pattern);return};throw 'Expected rejection'}
$target=@{deviceId='test';hostPid=1;hostStartedAt='2026-11-14T01:00:00+09:00';guestPid=2;guestStartTicks=3;versionCode=505};$ctx=@{gate=@{QuestId=94164009};owner=42};$source=@{Root=1;Candidates=@(@{Quest=@{QuestId=94164105;Name='unknown efficiency';Cost=40;ConsumeType=1}})}
$script:inv=@{Owner=42;Silver=9;Gold=170;Bronze=28;BlueBronze=1;Stone=276;MaxAp=150;CarryAp=0;RecoverAt=1000};$reader=[pscustomobject]@{};$reader|Add-Member ScriptMethod ReadSilverApInventory {return $script:inv.Clone()};$flow=@{target=$target;reader=$reader}
$script:ap=39;$script:reads=0;$script:source=$source;$script:foreign=$false
function Read-FgoEventSnapshot{$script:reads++;return @{Status='matched';Scene='TerminalSceneComponent';SceneState='Idle';SceneRoot=1;SceneChanging=$false;Widgets=@(@{Type='UILabel';CenterVisible=$true;Text="$($script:ap)/150"})}}
function Assert-FgoPointFarmContext{if($script:foreign){throw 'Main unlocked'};return $script:source}
Reject {Assert-FgoPointNinthAvailableAp $flow @{} $ctx $source} 'AP is insufficient'
Check ($flow.pointApStopProof.observations.Count -eq 2 -and $script:reads -eq 2 -and $flow.pointApStopProof.inputSent -eq 0)
$flow.pointApStopProof=$null;$script:ap=40;$script:reads=0;Assert-FgoPointNinthAvailableAp $flow @{} $ctx $source;Check ($script:reads -eq 1 -and -not $flow.pointApStopProof)
$script:ap=39;$script:foreign=$true;Reject {Assert-FgoPointNinthAvailableAp $flow @{} $ctx $source} 'Main unlocked';Check (-not $flow.pointApStopProof);$script:foreign=$false
$script:inv.Owner=43;Reject {Assert-FgoPointNinthAvailableAp $flow @{} $ctx $source} 'source changed';$script:inv.Owner=42
$cheap=@{Root=1;Candidates=@(@{Quest=@{QuestId=1;Cost=20;ConsumeType=1}},@{Quest=@{QuestId=2;Cost=40;ConsumeType=1}})};Assert-FgoPointNinthAvailableAp $flow @{} $ctx $cheap;Check (-not $flow.pointApStopProof)
$empty=@{Root=1;Candidates=@()};Assert-FgoPointNinthAvailableAp $flow @{} $ctx $empty;Check (-not $flow.pointApStopProof)
"PASS: $script:checks ninth AP checks; no inputs"
