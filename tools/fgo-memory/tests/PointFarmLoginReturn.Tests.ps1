#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent
. (Join-Path $lib 'EventPointFarmUnstarted.ps1');. (Join-Path $lib 'EventListStorySkip.ps1');. (Join-Path $lib 'SilverAp.ps1')
$checks=0
function Check($x){if(-not $x){throw 'FAIL'};$script:checks++}
function Reject([scriptblock]$b){try{& $b}catch{$script:checks++;return};throw 'Expected rejection'}
function Clone($x){$x|ConvertTo-Json -Depth 10|ConvertFrom-Json -AsHashtable}
$t=@{versionCode=505;deviceId='test';hostPid=1;hostStartedAt='2026-11-14T00:00:00Z';guestPid=2;guestStartTicks=3};$id=Get-FgoEventStoryProcessIdentity $t
$b=@{QuestId=94164105;Owner=42;Phase=1;ClearCount=4;ChallengeCount=5;Status=0;Entity=100}
$q=@{QuestId=94164105;WarId=9208;Type=5;AfterClear=3;Phase=0;PhaseCount=1;Cost=40;ConsumeType=1;Name='【GUNMA巡り】運動会の組分け会議';Flags=549755813888;TouchType=1;DisplayType=1;RepeatProgress=$b}
$inv=@{Owner=42;Silver=7;Gold=171;Bronze=29;BlueBronze=1;Stone=276;MaxAp=150;CarryAp=0;RecoverAt=1000}
$s=@{warId=9208;activeQuestKind='point-farm';activeQuest=$q;before=$b;pointFarmContext=@{owner=42};partyRouteReceipt=@{questId=94164105;phase=1;owner=42;partyNumber=2;restricted=$false;proof='same-owned-selected-party-and-unchanged-quest-resources-twice';processIdentity=$id;before=$b;inventory=$inv}}
$settings=@{pointMapNavigation=$true;expectedEvent=@{eventId=80639;warId=9208}}
$proof=@{proof='same-owned-idle-map-and-unstarted-routed-repeat-twice';inputSent=0;processIdentity=$id;root=1;map=2;listRoot=3;quest=(Clone $q);progress=(Clone $b);inventory=(Clone $inv)};$proof.progress.Entity=999;$proof.quest.Phase=1
Assert-FgoPointFarmLoginReturn $s $settings $proof $t;Check $true # Native row recreated at daily login; counters/resources remain identical.
foreach($change in @({param($x)$x.progress.ChallengeCount++},{param($x)$x.progress.ClearCount++},{param($x)$x.progress.Owner++},{param($x)$x.inventory.RecoverAt++},{param($x)$x.inventory.Silver--},{param($x)$x.quest.Cost=20},{param($x)$x.quest.QuestId=94164104},{param($x)$x.inputSent=1},{param($x)$x.processIdentity='old'},{param($x)$x.map=0})){$bad=Clone $proof;& $change $bad;Reject {Assert-FgoPointFarmLoginReturn $s $settings $bad $t}}
foreach($change in @({param($x)$x.pending=@{action='input-attempt'}},{param($x)$x.pointMapPending=@{kind='unknown'}},{param($x)$x.battleCompleted=$true},{param($x)$x.partyRouteReceipt.partyNumber=3},{param($x)$x.partyRouteReceipt.before.ClearCount++},{param($x)$x.partyRouteReceipt=$null})){$bad=Clone $s;& $change $bad;Reject {Assert-FgoPointFarmLoginReturn $bad $settings $proof $t}}
"PASS: $checks daily-login interruption checks; no game inputs"
