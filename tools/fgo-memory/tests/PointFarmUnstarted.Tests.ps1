#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent
foreach($name in @('EventPolicy.ps1','EventListStorySkip.ps1','EventPointFarmUnstarted.ps1','SilverAp.ps1')){. (Join-Path $lib $name)}
$script:checks=0
function Check($x,$why){if(-not $x){throw "FAIL: $why"};$script:checks++}
function Reject([scriptblock]$body,$pattern){try{& $body}catch{Check ($_.Exception.GetBaseException().Message -match $pattern) $_.Exception.Message;return};throw "Expected $pattern"}
function Clone($x){$x|ConvertTo-Json -Depth 12|ConvertFrom-Json -AsHashtable}
$settings=@{pointMapNavigation=$true;expectedEvent=@{warId=9208;eventId=80639}}
$target=@{versionCode=505;deviceId='test';hostPid=10;hostStartedAt='2026-11-13T14:00:00+09:00';guestPid=11;guestStartTicks=22}
$progress=@{QuestId=94164104;Owner=42;Phase=1;ClearCount=1;ChallengeCount=1;Status=0;Entity=50}
$quest=@{QuestId=94164104;WarId=9208;Name='dragon';Type=5;AfterClear=3;Phase=0;PhaseCount=1;Cost=40;ConsumeType=1;TouchType=1;DisplayType=1;Flags=0;Row=@{Info=60;Entity=61};RepeatProgress=(Clone $progress)}
$state=@{warId=9208;activeQuestKind='point-farm';activeQuest=$quest;before=(Clone $progress);pending=@{action='input-attempt';data=@{kind='quest';questId=94164104;phase=1}};pointFarmContext=@{owner=42}}
$script:current=Clone $progress;$script:mapQuest=Clone $quest;$script:mapQuest.Phase=1
$script:map=@{InputEnabled=$true;ListInputEnabled=$false;Root=10;ListRoot=11;Map=12;Spots=@(@{Quests=@($script:mapQuest)})}
$script:ui=@{Status='matched';Scene='TerminalSceneComponent';SceneState='Idle';SceneChanging=$false;SceneRoot=10;Widgets=@()}
$script:story=@{Active=$false;Manager=40;SceneRoot=10}
$reader=[pscustomobject]@{}
$reader|Add-Member ScriptMethod ReadSilverApInventory {return @{Owner=42;Silver=10;Gold=168;Bronze=27;BlueBronze=1;Stone=273;MaxAp=150;CarryAp=0;RecoverAt=1000}}
$reader|Add-Member ScriptMethod ReadEventProgress {return $script:current}
$flow=@{reader=$reader;target=$target}
function Assert-FgoPointMapRuntime{}
function Assert-FgoPointFarmContext{return @{Root=10;ListRoot=11;Map=12}}
function Read-FgoPointMap{return $script:map}
function Read-FgoEventSnapshot{return $script:ui}
function Read-FgoEventStory{return $script:story}
function Send-FgoFlowTap{throw 'NO INPUT IN TESTS'}
$proof=Confirm-FgoPointFarmUnstartedQuest $flow $settings $state 1 {}
Check ($proof.inputSent -eq 0 -and $state.pending -and $state.activeQuest) 'two-pass proof sends no input and does not mutate state'
foreach($change in @({param($s)$s.activeQuestKind='main'},{param($s)$s.activeQuest.QuestId=94164103},{param($s)$s.pending.data.kind='support'},{param($s)$s.pending.data.phase=2},{param($s)$s.battleCompleted=$true},{param($s)$s.battleEnded=$true},{param($s)$s.mapPartyStartPending=@{questId=94164104}},{param($s)$s.before.ChallengeCount++},{param($s)$s.before.Owner=43},{param($s)$s.activeQuest.Cost=0})){
 $bad=Clone $state;& $change $bad;Reject {Confirm-FgoPointFarmUnstartedQuest $flow $settings $bad 1 {}} 'No supported|pending|baseline|progress'
}
foreach($field in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){$bad=Clone $proof;$bad.progress[$field]++;Reject {Assert-FgoPointFarmUnstartedProof $state $settings $bad $target} 'may have started'}
$script:current.ChallengeCount++
Reject {Confirm-FgoPointFarmUnstartedQuest $flow $settings $state 1 {}} 'may have started'
$script:current=Clone $progress;$script:story.Active=$true
Reject {Confirm-FgoPointFarmUnstartedQuest $flow $settings $state 1 {}} 'covered|story'
$script:story.Active=$false;$script:map.InputEnabled=$false
Reject {Confirm-FgoPointFarmUnstartedQuest $flow $settings $state 1 {}} 'ready owned map'
$script:map.InputEnabled=$true;$script:ui.Widgets=@(@{Type='UILabel';CenterVisible=$true;PanelDepth=50;Text='APを回復'})
Reject {Confirm-FgoPointFarmUnstartedQuest $flow $settings $state 1 {}} 'covered'
$script:ui.Widgets=@();$script:mapQuest.Row.Info++
Reject {Confirm-FgoPointFarmUnstartedQuest $flow $settings $state 1 {}} 'native source'
foreach($file in @((Join-Path $lib 'EventPointFarmUnstarted.ps1'),(Join-Path $lib '../../scripts/Start-FgoEventMain.ps1'))){$t=$null;$e=$null;$null=[Management.Automation.Language.Parser]::ParseFile($file,[ref]$t,[ref]$e);Check (-not $e) 'PowerShell parse'}
@{status='passed';checks=$script:checks;gameInputs=0}|ConvertTo-Json
