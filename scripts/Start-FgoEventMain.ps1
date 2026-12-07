#requires -Version 7
[CmdletBinding()]
param([string]$ConfigPath,[ValidateRange(1,2147483647)][int]$WarId,[switch]$Inspect,[switch]$PrepareOnly,[switch]$PreparePartyOnly,[switch]$Launch,[switch]$RetryFailedQuest,[switch]$Farm,[switch]$Raid,[ValidateRange(1,500)][int]$MaxRuns,[switch]$Continuous,[switch]$UseSilverApples,[switch]$UseGoldApples,[ValidateRange(1,100)][int]$GoldAppleLimit,[string]$GoldRecoveryId)
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;$lib=Join-Path $repo 'tools/fgo-memory'
foreach($name in @('FlowRuntime.ps1','FlowCommand.ps1','FlowNavigation.ps1','BattleReadyWait.ps1','Start-FgoAutomationSession.ps1','EventPolicy.ps1','EventNavigation.ps1','EventMapNavigation.ps1','EventMapBattle.ps1','EventMapRewards.ps1','EventMapMissionScroll.ps1','EventMapMissionFilter.ps1','EventMapMissions.ps1','EventMissionServantReward.ps1','EventMapMissionQuests.ps1','EventMapSupport.ps1','EventMapParty.ps1','EventMapStory.ps1','EventMapClearReward.ps1','EventTerminalRewards.ps1','EventBattle.ps1','SilverAp.ps1')){. (Join-Path $lib $name)}
if($Raid){$Farm=$true}
$root=Join-Path $repo 'artifacts/runtime/fgo-event-main';$stopPath=Join-Path $root 'stop-requested';$statePath=Join-Path $root 'state.json'
if($Farm){$root=Join-Path $repo 'artifacts/runtime/fgo-quest-farm';$stopPath=Join-Path $root 'stop-requested';$statePath=Join-Path $root 'state.json'}
if($Raid){$root=Join-Path $repo 'artifacts/runtime/fgo-king-raid';$stopPath=Join-Path $root 'stop-requested';$statePath=Join-Path $root 'state.json'}
$runPath='runs/'+[guid]::NewGuid().ToString('N')
$dir=Join-Path $root $runPath
$timer=[Diagnostics.Stopwatch]::StartNew();$ctx=$null;$locked=$false;$mutex=[Threading.Mutex]::new($false,'Local\LightDroid-FgoFlow')
$state=@{schemaVersion=1;status='starting';warId=0;completedPhases=0;activeQuest=$null;pending=$null;waveReceipts=@();evidence=$dir;continuous=[bool]$Continuous;useSilverApples=[bool]$UseSilverApples;silverApplesUsed=0;workerPid=$PID;workerStartedAt=(Get-Process -Id $PID).StartTime.ToUniversalTime().ToString('o')}
$stage='configuration';$settings=$null;$completed=0;$resumeHand=$null
. (Join-Path $lib 'EventFailureDetails.ps1')
. (Join-Path $lib 'BattleRuntime500.ps1')
. (Join-Path $lib 'EventFixedFarmAp.ps1')
. (Join-Path $lib 'EventEleventhStorySkip.ps1')
. (Join-Path $lib 'EventListStorySkip.ps1')
. (Join-Path $lib 'EventPointMap.ps1')
. (Join-Path $lib 'EventMapIoriParty.ps1')
. (Join-Path $lib 'EventTenthIoriParty.ps1')
. (Join-Path $lib 'EventTenthIoriBattle.ps1')
. (Join-Path $lib 'EventMapNpcSupport.ps1')
. (Join-Path $lib 'EventTerminalLandExperience.ps1')
. (Join-Path $lib 'EventFemaleMissionRoute.ps1')
. (Join-Path $lib 'EventMachineMissionRoute.ps1')
. (Join-Path $lib 'EventMachineMissionCamera.ps1')
. (Join-Path $lib 'EventMaleMissionRoute.ps1')
. (Join-Path $lib 'EventMaleMissionCamera.ps1')
. (Join-Path $lib 'EventMaleMissionQuests.ps1')
. (Join-Path $lib 'EventHumanoidMissionQuests.ps1')
. (Join-Path $lib 'EventHumanoidMissionRoute.ps1')
. (Join-Path $lib 'EventHumanoidMissionCamera.ps1')
. (Join-Path $lib 'EventHumanoidMissionMain.ps1')
. (Join-Path $lib 'EventMissionEfficiency.ps1')
. (Join-Path $lib 'EventKingMission.ps1')
. (Join-Path $lib 'EventKingMissionQuests.ps1')
. (Join-Path $lib 'EventKingMissionRoute.ps1')
. (Join-Path $lib 'EventKingMissionCamera.ps1')
. (Join-Path $lib 'EventKingMissionStatusCamera.ps1')
. (Join-Path $lib 'EventKingMissionMain.ps1')
. (Join-Path $lib 'EventTerminalKingGold.ps1')
. (Join-Path $lib 'EventMapMainCamera.ps1')
. (Join-Path $lib 'EventKandaSupportEntry.ps1')
. (Join-Path $lib 'EventKandaPartyItems.ps1')
. (Join-Path $lib 'EventEleventhMapRecenter.ps1')
. (Join-Path $lib 'EventClearMissionScroll.ps1')
. (Join-Path $lib 'EventMapBannerCamera.ps1')
. (Join-Path $lib 'EventRequiredDefense.ps1')
. (Join-Path $lib 'EventRequiredDefenseRoute.ps1')
. (Join-Path $lib 'EventRequiredDefenseCamera.ps1')
. (Join-Path $lib 'EventRequiredDefenseStory.ps1')
. (Join-Path $lib 'EventLaterDefense.ps1')
. (Join-Path $lib 'EventLaterDefenseRoute.ps1')
. (Join-Path $lib 'EventLaterDefenseCamera.ps1')
. (Join-Path $lib 'EventLaterDefenseStory.ps1')
. (Join-Path $lib 'EventLaterDefenseMain.ps1')
. (Join-Path $lib 'EventTerminalDefenseBone.ps1')
. (Join-Path $lib 'EventTerminalLaterDefenseFluid.ps1')
. (Join-Path $lib 'EventTerminalTerritoryBell.ps1')
. (Join-Path $lib 'EventTerminalInterludeCrown.ps1')
. (Join-Path $lib 'EventTerminalTerritoryStake.ps1')
. (Join-Path $lib 'EventTerminalTerritorySeed.ps1')
. (Join-Path $lib 'EventTerminalTerritoryIce.ps1')
. (Join-Path $lib 'EventMapMainQuest.ps1')
. (Join-Path $lib 'EventTerminalExtraDefenseFluid.ps1')
. (Join-Path $lib 'EventTerminalLaterDefenseBone.ps1')
. (Join-Path $lib 'EventTerminalInterludeFeather.ps1')
. (Join-Path $lib 'EventMapUnstartedMain.ps1')
. (Join-Path $lib 'EventMachineMissionQuests.ps1')
. (Join-Path $lib 'EventMachineMissionUnstarted.ps1')
. (Join-Path $lib 'EventRequiredMissionRoute.ps1')
. (Join-Path $lib 'EventTerminalMissionSilver.ps1')
. (Join-Path $lib 'EventTerminalMaleSilver.ps1')
. (Join-Path $lib 'EventTerminalLandQp.ps1')
. (Join-Path $lib 'EventTerminalInterludeSeed.ps1')
. (Join-Path $lib 'EventTerminalInterludeThread.ps1')
. (Join-Path $lib 'EventTerminalSeventhStone.ps1')
. (Join-Path $lib 'EventTerminalNinthStone.ps1')
. (Join-Path $lib 'EventTerminalTwelfthStone.ps1')
. (Join-Path $lib 'EventDefenseNotice.ps1')
. (Join-Path $lib 'EventDefenseCompletionNotice.ps1')
. (Join-Path $lib 'EventDefenseBothGroupsNotice.ps1')
. (Join-Path $lib 'EventDefenseLaterNotice.ps1')
. (Join-Path $lib 'EventTerritoryReleaseNotice.ps1')
$eventTarget=$null
$sentButtons=[Collections.Generic.HashSet[string]]::new();$storyInputs=[Collections.Generic.HashSet[string]]::new()
$interruptedQuests=[Collections.Generic.HashSet[string]]::new()
$sentCommonNotices=[Collections.Generic.HashSet[string]]::new()
function Save-EventState {
 $destination=if($PrepareOnly){Join-Path $dir 'prepared-state.json'}else{$statePath}
 $script:state.updatedAt=[DateTimeOffset]::UtcNow.ToString('o');$temp=$destination+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
 $script:state|ConvertTo-Json -Depth 9|Set-Content -LiteralPath $temp -Encoding utf8
 $until=[DateTimeOffset]::UtcNow.AddSeconds(2)
 do{
  try{[IO.File]::Move($temp,$destination,$true);return}catch{
   # On Windows a reader can hold the old checkpoint without sharing delete.
   $ioError=$_.Exception.GetBaseException()
   if($ioError.HResult -notin @(0x80070005,0x80070020,0x80070021) -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 100
  }
 }while($true)
}
function Check-EventLimit {
 if(-not $Inspect -and (Test-Path -LiteralPath $stopPath)){throw 'Event stop was requested'}
 if(-not $Continuous -and $settings -and $timer.Elapsed.TotalSeconds -ge $settings.timeoutSeconds){throw 'Event run reached timeoutSeconds'}
}
function Record-Event([string]$Name,$Data){
 $eventState=$script:state
 $eleventhSkipHeld=if($Name -ceq 'input-confirmed' -and $eventState.pending.data.eleventhSkip){$eventState.pending}else{$null}
 $listSkipHeld=if($Name -ceq 'list-story-skip-confirmed'){$eventState.listStorySkipPending}else{$null}
 $pointMapHeld=if($Name -ceq 'point-map-input-confirmed'){$eventState.pointMapPending}else{$null}
 $pointNpcHeld=if($Name -ceq 'point-npc-party-input-confirmed'){$eventState.pointNpcPending}else{$null}
 $routeSwitchHeld=if($Name -ceq 'party-route-switch-confirmed'){$eventState.partyRouteSwitchPending}else{$null}
 $routeAutoHeld=if($Name -ceq 'map-iori-auto-confirmed' -and $settings.partyRouting){@{pending=$eventState.mapIoriConfirmPending;receipt=$eventState.partyAutoReceipt}}else{$null}
 $pointFarmHeld=if($Name -ceq 'point-farm-context-retired'){$eventState.pointFarmContext}else{$null}
 $pointUnstartedHeld=if($Name -cin @('point-map-main-unstarted-confirmed','point-farm-unstarted-confirmed','point-farm-login-return-confirmed')){@{activeQuest=$eventState.activeQuest;before=$eventState.before;pending=$eventState.pending;partyRouteReceipt=$eventState.partyRouteReceipt}}else{$null}
 if(($Name -ceq 'input-attempt' -and $Data.eleventhSkip) -or $eleventhSkipHeld){Assert-FgoEleventhStorySkipJournal $eventState $settings $Name $Data $ctx}
 if($Name -cin @('mission-clear-scroll-input-attempt','mission-clear-scroll-input-confirmed')){Assert-FgoClearMissionScrollJournal $eventState $settings $Name $Data}
 $clearScrollHeld=if($Name -ceq 'mission-clear-scroll-input-confirmed'){$eventState.missionClearScrollPending}else{$null}
 $kingSortieHeld=if($Name -ceq 'mission-quest-progress-confirmed' -and $Data.missionId -eq 80632008){$eventState.missionQuestPending}else{$null}
 $kingRouteHeld=if($Name -ceq 'mission-route-input-confirmed' -and $eventState.missionRouteContext.objective.MissionId -eq 80632008){$eventState.missionRoutePending}else{$null}
 $kingGoldHeld=if($Name -ceq 'terminal-king-gold-confirmed'){$eventState.terminalKingGoldPending}else{$null}
 $twelfthAutoHeld=if($Name -ceq 'twelfth-iori-auto-confirmed'){$eventState.twelfthIoriAutoPending}else{$null}
 $twelfthStoneHeld=if($Name -ceq 'terminal-twelfth-stone-confirmed'){$eventState.terminalTwelfthStonePending}else{$null}
 if($Name -cin @('twelfth-iori-auto-input-attempt','twelfth-iori-auto-confirmed')){Assert-FgoTwelfthIoriJournal $eventState $settings $Name $Data}
 if($Name -cin @('terminal-king-gold-input-attempt','terminal-king-gold-confirmed')){Assert-FgoTerminalKingGoldJournal $eventState $settings $Name $Data}
 if(($Name -ceq 'mission-route-planned' -and $Data.objective.MissionId -eq 80632008) -or ($Name -cin @('mission-route-input-attempt','mission-route-input-confirmed') -and $eventState.missionRouteContext.objective.MissionId -eq 80632008)){Assert-FgoKingMissionRouteJournal $eventState $settings $Name $Data}
 if(($Name -ceq 'mission-quest-planned' -and $Data.objective.MissionId -eq 80632008) -or ($Name -ceq 'mission-quest-progress-confirmed' -and $Data.missionId -eq 80632008)){Assert-FgoKingMissionJournal $eventState $settings $Name $Data}
 if($Name -ceq 'king-mission-zero-baseline'){
  Assert-FgoKingMissionZeroBaseline $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending -or $eventState.before.Owner -ne $Data.objectives['94162808'].Owner){throw 'King baseline has no unique current user context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents king baseline'}}
 }
 if($Name -ceq 'eleventh-map-recenter-confirmed'){Assert-FgoEleventhMapRecenterJournal $eventState $settings $Data}
 if($Name -ceq 'tenth-iori-skill-closed-uncommitted'){Assert-FgoTenthIoriCancelledProof $eventState $settings.expectedEvent $Data}
 if($Name -cin @('tenth-iori-auto-input-attempt','tenth-iori-auto-confirmed')){Assert-FgoTenthIoriJournal $eventState $settings $Name $Data}
 if($Name -ceq 'territory-release-notice-input-attempt'){
  Assert-FgoTerritoryReleaseIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending -or $eventState.requiredDefenseRoute -or $eventState.laterDefenseRoute -or $eventState.missionRouteContext){throw 'Territory release notice has no unique navigation context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents territory release input'}}
  foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key){throw 'Territory release notice has another saved baseline'}}
 }
 if($Name -ceq 'territory-release-notice-confirmed'){
  $held=$eventState.territoryReleaseNoticePending;Assert-FgoTerritoryReleaseIntent $held
  if($eventState.activeQuest -or $eventState.pending -or $eventState.requiredDefenseRoute -or $eventState.laterDefenseRoute -or $eventState.missionRouteContext -or $Data.owner -ne $held.source.Owner -or $Data.root -ne $held.source.Root -or $Data.dialog -ne $held.source.Dialog -or $Data.proof -cne 'owned-territory-release-notice-closed-completed-ninth-act-unchanged-inventory-and-event-return-twice' -or $Data.inputSent -ne 0){throw 'Territory release confirmation has no matching input'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $key -cne 'territoryReleaseNoticePending' -and $null -ne $eventState[$key]){throw 'Another pending action prevents territory release confirmation'}}
  foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($held.before.$key -ne $eventState.before.$key){throw 'Territory release confirmation has another saved baseline'}}
 }
 if($Name -cin @('terminal-territory-bell-input-attempt','terminal-territory-bell-confirmed')){Assert-FgoTerminalTerritoryBellJournal $eventState $settings $Name $Data}
 if($Name -cin @('terminal-interlude-crown-input-attempt','terminal-interlude-crown-confirmed')){Assert-FgoTerminalInterludeCrownJournal $eventState $settings $Name $Data}
 if($Name -cin @('terminal-territory-stake-input-attempt','terminal-territory-stake-confirmed')){Assert-FgoTerminalTerritoryStakeJournal $eventState $settings $Name $Data}
 if($Name -cin @('terminal-territory-seed-input-attempt','terminal-territory-seed-confirmed')){Assert-FgoTerminalTerritorySeedJournal $eventState $settings $Name $Data}
 if($Name -cin @('terminal-territory-ice-input-attempt','terminal-territory-ice-confirmed')){Assert-FgoTerminalTerritoryIceJournal $eventState $settings $Name $Data}
 if($Name -cin @('terminal-extra-defense-fluid-input-attempt','terminal-extra-defense-fluid-confirmed')){Assert-FgoExtraDefenseFluidJournal $eventState $settings $Name $Data}
 if($Name -ceq 'event-battle-verified' -and $settings.navigationType -ceq 'map' -and $eventState.activeQuestKind -ceq 'main' -and $eventState.activeQuest.QuestId -eq 94162503){
  if($Data.questId -ne 94162503 -or $Data.phase -ne 1 -or $Data.owner -ne $eventState.before.Owner -or -not $eventState.before.Owner -or -not $Data.root -or -not $Data.data -or -not $Data.environment -or $Data.proof -cne 'same-live-owned-battle-quest-and-phase-twice'){throw 'Entered optional defense battle receipt changed owner or identity'}
 }
 if(($Name -ceq 'mission-quest-planned' -and $Data.objective.MissionId -eq 80632007) -or ($Name -ceq 'mission-quest-progress-confirmed' -and $Data.missionId -eq 80632007)){Assert-FgoHumanoidMissionJournal $eventState $settings $Name $Data}
 if($Name -clike 'later-defense-*'){Update-FgoLaterDefenseJournal $eventState $settings $Name $Data}
 if($Name -ceq 'defense-later-release-notice-input-attempt'){
  Assert-FgoDefenseLaterNoticeIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending -or $eventState.requiredDefenseRoute -or $eventState.missionRouteContext){throw 'Later defense notice has no unique navigation context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents later defense notice input'}}
  foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key){throw 'Later defense notice has another saved baseline'}}
 }
 if($Name -ceq 'defense-later-release-notice-confirmed'){
  $held=$eventState.defenseLaterNoticePending;Assert-FgoDefenseLaterNoticeIntent $held
  if($eventState.activeQuest -or $eventState.pending -or $Data.owner -ne $held.source.Owner -or $Data.root -ne $held.source.Root -or $Data.dialog -ne $held.source.Dialog -or $Data.proof -cne 'same-owned-later-defense-release-notice-closed-and-completed-interlude-and-unchanged-resources-and-event-return-twice' -or $Data.inputSent -ne 0){throw 'Later defense notice confirmation has no matching input'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $key -cne 'defenseLaterNoticePending' -and $null -ne $eventState[$key]){throw 'Another pending action prevents later defense notice confirmation'}}
 }
 if($Name -ceq 'terminal-interlude-feather-input-attempt'){
  Assert-FgoTerminalFeatherIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending -or $eventState.requiredDefenseRoute -or $eventState.missionRouteContext){throw 'Feather display has no unique completed interlude context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents feather display input'}}
  foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key){throw 'Feather display has another saved baseline'}}
 }
 if($Name -ceq 'terminal-interlude-feather-confirmed'){
  $held=$eventState.terminalInterludeFeatherPending;Assert-FgoTerminalFeatherIntent $held
  if($eventState.activeQuest -or $eventState.pending -or $Data.objectId -ne 6501 -or $Data.count -ne 2 -or $Data.owner -ne $held.owner.Owner -or $Data.inputSent -ne 0 -or $Data.proof -cne 'owned-feather-display-closed-unchanged-inventory-and-completed-interlude-and-defense-return-twice'){throw 'Feather display confirmation has no matching input'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $key -cne 'terminalInterludeFeatherPending' -and $null -ne $eventState[$key]){throw 'Another pending action prevents feather display confirmation'}}
 }
 if($Name -ceq 'defense-both-groups-notice-input-attempt'){
  Assert-FgoDefenseBothGroupsNoticeIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending -or $eventState.requiredDefenseRoute -or $eventState.missionRouteContext){throw 'Defense completion notice has no unique navigation context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents completion notice input'}}
  foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key){throw 'Defense completion notice has another saved baseline'}}
 }
 if($Name -ceq 'defense-both-groups-notice-confirmed'){
  $held=$eventState.defenseBothGroupsNoticePending;Assert-FgoDefenseBothGroupsNoticeIntent $held
  if($eventState.activeQuest -or $eventState.pending){throw 'Defense completion notice confirmation conflicts with quest input'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $key -cne 'defenseBothGroupsNoticePending' -and $null -ne $eventState[$key]){throw 'Another pending action prevents completion notice confirmation'}}
  if($Data.owner -ne $held.source.Owner -or $Data.root -ne $held.source.Root -or $Data.dialog -ne $held.source.Dialog -or $Data.proof -cne 'same-owned-both-groups-defense-completion-notice-closed-and-unchanged-resources-and-event-return-twice' -or $Data.inputSent -ne 0){throw 'Defense completion notice confirmation has no matching input'}
 }
 if($Name -ceq 'defense-completion-notice-input-attempt'){
  Assert-FgoDefenseCompletionNoticeIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending -or $eventState.requiredDefenseRoute -or $eventState.missionRouteContext){throw 'Defense completion notice has no unique navigation context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents completion notice input'}}
  foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key){throw 'Defense completion notice has another saved baseline'}}
 }
 if($Name -ceq 'defense-completion-notice-confirmed'){
  $held=$eventState.defenseCompletionNoticePending;Assert-FgoDefenseCompletionNoticeIntent $held
  if($eventState.activeQuest -or $eventState.pending){throw 'Defense completion notice confirmation conflicts with quest input'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $key -cne 'defenseCompletionNoticePending' -and $null -ne $eventState[$key]){throw 'Another pending action prevents completion notice confirmation'}}
  if($Data.owner -ne $held.source.Owner -or $Data.root -ne $held.source.Root -or $Data.dialog -ne $held.source.Dialog -or $Data.proof -cne 'same-owned-two-defense-completion-notice-closed-and-unchanged-resources-and-event-return-twice' -or $Data.inputSent -ne 0){throw 'Defense completion notice confirmation has no matching input'}
 }
 if($Name -ceq 'terminal-later-defense-bone-input-attempt'){
  Assert-FgoTerminalLaterDefenseBoneIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending -or $eventState.laterDefensePending.member.QuestId -notin @(94162506) -or $Data.defense.member.QuestId -ne $eventState.laterDefensePending.member.QuestId -or $eventState.laterDefenseRoute){throw 'Bone display has no unique completed defense context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $key -cne 'laterDefensePending' -and $null -ne $eventState[$key]){throw 'Another pending action prevents bone display input'}}
  Assert-FgoLaterDefenseContextSame $eventState.laterDefensePending.context $Data.defense.context
  foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Data.defense.before.$key -ne $eventState.before.$key -or $Data.defense.before.$key -ne $eventState.laterDefensePending.before.$key){throw 'Bone display has another saved baseline'}}
  foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Data.target.$key -cne [string]$eventState.laterDefensePending.target.$key){throw 'Bone display session changed'}}
 }
 if($Name -ceq 'terminal-later-defense-bone-confirmed'){
  $held=$eventState.terminalLaterDefenseBonePending;Assert-FgoTerminalLaterDefenseBoneIntent $held
  if($eventState.activeQuest -or $eventState.pending -or $eventState.laterDefensePending.member.QuestId -notin @(94162506) -or $held.defense.member.QuestId -ne $eventState.laterDefensePending.member.QuestId -or $Data.objectId -ne 6516 -or $Data.count -ne 3 -or $Data.owner -ne $held.owner.Owner -or $Data.inputSent -ne 0 -or $Data.proof -cne 'owned-bone-display-closed-unchanged-inventory-and-distinct-needed-later-defense-return-twice'){throw 'Bone display confirmation has no matching input'}
 }
 if($Name -ceq 'terminal-later-defense-fluid-input-attempt'){
  Assert-FgoTerminalLaterDefenseFluidIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending -or $eventState.laterDefensePending.member.QuestId -notin @(94162504) -or $Data.defense.member.QuestId -ne $eventState.laterDefensePending.member.QuestId -or $eventState.laterDefenseRoute){throw 'Fluid display has no unique completed defense context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $key -cne 'laterDefensePending' -and $null -ne $eventState[$key]){throw 'Another pending action prevents bone display input'}}
  Assert-FgoLaterDefenseContextSame $eventState.laterDefensePending.context $Data.defense.context
  foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Data.defense.before.$key -ne $eventState.before.$key -or $Data.defense.before.$key -ne $eventState.laterDefensePending.before.$key){throw 'Fluid display has another saved baseline'}}
  foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Data.target.$key -cne [string]$eventState.laterDefensePending.target.$key){throw 'Fluid display session changed'}}
 }
 if($Name -ceq 'terminal-later-defense-fluid-confirmed'){
  $held=$eventState.terminalLaterDefenseFluidPending;Assert-FgoTerminalLaterDefenseFluidIntent $held
  if($eventState.activeQuest -or $eventState.pending -or $eventState.laterDefensePending.member.QuestId -notin @(94162504) -or $held.defense.member.QuestId -ne $eventState.laterDefensePending.member.QuestId -or $Data.objectId -ne 6530 -or $Data.count -ne 3 -or $Data.owner -ne $held.owner.Owner -or $Data.inputSent -ne 0 -or $Data.proof -cne 'owned-fluid-display-closed-unchanged-inventory-and-distinct-needed-later-defense-return-twice'){throw 'Fluid display confirmation has no matching input'}
 }
 if($Name -ceq 'terminal-defense-bone-input-attempt'){
  Assert-FgoTerminalDefenseBoneIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending -or $eventState.requiredDefensePending.member.QuestId -notin @(94162500,94162501) -or $Data.defense.member.QuestId -ne $eventState.requiredDefensePending.member.QuestId -or $eventState.requiredDefenseRoute){throw 'Bone display has no unique completed defense context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $key -cne 'requiredDefensePending' -and $null -ne $eventState[$key]){throw 'Another pending action prevents bone display input'}}
  Assert-FgoRequiredDefenseContextSame $eventState.requiredDefensePending.context $Data.defense.context
  foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Data.defense.before.$key -ne $eventState.before.$key -or $Data.defense.before.$key -ne $eventState.requiredDefensePending.before.$key){throw 'Bone display has another saved baseline'}}
  foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Data.target.$key -cne [string]$eventState.requiredDefensePending.target.$key){throw 'Bone display session changed'}}
 }
 if($Name -ceq 'terminal-defense-bone-confirmed'){
  $held=$eventState.terminalDefenseBonePending;Assert-FgoTerminalDefenseBoneIntent $held
  if($eventState.activeQuest -or $eventState.pending -or $eventState.requiredDefensePending.member.QuestId -notin @(94162500,94162501) -or $held.defense.member.QuestId -ne $eventState.requiredDefensePending.member.QuestId -or $Data.objectId -ne 6516 -or $Data.count -ne 3 -or $Data.owner -ne $held.owner.Owner -or $Data.inputSent -ne 0 -or $Data.proof -cne 'owned-bone-display-closed-unchanged-inventory-and-distinct-first-defense-return-twice'){throw 'Bone display confirmation has no matching input'}
 }
 if($Name -ceq 'required-defense-route-planned'){
  Assert-FgoRequiredDefenseRouteIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending -or $eventState.requiredDefenseRoute -or $eventState.missionRouteContext){throw 'Required defense route has no unique navigation context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents required defense planning'}}
 }
 if($Name -ceq 'required-defense-route-input-attempt'){
  Assert-FgoRequiredDefenseRouteInput $Data $eventState.requiredDefenseRoute
  if($eventState.activeQuest -or $eventState.pending){throw 'Required defense movement conflicts with a quest'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents required defense movement'}}
 }
 if($Name -ceq 'required-defense-route-confirmed'){
  $held=$eventState.requiredDefenseRoutePending;$wanted=if($held.kind -ceq 'defense-map-camera'){'same-owned-required-defense-camera-direction-and-projection-twice'}else{'same-owned-required-defense-move-destination-twice'}
  if(-not $held -or $Data.kind -cne $held.kind -or $Data.groupId -ne 94162301 -or $Data.questId -ne $eventState.requiredDefenseRoute.member.QuestId -or $Data.questId -ne $held.questId -or $Data.proof -cne $wanted -or $Data.inputSent -ne 0){throw 'Required defense movement confirmation has no matching input'}
 }
 if($Name -ceq 'required-defense-quest-planned'){
  $route=$eventState.requiredDefenseRoute;Assert-FgoRequiredDefenseRouteIntent $route
  if($Data.kind -cne 'required-defense' -or $eventState.requiredDefensePending -or $eventState.pending -or $eventState.activeQuestKind -cne 'required-defense' -or $eventState.activeQuest.QuestId -ne $route.member.QuestId -or $Data.member.QuestId -ne $route.member.QuestId){throw 'Required defense sortie has no unique route'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents required defense sortie planning'}}
  Assert-FgoRequiredDefenseContextSame $route.context $Data.context
  $selected=Get-FgoRequiredDefenseQuestSelection @{WarId=9206;EventId=80632;Terminal=@{InputEnabled=$true};Quests=@($eventState.activeQuest)} $settings.expectedEvent $Data.context $Data.member
  foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key -or $Data.before.$key -ne $selected.before.$key){throw 'Required defense baseline changed before planning'}}
  foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Data.target.$key -cne [string]$route.target.$key){throw 'Required defense sortie session changed'}}
 }
 if($Name -ceq 'required-defense-progress-confirmed'){
  $held=$eventState.requiredDefensePending
  if(-not $held -or $eventState.activeQuest -or $eventState.pending -or $Data.groupId -ne 94162301 -or $Data.questId -ne $held.member.QuestId -or $Data.owner -ne $held.context.owner -or $Data.count -ne $held.context.count+1 -or $Data.count -gt 2 -or $Data.target -ne 2 -or $Data.proof -cne 'same-owned-defense-group-and-single-distinct-first-clear-increment-twice' -or $Data.inputSent -ne 0){throw 'Required defense progress has no matching completed sortie'}
  Assert-FgoRequiredDefenseContextSame $held.context $Data.context -ChangingQuestId $Data.questId
  $done=@($Data.context.progress|Where-Object QuestId -eq $Data.questId)
  if($done.Count -ne 1 -or $done[0].Owner -ne $Data.owner -or $done[0].Phase -ne 1 -or $done[0].ClearCount -ne 1 -or $done[0].ChallengeCount -ne 1 -or $done[0].Status -ne 0 -or $Data.context.count -ne $Data.count){throw 'Required defense progress lacks its distinct clear'}
 }
 if($Name -ceq 'defense-notice-input-attempt'){
  Assert-FgoDefenseNoticeIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending){throw 'Defense notice has no unique input context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending input prevents defense notice close'}}
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key){throw 'Defense notice has a different saved completion'}}
 }
 if($Name -ceq 'defense-notice-confirmed'){
  $held=$eventState.defenseNoticePending
  if(-not $held -or $Data.owner -ne $held.source.Owner -or $Data.root -ne $held.source.Root -or $Data.dialog -ne $held.source.Dialog -or $Data.proof -cne 'same-owned-defense-notice-closed-and-unchanged-resources-and-event-return-twice' -or $Data.inputSent -ne 0){throw 'Defense notice confirmation has no matching input'}
 }
 if($Name -ceq 'common-notice-successor-confirmed'){
  $noticeParts=@($eventState.noticePending.identity|ConvertFrom-Json)
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.before.QuestId -ne 94162307 -or -not $eventState.before.Owner -or $eventState.noticePending.kind -cne 'common-notice' -or $eventState.noticePending.noticeKind -cne 'image' -or $noticeParts.Count -ne 8 -or -not $Data.root -or $Data.root -ne $noticeParts[0] -or -not $Data.source.Entity){throw 'Login successor has no supported event context'}
  if(-not $eventState.noticePending -or $eventState.noticePending.identity -cne $Data.identity -or $Data.owner -ne $eventState.before.Owner -or $Data.source.Owner -ne $Data.owner -or $Data.source.Root -ne $Data.root -or $Data.source.Message -cne (Get-FgoDefenseReleaseMessage) -or $Data.proof -cne 'same-session-logged-login-close-and-owned-defense-tutorial-successor-twice' -or $Data.inputSent -ne 0){throw 'Login successor confirmation has no matching pending input'}
  if($eventState.activeQuest -or $eventState.pending){throw 'Login successor conflicts with an active quest'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $key -cne 'noticePending' -and $null -ne $eventState[$key]){throw 'Another pending input prevents login successor confirmation'}}
 }
 if($Name -ceq 'mission-substitution-input-attempt'){
  $claim=$eventState.missionPending
  Assert-FgoMission96SubstitutionIntent $Data $claim.mission ([ulong]$Data.source.Owner)
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $claim.kind -cne 'mission-claim' -or $claim.substitution -or $claim.resultClose -or $claim.rewardEffect -or $eventState.pending -or $eventState.activeQuest -or ($eventState.before.Owner -and $Data.source.Owner -ne $eventState.before.Owner)){throw 'Substitution has no unique pending mission claim'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $key -cne 'missionPending' -and $null -ne $eventState[$key]){throw 'Another pending action prevents substitution notice input'}}
 }
 if($Name -ceq 'mission-substitution-confirmed'){
  $sub=$eventState.missionPending.substitution
  Assert-FgoMission96SubstitutionIntent $sub $eventState.missionPending.mission ([ulong]$Data.owner)
  if(-not $sub -or $Data.kind -cne 'mission96-substitution' -or $Data.missionId -ne 80632096 -or $Data.owner -ne $sub.source.Owner -or $Data.root -ne $sub.source.Root -or $Data.manager -ne $sub.source.Manager -or $Data.row -ne $sub.source.Row -or $Data.proof -cne 'owned-substitution-notice-closed-and-mission-received-twice' -or $Data.inputSent -ne 0){throw 'Substitution confirmation has no matching saved input'}
 }
 if($Name -in @('mission-input-confirmed','mission-input-rejected') -and $eventState.missionPending.substitution){throw 'Substitution notice input is still unconfirmed'}
 if($Name -ceq 'terminal-seventh-stone-input-attempt'){
  Assert-FgoTerminalSeventhStoneIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending){throw 'Stone display has no unique reward context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents stone display input'}}
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key){throw 'Stone display has a different saved completion'}}
 }
 if($Name -ceq 'terminal-seventh-stone-confirmed'){
  if(-not $eventState.terminalSeventhStonePending -or $Data.objectId -ne 2 -or $Data.count -ne 1 -or $Data.owner -ne $eventState.terminalSeventhStonePending.owner.Owner -or $Data.proof -cne 'owned-stone-display-closed-unchanged-inventory-and-completed-seventh-act-return-twice' -or $Data.inputSent -ne 0){throw 'Stone display confirmation has no matching intent'}
 }
 if($Name -ceq 'terminal-ninth-stone-input-attempt'){
  Assert-FgoTerminalNinthStoneIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending){throw 'Ninth stone display has no unique reward context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents ninth stone display input'}}
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key){throw 'Ninth stone display has a different saved completion'}}
 }
 if($Name -ceq 'terminal-ninth-stone-confirmed'){
  if(-not $eventState.terminalNinthStonePending -or $Data.objectId -ne 2 -or $Data.count -ne 1 -or $Data.owner -ne $eventState.terminalNinthStonePending.owner.Owner -or $Data.proof -cne 'owned-stone-display-closed-unchanged-inventory-and-completed-ninth-act-return-twice' -or $Data.inputSent -ne 0){throw 'Ninth stone display confirmation has no matching intent'}
 }
 if($Name -ceq 'terminal-twelfth-stone-input-attempt'){
  Assert-FgoTerminalTwelfthStoneIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending){throw 'Twelfth stone display has no unique reward context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents twelfth stone display input'}}
  foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key){throw 'Twelfth stone display has a different saved completion'}}
 }
 if($Name -ceq 'terminal-twelfth-stone-confirmed'){
  if(-not $eventState.terminalTwelfthStonePending -or $Data.objectId -ne 2 -or $Data.count -ne 1 -or $Data.owner -ne $eventState.terminalTwelfthStonePending.owner.Owner -or $Data.proof -cne 'owned-stone-display-closed-unchanged-inventory-and-completed-twelfth-act-return-twice' -or $Data.inputSent -ne 0){throw 'Twelfth stone display confirmation has no matching intent'}
 }
 if($Name -ceq 'terminal-interlude-thread-input-attempt'){
  Assert-FgoTerminalThreadIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending){throw 'Thread display has no unique reward context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents thread display input'}}
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key){throw 'Thread display has a different saved completion'}}
 }
 if($Name -ceq 'terminal-interlude-thread-confirmed'){
  if(-not $eventState.terminalInterludeThreadPending -or $Data.objectId -ne 6547 -or $Data.count -ne 2 -or $Data.owner -ne $eventState.terminalInterludeThreadPending.owner.Owner -or $Data.proof -cne 'owned-thread-display-closed-unchanged-inventory-and-completed-interlude-return-twice' -or $Data.inputSent -ne 0){throw 'Thread display confirmation has no matching intent'}
 }
 if($Name -ceq 'terminal-interlude-seed-input-attempt'){
  Assert-FgoTerminalSeedIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.activeQuest -or $eventState.pending){throw 'Seed display has no unique reward context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents seed display input'}}
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key){throw 'Seed display has a different saved completion'}}
 }
 if($Name -ceq 'terminal-interlude-seed-confirmed'){
  if(-not $eventState.terminalInterludeSeedPending -or $Data.objectId -ne 6502 -or $Data.count -ne 2 -or $Data.owner -ne $eventState.terminalInterludeSeedPending.owner.Owner -or $Data.proof -cne 'owned-seed-display-closed-unchanged-inventory-and-completed-interlude-return-twice' -or $Data.inputSent -ne 0){throw 'Seed display confirmation has no matching intent'}
 }
 if($Name -ceq 'map-main-unstarted-confirmed'){Assert-FgoMapUnstartedMainProof $eventState $settings.expectedEvent $Data}
 if($Name -ceq 'point-map-main-unstarted-confirmed'){Assert-FgoPointMapUnstartedProof $eventState $settings $Data $ctx.target}
 if($Name -ceq 'point-farm-unstarted-confirmed'){Assert-FgoPointFarmUnstartedProof $eventState $settings $Data $ctx.target}
 if($Name -ceq 'point-farm-context-created'){
  if(-not $settings.pointMapNavigation -or $eventState.activeQuest -or $eventState.pending -or $eventState.pointMapPending -or $eventState.pointFarmContext -or $Data.owner -ne $eventState.before.Owner){throw 'Point farming has no unique current event owner'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents point farming'}}
  Assert-FgoPointFarmContextShape $Data
 }
 if($Name -ceq 'point-farm-context-retired'){
  if($eventState.activeQuest -or $eventState.pending -or -not $eventState.pointFarmContext -or $Data.source.Owner -ne $eventState.before.Owner){throw 'Point-farm retirement conflicts with current quest or user'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents point-farm retirement'}}
  Assert-FgoPointFarmRetirementProof $eventState.pointFarmContext $Data $ctx.target
 }
 if($Name -ceq 'point-npc-party-input-attempt'){if($eventState.pending -or $eventState.pointNpcPending){throw 'Another pending input prevents point NPC preparation'};Assert-FgoPointNpcIntent $ctx $settings $eventState.activeQuest $eventState.before $Data}
 if($Name -ceq 'point-npc-party-input-confirmed'){if(-not $eventState.pointNpcPending -or $Data.kind -cne $eventState.pointNpcPending.kind -or $Data.questId -ne 94164003 -or $Data.phase -ne 0 -or $Data.inputSent -ne 0 -or $Data.proof -cne 'same-owned-point-npc-destination-and-unchanged-progress-resources-twice'){throw 'Point NPC confirmation has no matching intent'}}
 if($Name -ceq 'mission-tab-input-attempt'){
  Assert-FgoMissionTabIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.missionPending.kind -cne 'mission-entrance' -or $eventState.missionPending.tab -or $eventState.pending -or $eventState.activeQuest){throw 'Mission tab has no unique entrance intent'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $key -cne 'missionPending' -and $null -ne $eventState[$key]){throw 'Another pending action prevents mission tab input'}}
 }
 if($Name -ceq 'mission-tab-input-confirmed'){
  $tab=$eventState.missionPending.tab
  if(-not $tab -or $Data.kind -cne 'mission-tab' -or $Data.eventId -ne 80632 -or $Data.root -ne $tab.source.Root -or $Data.manager -ne $tab.source.Manager -or $Data.owner -ne $tab.source.Owner -or $Data.proof -cne 'owned-mission-tab-list-twice' -or $Data.inputSent -ne 0){throw 'Mission tab confirmation has no matching intent'}
 }
 if($Name -ceq 'map-camera-input-attempt'){
  Assert-FgoMainMapCameraIntent $Data
  if($settings.navigationType -cne 'map' -or $settings.expectedEvent.warId -ne 9206 -or $settings.expectedEvent.eventId -ne 80632 -or $eventState.pending -or $eventState.activeQuest -or $eventState.missionRouteContext){throw 'Main map camera has no unique navigation context'}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $null -ne $eventState[$key]){throw 'Another pending action prevents main map camera input'}}
 }
 if($Name -ceq 'map-camera-input-confirmed'){
  if(-not $eventState.mapCameraPending -or $Data.kind -cne 'main-map-camera' -or $Data.proof -cne 'same-owned-main-map-and-directional-projection-twice' -or $Data.inputSent -ne 0 -or $Data.questId -ne $eventState.mapCameraPending.selection.quest.QuestId -or $Data.spotId -ne $eventState.mapCameraPending.selection.spot.SpotId){throw 'Main map camera confirmation has no matching intent'}
 }
 if($Name -ceq 'machine-quest-unstarted-confirmed'){Assert-FgoMachineUnstartedProof $eventState $settings.expectedEvent $Data}
 if($Name -ceq 'mission-quest-progress-confirmed' -and $Data.continuation){
  $route=$Data.continuation
  if($eventState.missionRouteContext -or $eventState.missionRoutePending -or $eventState.missionQuestPending.objective.MissionId -ne 80632005 -or $Data.missionId -ne 80632005 -or $Data.questId -ne 94162803 -or $Data.count -ne $route.objective.Count -or $route.objective.Owner -ne $eventState.missionQuestPending.objective.Owner -or $route.objective.Count -ge 30 -or $route.gate.RequiredMissionId -ne 80632005 -or -not (Test-FgoRequiredMissionRouteProfile $route.objective.MissionId $route.objective.QuestId $route.gate.QuestId)){throw 'Machine completion has no unique canonical continuation'}
 }
 if($Name -ceq 'terminal-land-qp-input-attempt'){
  if($eventState.terminalLandQpPending -or $eventState.pending -or $Data.kind -cne 'terminal-land-qp' -or $Data.owner.RewardType -ne 2 -or $Data.owner.ItemId -ne 1 -or $Data.owner.Count -ne 1000000 -or $Data.owner.UserServantId -ne 0 -or $Data.owner.QpBalance -lt 1000000 -or -not $Data.owner.Entity -or $Data.owner.Owner -ne $eventState.before.Owner -or $eventState.before.QuestId -ne 94163001){throw 'QP display input has no unique completed territory context'}
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key){throw 'QP display baseline changed before recording'}}
 }
 if($Name -ceq 'map-list-return-input-attempt' -and ($eventState.mapListReturnPending -or $eventState.pending -or $Data.kind -cne 'map-list-return' -or $Data.warId -ne $settings.expectedEvent.warId -or $Data.eventId -ne $settings.expectedEvent.eventId -or -not $Data.source.Root -or -not $Data.source.ListRoot -or -not $Data.source.Map -or -not $Data.source.Owner)){throw 'Map list return has no unique owned intent'}
 if($Name -ceq 'map-list-return-input-confirmed'){
  foreach($key in @('root','list','map','owner')){$savedKey=switch($key){'root'{'Root'};'list'{'ListRoot'};'map'{'Map'};'owner'{'Owner'}};if(-not $eventState.mapListReturnPending -or $Data.$key -ne $eventState.mapListReturnPending.source.$savedKey){throw 'Map list return receipt belongs to another owner'}}
 }
 if($Name -ceq 'terminal-mission-silver-input-attempt'){
  if($eventState.terminalMissionSilverPending -or $eventState.pending -or $Data.kind -cne 'terminal-mission-silver' -or $Data.owner.RewardType -ne 2 -or $Data.owner.ItemId -ne 101 -or $Data.owner.Count -ne 1 -or $Data.owner.UserServantId -ne 0 -or -not $Data.owner.Entity -or $Data.owner.Owner -ne $eventState.before.Owner -or $eventState.before.QuestId -ne 94162803 -or $eventState.missionQuestPending.objective.MissionId -ne 80632004){throw 'Silver display input has no unique completed first-clear context'}
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key){throw 'Silver display baseline changed before recording'}}
 }
 if($Name -ceq 'terminal-male-silver-input-attempt'){
  if($eventState.terminalMaleSilverPending -or $eventState.pending -or $eventState.activeQuest -or $Data.kind -cne 'terminal-male-silver' -or $Data.owner.RewardType -ne 2 -or $Data.owner.ItemId -ne 101 -or $Data.owner.Count -ne 1 -or $Data.owner.UserServantId -ne 0 -or -not $Data.owner.Entity -or $Data.owner.Owner -ne $eventState.before.Owner -or $eventState.before.QuestId -ne 94162804 -or $eventState.missionQuestPending.objective.MissionId -ne 80632006){throw 'Male silver display input has no unique completed first-clear context'}
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $eventState.before.$key){throw 'Male silver display baseline changed before recording'}}
  foreach($key in $eventState.Keys){if($key -cmatch 'Pending$' -and $key -notin @('missionQuestPending') -and $null -ne $eventState[$key]){throw 'Another pending action prevents male silver display input'}}
  Assert-FgoEventMissionObjectiveSame $Data.objective $eventState.missionQuestPending.objective
  if($Data.objective.Count -ne $eventState.missionQuestPending.objective.Count){throw 'Male silver display has a different planned counter'}
 }
 if($Name -ceq 'terminal-male-silver-confirmed'){
  if(-not $eventState.terminalMaleSilverPending -or $Data.objectId -ne 101 -or $Data.count -ne 1 -or $Data.inputSent -ne 0 -or $Data.proof -cne 'owned-silver-display-detached-and-completed-first-clear-and-counter-and-unchanged-resources-and-owned-return-twice'){throw 'Male silver display confirmation has no saved input'}
 }
 if($Name -ceq 'mission-route-planned' -and ($eventState.missionRouteContext -or $eventState.missionRoutePending -or -not (Test-FgoRequiredMissionRouteProfile $Data.objective.MissionId $Data.objective.QuestId $Data.gate.QuestId))){throw 'Mission route plan has no unique supported context'}
 if($Name -ceq 'mission-route-input-attempt' -and (-not $eventState.missionRouteContext -or $eventState.missionRoutePending -or $Data.kind -notin @('mission-map-return','mission-map-spot','mission-map-camera') -or $Data.missionId -ne $eventState.missionRouteContext.objective.MissionId -or $Data.questId -ne $eventState.missionRouteContext.objective.QuestId -or -not (Test-FgoRequiredMissionRouteProfile $Data.missionId $Data.questId $eventState.missionRouteContext.gate.QuestId))){throw 'Mission route input has no unique saved plan'}
 if($Name -ceq 'mission-route-input-attempt' -and $Data.kind -ceq 'mission-map-camera'){if($Data.missionId -eq 80632008){Assert-FgoKingCameraIntent $Data}elseif($Data.missionId -eq 80632007){Assert-FgoHumanoidCameraIntent $Data}elseif($Data.missionId -eq 80632006){Assert-FgoMaleCameraIntent $Data}else{Assert-FgoMachineCameraIntent $Data}}
 if($Name -ceq 'mission-route-input-confirmed' -and (-not $eventState.missionRoutePending -or $Data.kind -cne $eventState.missionRoutePending.kind -or $Data.questId -ne $eventState.missionRoutePending.questId -or $Data.missionId -ne $eventState.missionRoutePending.missionId)){throw 'Mission route receipt has no matching pending input'}
 if($Name -ceq 'mission-effect-input-attempt'){
  $claim=$eventState.missionPending
  if(-not $claim -or $claim.kind -cne 'mission-claim' -or $claim.rewardEffect -or $claim.resultClose -or $Data.kind -cne 'mission-servant-effect' -or $Data.owner.MissionId -ne $claim.mission.Id -or $Data.owner.EventId -ne $claim.mission.EventId -or $Data.owner.Root -ne $claim.mission.Root -or $Data.owner.Manager -ne $claim.mission.Manager -or $Data.owner.Owner -ne $eventState.before.Owner){throw 'Mission effect input has no unique saved claim owner'}
 }
 if($Name -ceq 'input-confirmed' -and $Data.kind -ceq 'quest' -and $Data.progressMode -ceq 'newest-phase-challenged'){
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($eventState.before.$key -ne $Data.before.$key){throw 'Story entry baseline changed before recording'}}
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount')){if($Data.before.$key -ne $Data.after.$key){throw 'Story entry flag receipt changed quest counters'}}
  if(-not $eventState.before.Owner -or -not (Test-FgoEventMapStoryStatusProfile $eventState.activeQuest) -or $Data.questId -ne $eventState.activeQuest.QuestId -or $Data.phase -ne $eventState.activeQuest.Phase -or $Data.before.QuestId -ne $eventState.activeQuest.QuestId -or $Data.before.Phase -ne $eventState.activeQuest.Phase -or $Data.before.Status -ne 0 -or $Data.after.Status -ne 16){throw 'Story entry flag receipt is outside the verified story profiles'}
 }
 if($eventState.mapPartyStartPending -and $Name -in @('map-party-start-rejected','event-battle-verified')){
  foreach($key in @('questId','phase','owner')){if($eventState.mapPartyStartPending.$key -ne $Data.$key){throw 'Map party start outcome belongs to another quest or user'}}
  if($Name -eq 'map-party-start-rejected'){foreach($key in @('root','setup')){if($eventState.mapPartyStartPending.$key -ne $Data.$key){throw 'Map party start rejection belongs to another prepared party'}}}
  elseif(-not $Data.root -or -not $Data.environment -or -not $Data.data){throw 'Map party start has no verified live battle identity'}
 }
 @{at=[DateTimeOffset]::UtcNow.ToString('o');action=$Name;data=$Data}|ConvertTo-Json -Depth 8 -Compress|Add-Content -LiteralPath (Join-Path $dir 'events.jsonl') -Encoding utf8
 if($Name -ceq 'input-confirmed' -and $Data.kind -ceq 'quest' -and $Data.progressMode -ceq 'newest-phase-challenged'){$eventState.before.Status=16}
 if($Name -in @('input-attempt','battle-input-attempt')){$eventState.pending=@{action=$Name;data=$Data}}
 if($Name -ceq 'input-attempt' -and $Data.eleventhSkip){$eventState.eleventhStorySkipHistory=@($eventState.eleventhStorySkipHistory|Where-Object {$null -ne $_})+@($Data.eleventhSkip)}
 if($Name -ceq 'map-main-unstarted-confirmed'){$eventState.activeQuest=$null;$eventState.before=$Data.progress}
 if($Name -ceq 'point-map-main-unstarted-confirmed'){$eventState.activeQuest=$null;$eventState.before=$Data.progress}
 if($Name -ceq 'point-farm-unstarted-confirmed'){$eventState.activeQuest=$null;$eventState.before=$Data.progress;$eventState.pending=$null}
 if($Name -ceq 'point-npc-party-input-attempt'){$eventState.pointNpcPending=$Data}
 if($Name -ceq 'point-npc-party-input-confirmed'){$eventState.pointNpcPending=$null}
 if($Name -ceq 'map-camera-input-attempt'){$eventState.mapCameraPending=$Data}
 if($Name -ceq 'map-camera-input-confirmed'){$eventState.mapCameraPending=$null}
 if($Name -ceq 'eleventh-map-recenter-confirmed'){$eventState.mapCameraPending=$null}
 if($Name -in @('input-confirmed','input-rejected','event-turn-submitted','quest-progressed','event-battle-completed')){$eventState.pending=$null}
 if($Name -ceq 'tenth-iori-skill-closed-uncommitted'){$eventState.pending=$null}
 if($Name -ceq 'machine-quest-unstarted-confirmed'){$eventState.pending=$null;$eventState.activeQuest=$null;$eventState.missionQuestPending=$null;$eventState.before=$Data.progress}
 if($Name -eq 'mission-input-attempt'){$eventState.missionPending=$Data}
 if($Name -ceq 'mission-substitution-input-attempt'){$eventState.missionPending.substitution=$Data}
 if($Name -ceq 'mission-substitution-confirmed'){$eventState.missionPending.substitution=$null}
 if($Name -ceq 'mission-tab-input-attempt'){$eventState.missionPending.tab=$Data}
 if($Name -ceq 'mission-tab-input-confirmed'){$eventState.missionPending.tab=$null}
 if($Name -eq 'map-list-return-input-attempt'){$eventState.mapListReturnPending=$Data}
 if($Name -eq 'map-list-return-input-confirmed'){$eventState.mapListReturnPending=$null}
 if($Name -eq 'mission-route-planned'){$eventState.missionRouteContext=$Data}
 if($Name -eq 'mission-route-input-attempt'){$eventState.missionRoutePending=$Data}
 if($Name -eq 'mission-route-input-confirmed'){$eventState.missionRoutePending=$null}
 if($Name -eq 'mission-effect-input-attempt'){$eventState.missionPending.rewardEffect=$Data}
 if($Name -eq 'mission-scroll-input-attempt'){$eventState.missionScrollPending=$Data}
 if($Name -eq 'mission-scroll-input-confirmed'){$eventState.missionScrollPending=$null}
 if($Name -ceq 'mission-clear-scroll-input-attempt'){$eventState.missionClearScrollPending=$Data}
 if($Name -ceq 'mission-clear-scroll-input-confirmed'){$eventState.missionClearScrollPending=$null}
 if($Name -ceq 'king-mission-zero-baseline'){$eventState.kingMissionBaseline=$Data}
 if($Name -ceq 'king-mission-efficiency-calculated'){$eventState.kingMissionEfficiency=$Data}
 if($Name -ceq 'terminal-king-gold-input-attempt'){$eventState.terminalKingGoldPending=$Data}
 if($Name -ceq 'terminal-king-gold-confirmed'){$eventState.terminalKingGoldPending=$null}
 if($Name -eq 'mission-filter-input-attempt'){$eventState.missionFilterPending=$Data}
 if($Name -eq 'mission-filter-input-confirmed'){$eventState.missionFilterPending=$null}
 if($Name -eq 'mission-filter-target'){$eventState.missionFilterTarget=$Data}
 if($Name -eq 'mission-filter-ready'){$eventState.missionFilterTarget=$null}
 if($Name -eq 'map-iori-warning-close-attempt'){$eventState.mapIoriWarningPending=$Data}
 if($Name -eq 'map-iori-warning-closed'){$eventState.mapIoriWarningPending=$null}
 if($Name -eq 'map-iori-auto-open-attempt'){$eventState.mapIoriAutoPending=$Data}
 if($Name -eq 'map-iori-auto-opened'){$eventState.mapIoriAutoPending=$null}
 if($Name -eq 'map-iori-auto-confirm-attempt'){$eventState.mapIoriConfirmPending=$Data}
 if($Name -eq 'map-iori-auto-confirmed'){$eventState.mapIoriConfirmPending=$null}
 if($Name -ceq 'party-route-switch-attempt'){$eventState.partyRouteSwitchPending=$Data}
 if($Name -ceq 'party-route-switch-confirmed'){
  $held=$eventState.partyRouteSwitchPending
  if(-not $held -or $Data.proof -cne 'same-owned-next-party-and-unchanged-quest-resources-twice' -or -not (Assert-FgoRoutedSwitchDestination $held $Data.source $eventState.activeQuest $eventState.before $Data.processIdentity)){throw 'Party switch confirmation has no matching durable intent'}
  $eventState.partyRouteSwitchPending=$null
 }
 if($Name -ceq 'map-iori-auto-confirmed' -and $settings.partyRouting){
  $party=$Data.party;$root=$party.Root;$arr=$ctx.reader.P($root,'baseDeckItemList');$decks=$ctx.reader.Vector($arr,[int]$ctx.reader.U($arr+24),32)
  if($ctx.reader.N($root,'selectPartyNum') -ne 2 -or $decks.Count -ne 15 -or $ctx.reader.P($decks[2],'id') -ne $party.DeckId -or -not $party.Ready -or $party.Owner -ne $eventState.before.Owner){throw 'Automatic formation was not generated for the owned party3'}
  $eventState.partyAutoReceipt=@{proof='same-owned-generated-party3-and-requirement-twice';partyNumber=3;party=$party;before=$eventState.before;processIdentity=(Get-FgoEventStoryProcessIdentity $ctx.target)}
 }
 if($Name -ceq 'point-farm-login-return-confirmed'){
  Assert-FgoPointFarmLoginReturn $eventState $settings $Data $ctx.target
  $eventState.activeQuest=$null;$eventState.partyRouteReceipt=$null
 }
 if($Name -ceq 'tenth-iori-auto-input-attempt'){$eventState.tenthIoriAutoPending=$Data}
 if($Name -ceq 'tenth-iori-auto-confirmed'){$eventState.tenthIoriAutoPending=$null}
 if($Name -ceq 'twelfth-iori-auto-input-attempt'){$eventState.twelfthIoriAutoPending=$Data}
 if($Name -ceq 'twelfth-iori-auto-confirmed'){$eventState.twelfthIoriAutoPending=$null}
 if($Name -eq 'map-npc-support-attempt'){$eventState.mapNpcSupportPending=$Data}
 if($Name -eq 'map-npc-support-confirmed'){$eventState.mapNpcSupportPending=$null}
 if($Name -eq 'terminal-land-experience-input-attempt'){$eventState.terminalLandExperiencePending=$Data}
 if($Name -eq 'terminal-land-experience-confirmed'){$eventState.terminalLandExperiencePending=$null}
 if($Name -eq 'terminal-land-qp-input-attempt'){$eventState.terminalLandQpPending=$Data}
 if($Name -ceq 'terminal-interlude-seed-input-attempt'){$eventState.terminalInterludeSeedPending=$Data}
 if($Name -ceq 'terminal-interlude-seed-confirmed'){$eventState.terminalInterludeSeedPending=$null}
 if($Name -ceq 'terminal-interlude-thread-input-attempt'){$eventState.terminalInterludeThreadPending=$Data}
 if($Name -ceq 'terminal-interlude-thread-confirmed'){$eventState.terminalInterludeThreadPending=$null}
 if($Name -ceq 'terminal-seventh-stone-input-attempt'){$eventState.terminalSeventhStonePending=$Data}
 if($Name -ceq 'terminal-seventh-stone-confirmed'){$eventState.terminalSeventhStonePending=$null}
 if($Name -ceq 'terminal-ninth-stone-input-attempt'){$eventState.terminalNinthStonePending=$Data}
 if($Name -ceq 'terminal-twelfth-stone-input-attempt'){$eventState.terminalTwelfthStonePending=$Data}
 if($Name -ceq 'terminal-ninth-stone-confirmed'){$eventState.terminalNinthStonePending=$null}
 if($Name -ceq 'terminal-twelfth-stone-confirmed'){$eventState.terminalTwelfthStonePending=$null}
 if($Name -eq 'terminal-land-qp-confirmed'){$eventState.terminalLandQpPending=$null}
 if($Name -eq 'terminal-mission-silver-input-attempt'){$eventState.terminalMissionSilverPending=$Data}
 if($Name -eq 'terminal-mission-silver-confirmed'){$eventState.terminalMissionSilverPending=$null}
 if($Name -ceq 'terminal-male-silver-input-attempt'){$eventState.terminalMaleSilverPending=$Data}
 if($Name -ceq 'terminal-male-silver-confirmed'){$eventState.terminalMaleSilverPending=$null}
 if($Name -eq 'map-party-start-attempt'){$eventState.mapPartyStartPending=$Data}
 if($Name -in @('map-party-start-rejected','event-battle-verified')){$eventState.mapPartyStartPending=$null}
 if($Name -eq 'mission-actions-pending'){$eventState.missionActionPending=$Data}
 if($Name -eq 'mission-actions-confirmed'){$eventState.missionActionPending=$null}
 if($Name -eq 'mission-quest-baseline'){$eventState.missionQuestBaseline=$Data}
 if($Name -eq 'mission-quest-planned'){$eventState.missionQuestPending=$Data;if($Data.objective.MissionId -in @(80632004,80632005,80632006,80632007,80632008)){$eventState.missionRouteContext=$null}}
 if($Name -eq 'mission-quest-progress-confirmed'){$eventState.missionQuestPending=$null;if($Data.continuation){$eventState.missionRouteContext=$Data.continuation}}
 if($Name -eq 'terminal-item-display-input-attempt'){$eventState.terminalItemRewardPending=$Data}
 if($Name -in @('terminal-item-display-confirmed','terminal-item-display-superseded')){$eventState.terminalItemRewardPending=$null}
 if($Name -eq 'map-story-skip-pending'){$eventState.mapStorySkipPending=$Data}
 if($Name -eq 'map-story-skip-confirmed'){$eventState.mapStorySkipPending=$null}
 if($Name -eq 'list-story-skip-pending'){$eventState.listStorySkipPending=$Data}
 if($Name -eq 'list-story-skip-confirmed'){$eventState.listStorySkipPending=$null}
 if($Name -eq 'point-map-input-attempt'){$eventState.pointMapPending=$Data}
 if($Name -eq 'point-map-input-confirmed'){$eventState.pointMapPending=$null}
 if($Name -ceq 'point-farm-context-created'){$eventState.pointFarmContext=$Data}
 if($Name -ceq 'point-farm-context-retired'){$eventState.pointFarmContext=$null}
 if($Name -eq 'map-clear-reward-input-attempt'){$eventState.mapClearRewardPending=$Data}
 if($Name -eq 'map-clear-reward-confirmed'){$eventState.mapClearRewardPending=$null}
 if($Name -eq 'map-clear-reward-notice-input-attempt'){
  if(-not $eventState.mapClearRewardPending -or $eventState.mapClearRewardPending.noticeClose){throw 'Temporary join close has no unique saved acquisition'}
  $eventState.mapClearRewardPending.noticeClose=$Data
 }
 if($Name -eq 'map-clear-reward-detail-input-attempt'){
  if(-not $eventState.mapClearRewardPending -or $eventState.mapClearRewardPending.detailClose){throw 'Servant detail Return has no unique saved acquisition'}
  $eventState.mapClearRewardPending.detailClose=$Data
 }
 if($Name -eq 'mission-result-input-attempt'){
  if(-not $eventState.missionPending){throw 'Mission result close has no saved claim identity'}
  $eventState.missionPending.resultClose=$Data
 }
 if($Name -in @('mission-input-confirmed','mission-input-rejected')){$eventState.missionPending=$null}
 if($Name -eq 'common-notice-input-attempt'){$eventState.noticePending=$Data}
 if($Name -eq 'common-notice-input-confirmed'){$eventState.noticePending=$null}
 if($Name -ceq 'common-notice-successor-confirmed'){$eventState.noticePending=$null;$eventState.noticePendingEvidence=$null}
 if($Name -ceq 'defense-notice-input-attempt'){$eventState.defenseNoticePending=$Data}
 if($Name -ceq 'defense-notice-confirmed'){$eventState.defenseNoticePending=$null}
 if($Name -ceq 'defense-later-release-notice-input-attempt'){$eventState.defenseLaterNoticePending=$Data}
 if($Name -ceq 'defense-later-release-notice-confirmed'){$eventState.defenseLaterNoticePending=$null}
 if($Name -ceq 'territory-release-notice-input-attempt'){$eventState.territoryReleaseNoticePending=$Data}
 if($Name -ceq 'territory-release-notice-confirmed'){$eventState.territoryReleaseNoticePending=$null}
 if($Name -ceq 'terminal-interlude-feather-input-attempt'){$eventState.terminalInterludeFeatherPending=$Data}
 if($Name -ceq 'terminal-interlude-feather-confirmed'){$eventState.terminalInterludeFeatherPending=$null}
 if($Name -ceq 'defense-both-groups-notice-input-attempt'){$eventState.defenseBothGroupsNoticePending=$Data}
 if($Name -ceq 'defense-both-groups-notice-confirmed'){$eventState.defenseBothGroupsNoticePending=$null}
 if($Name -ceq 'defense-completion-notice-input-attempt'){$eventState.defenseCompletionNoticePending=$Data}
 if($Name -ceq 'defense-completion-notice-confirmed'){$eventState.defenseCompletionNoticePending=$null}
 if($Name -ceq 'terminal-later-defense-bone-input-attempt'){$eventState.terminalLaterDefenseBonePending=$Data}
 if($Name -ceq 'terminal-later-defense-bone-confirmed'){$eventState.terminalLaterDefenseBonePending=$null}
 if($Name -ceq 'terminal-later-defense-fluid-input-attempt'){$eventState.terminalLaterDefenseFluidPending=$Data}
 if($Name -ceq 'terminal-later-defense-fluid-confirmed'){$eventState.terminalLaterDefenseFluidPending=$null}
 if($Name -ceq 'terminal-territory-bell-input-attempt'){$eventState.terminalTerritoryBellPending=$Data}
 if($Name -ceq 'terminal-interlude-crown-input-attempt'){$eventState.terminalInterludeCrownPending=$Data}
 if($Name -ceq 'terminal-territory-stake-input-attempt'){$eventState.terminalTerritoryStakePending=$Data}
 if($Name -ceq 'terminal-territory-seed-input-attempt'){$eventState.terminalTerritorySeedPending=$Data}
 if($Name -ceq 'terminal-territory-ice-input-attempt'){$eventState.terminalTerritoryIcePending=$Data}
 if($Name -ceq 'terminal-extra-defense-fluid-input-attempt'){$eventState.terminalExtraDefenseFluidPending=$Data}
 if($Name -ceq 'terminal-territory-bell-confirmed'){$eventState.terminalTerritoryBellPending=$null}
 if($Name -ceq 'terminal-interlude-crown-confirmed'){$eventState.terminalInterludeCrownPending=$null}
 if($Name -ceq 'terminal-territory-stake-confirmed'){$eventState.terminalTerritoryStakePending=$null}
 if($Name -ceq 'terminal-territory-seed-confirmed'){$eventState.terminalTerritorySeedPending=$null}
 if($Name -ceq 'terminal-territory-ice-confirmed'){$eventState.terminalTerritoryIcePending=$null}
 if($Name -ceq 'terminal-extra-defense-fluid-confirmed'){$eventState.terminalExtraDefenseFluidPending=$null}
 if($Name -ceq 'terminal-defense-bone-input-attempt'){$eventState.terminalDefenseBonePending=$Data}
 if($Name -ceq 'terminal-defense-bone-confirmed'){$eventState.terminalDefenseBonePending=$null}
 if($Name -ceq 'required-defense-route-planned'){$eventState.requiredDefenseRoute=$Data}
 if($Name -ceq 'required-defense-route-input-attempt'){$eventState.requiredDefenseRoutePending=$Data}
 if($Name -ceq 'required-defense-route-confirmed'){$eventState.requiredDefenseRoutePending=$null}
 if($Name -ceq 'required-defense-quest-planned'){$eventState.requiredDefensePending=$Data;$eventState.requiredDefenseRoute=$null}
 if($Name -ceq 'required-defense-progress-confirmed'){$eventState.requiredDefensePending=$null}
 if($Name -eq 'input-confirmed' -and $Data.kind -in @('card','attack-open') -and $Data.environment -and @($Data.prefix).Count -in @(1,2)){$eventState.confirmedHand=@{environment=$Data.environment;turn=$Data.turn;wave=$Data.wave;prefix=@($Data.prefix)}}
 if($Name -in @('event-turn-submitted','quest-progressed','event-battle-completed') -or ($Name -eq 'input-confirmed' -and $Data.kind -eq 'card' -and @($Data.prefix).Count -eq 3)){$eventState.confirmedHand=$null}
 if($Name -eq 'event-battle-completed'){$eventState.battleCompleted=$true}
 if($Name -eq 'event-turn-submitted' -and $settings.waves){$eventState.waveReceipts=@($eventState.waveReceipts)+@($Data);$eventState.kingRaidResume=$null}
 if($Name -eq 'quest-progressed'){$eventState.waveReceipts=@()}
 try{Save-EventState}catch{if($routeSwitchHeld){$eventState.partyRouteSwitchPending=$routeSwitchHeld};if($routeAutoHeld){$eventState.mapIoriConfirmPending=$routeAutoHeld.pending;$eventState.partyAutoReceipt=$routeAutoHeld.receipt};if($pointFarmHeld){$eventState.pointFarmContext=$pointFarmHeld};if($pointNpcHeld){$eventState.pointNpcPending=$pointNpcHeld};if($pointUnstartedHeld){$eventState.activeQuest=$pointUnstartedHeld.activeQuest;$eventState.before=$pointUnstartedHeld.before;$eventState.pending=$pointUnstartedHeld.pending;$eventState.partyRouteReceipt=$pointUnstartedHeld.partyRouteReceipt};if($pointMapHeld){$eventState.pointMapPending=$pointMapHeld};if($listSkipHeld){$eventState.listStorySkipPending=$listSkipHeld};if($clearScrollHeld){$eventState.missionClearScrollPending=$clearScrollHeld};if($kingSortieHeld){$eventState.missionQuestPending=$kingSortieHeld};if($kingRouteHeld){$eventState.missionRoutePending=$kingRouteHeld};if($kingGoldHeld){$eventState.terminalKingGoldPending=$kingGoldHeld};if($eleventhSkipHeld){$eventState.pending=$eleventhSkipHeld};if($twelfthAutoHeld){$eventState.twelfthIoriAutoPending=$twelfthAutoHeld};if($twelfthStoneHeld){$eventState.terminalTwelfthStonePending=$twelfthStoneHeld};throw}
}
function Confirm-EventQuestStory($Quest){
 if($state.activeQuestKind -ceq 'later-defense'){return Confirm-FgoLaterDefenseStoryPending $ctx $settings.expectedEvent $Quest $state.before $state.laterDefensePending $state.pending $scriptClass {Check-EventLimit}}
 if($state.activeQuestKind -ceq 'required-defense'){return Confirm-FgoRequiredDefenseStoryPending $ctx $settings.expectedEvent $Quest $state.before $state.requiredDefensePending $state.pending $scriptClass {Check-EventLimit}}
 return Confirm-FgoEventMapQuestStoryPending $ctx $settings.expectedEvent $Quest $state.before $state.pending $scriptClass {Check-EventLimit}
}
function Event-CommonNotice($Notice){
 Check-EventLimit
 if(-not $sentCommonNotices.Add($Notice.identity)){throw 'An acknowledged common notice returned; no retry'}
 $null=Invoke-FgoCommonNotice $ctx $Notice -CheckLimit {Check-EventLimit} -ReadSnapshot {Read-FgoEventSnapshot $ctx {Check-EventLimit}} -Record {
  param($n,$d)Record-Event ('common-notice-'+$n) $d
 }
}
function Event-Button([string]$Text,[string]$Type='UILabel',[string]$RequiredText,[scriptblock]$Validator,$StorySource=$null){
 Check-EventLimit
 $submitted=@{attempted=$false};$readyUntil=[DateTimeOffset]::UtcNow.AddSeconds(30)
 do {
 try {
 # The Android status-bar input strip can cover the skip sprite's center.
 # Use its still-visible lower part and keep the touch inside owned bounds.
 $minimumY=if($Text -ceq 'btn_skip'){58}else{1}
 $receipt=Invoke-FgoMemoryButton $ctx -Text $Text -Type $Type -RequiredText $RequiredText -MinimumY $minimumY -SnapshotValidator {
  param($v) Check-EventLimit;if($Validator){return (& $Validator $v)};return $true
 } -BeforeSend {
  param($widget,$frame)
  Check-EventLimit
  $ownerQuest=if($state.activeQuest){$state.activeQuest}else{$state.before}
  $identity=Get-FgoEventButtonIdentity $widget $frame;$submitted.identity=$identity;$submitted.sceneRoot=$frame.SceneRoot
  $listStorySource=$null
  if($StorySource -and $settings.navigationType -ceq 'list' -and $Text -cin @('btn_skip','はい')){
   $listStorySource=Read-FgoEventStory $ctx $scriptClass {Check-EventLimit}
   Assert-FgoEventStoryInputSame $listStorySource $StorySource
   if($listStorySource.SceneRoot -ne $frame.SceneRoot -or $listStorySource.QuestId -ne $ownerQuest.QuestId -or $listStorySource.Phase -ne ($ownerQuest.Phase+1)){throw 'Story input belongs to another quest or scene'}
   $identity+='/story/'+(Get-FgoEventStoryInputIdentity $listStorySource)
  }
  $eleventhSkip=$null
  if($StorySource -and $settings.navigationType -ceq 'map' -and (Test-FgoEleventhStorySkipProfile $ownerQuest) -and $Text -cin @('btn_skip','はい')){
   $submitted.eleventhFinal=$true
   $eleventhSkip=Get-FgoEleventhStorySkipSource $ctx $settings.expectedEvent $ownerQuest $state.before $StorySource $widget $frame $scriptClass
   Assert-FgoEleventhStorySkipHistory $state.eleventhStorySkipHistory $eleventhSkip
   $identity+='/'+$eleventhSkip.key
  }
  $key="$completed/$($ownerQuest.QuestId)/$($ownerQuest.Phase)/$Text/$identity"
  if(-not $sentButtons.Add($key)){throw 'A previously submitted event button returned without progressing; no retry'}
  if($listStorySource -and $Text -ceq 'はい'){
   if($state.listStorySkipPending){throw 'Previous list story skip is unconfirmed; no retry'}
   $listSkipIntent=@{questId=$ownerQuest.QuestId;phase=$ownerQuest.Phase;warId=$ownerQuest.WarId;story=$listStorySource;before=$state.before;button=$widget;processIdentity=(Get-FgoEventStoryProcessIdentity $ctx.target)}
   Assert-FgoEventListStorySkipIntent $listSkipIntent $ownerQuest $state.before $ctx.target
   Record-Event 'list-story-skip-pending' $listSkipIntent
  }
  $submitted.attempted=$true
  if(($settings.navigationType -ceq 'map' -or ($settings.pointMapNavigation -and ($ownerQuest.QuestId -eq 94164003 -or (Test-FgoPointEighthPartyScope $settings.expectedEvent $ownerQuest)))) -and $frame.Scene -ceq 'PartyOrganizationRootComponent' -and $Text -cin @('buttontxt_queststart','buttontxt_battlestart')){
   if($state.mapPartyStartPending){throw 'Previous map party start is unconfirmed; no retry'}
   $mapStartSetup=$ctx.reader.ReadEventSetup()
   if($mapStartSetup.Root -ne $frame.SceneRoot -or $mapStartSetup.QuestId -ne $ownerQuest.QuestId -or $mapStartSetup.Phase -ne ($ownerQuest.Phase+1)){throw 'Map party start source changed before intent'}
   if($settings.pointMapNavigation -and $ownerQuest.QuestId -eq 94164003){Assert-FgoPointNpcStartSource ($ctx.reader.ReadPointNpcStart505()) $ownerQuest $state.before $mapStartSetup $widget}
   if($settings.pointMapNavigation -and (Test-FgoPointEighthPartyScope $settings.expectedEvent $ownerQuest)){$null=Assert-FgoPointEighthPrepared $ctx $settings.expectedEvent $ownerQuest $state.before $mapStartSetup}
   Assert-FgoEventTarget ($ctx.reader.ReadEventTarget($settings.expectedEvent.warId,$settings.expectedEvent.eventId)) $settings.expectedEvent
   $mapStartProgress=Read-FgoEventProgress $ctx ([int]$ownerQuest.QuestId) {Check-EventLimit}
   foreach($mapStartKey in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($mapStartProgress.$mapStartKey -ne $state.before.$mapStartKey){throw 'Map party start progress changed before intent'}}
   Record-Event 'map-party-start-attempt' @{kind='map-party-start';questId=$ownerQuest.QuestId;phase=($ownerQuest.Phase+1);owner=$state.before.Owner;root=$mapStartSetup.Root;setup=$mapStartSetup.Setup;before=$state.before;button=@{address=$widget.Address;panel=$widget.Panel;text=$Text}}
  }
  $eventButtonIntent=@{kind='button';text=$Text;questId=$ownerQuest.QuestId;identity=$identity}
  if($eleventhSkip){$eventButtonIntent.eleventhSkip=$eleventhSkip}
  Record-Event 'input-attempt' $eventButtonIntent
 }
 break
 }catch{
  $why=$_.Exception.GetBaseException().Message
  $why=$why -replace '^Flow snapshot unavailable: ',''
   if($submitted.attempted -or $submitted.eleventhFinal -or $why -notin @('Flow changed before snapshot validation','Flow state changed during read','Story scene is changing','Game UI is not stable','Dialog structure changed before input') -or [DateTimeOffset]::UtcNow -ge $readyUntil){throw}
  Check-EventLimit;Start-Sleep -Milliseconds 250
 }
 }while($true)
 Record-Event 'input-confirmed' $receipt
 $dismissUntil=[DateTimeOffset]::UtcNow.AddSeconds(10)
 do {
  Check-EventLimit;Start-Sleep -Milliseconds 250;$current=Read-FgoEventSnapshot $ctx {Check-EventLimit}
  if($current.SceneChanging -or -not @($current.Widgets|Where-Object {$_.CenterVisible -and $_.Address -eq $receipt.address -and $_.Panel -eq $receipt.panel}).Count){return}
  $same=@($current.Widgets|Where-Object Address -eq $receipt.address)[0]
  if($Text -ceq '終了する' -and $RequiredText -ceq "サポートしてくれたプレイヤーに`nフレンド申請を送りますか？" -and (Test-FgoEventRepeatConfirmationScreen $current)){
   # The result keeps the friend screen drawn underneath its repeat dialog.
   # Confirm the new owned dialog instead of waiting for that old label to vanish.
   $questOwner=$state.activeQuest
   $nextRepeat=$ctx.reader.ReadEventRepeatConfirmation([int]$questOwner.QuestId,[int]($questOwner.Phase+1))
   $nextProgress=Read-FgoEventProgress $ctx ([int]$questOwner.QuestId) {Check-EventLimit}
   if(Test-FgoEventFriendRequestAdvanced $current $submitted.sceneRoot $questOwner $nextRepeat $state.before $nextProgress){
    Record-Event 'friend-request-dismissed' @{questId=$nextRepeat.QuestId;phase=$nextRepeat.Phase;battleId=$nextRepeat.BattleId;proof='owned-repeat-dialog-over-completed-friend-screen'}
    return
   }
  }
  if($Text -ceq '閉じる' -and $RequiredText -ceq '編成制限' -and (Get-FgoEventButtonIdentity $same $current) -ne $submitted.identity){return}
  if($Text -ceq 'btn_skip'){
   try{$confirm=$ctx.reader.ReadEventSkipConfirmation($scriptClass);if($confirm -and $confirm.CenterVisible){return}}catch{
    if($_.Exception.GetBaseException().Message -notin @('Story scene is changing','Flow state changed during read','Flow changed before snapshot validation')){throw}
   }
  }
 }while([DateTimeOffset]::UtcNow -lt $dismissUntil)
 throw 'The submitted event button is still visible; no retry'
}
function Recover-EventSilverAp {
 $screen=Read-FgoEventSnapshot $ctx {Check-EventLimit};$silverEntry=Get-FgoSilverApEntry $screen
 if(-not $silverEntry -or $q.Cost -le 0){throw 'AP recovery does not match a recognized quest preparation screen'}
 $silverBeforeInventory=$ctx.reader.ReadSilverApInventory()
 if($silverBeforeInventory.Silver -le 0){throw 'Silver apples are exhausted'}
 if($silverEntry -ceq 'quest-confirmation'){
  $ap=Get-FgoConfirmationAp $screen 'APを回復する'
  if($ap.enough -or $ap.cost -ne $q.Cost){throw 'AP recovery does not match the selected quest cost'}
  Event-Button 'APを回復する' UILabel $q.Name {param($v)
   $fresh=Get-FgoConfirmationAp $v 'APを回復する';return -not $fresh.enough -and $fresh.cost -eq $q.Cost
  }
 }
 $null=Wait-FgoFlow $ctx {param($v)Check-EventLimit;Test-FgoFlowText $v '白銀の果実'} 30
 $selectionReceipt=Invoke-FgoMemoryButton $ctx '白銀の果実' -SnapshotValidator {param($v)
  Check-EventLimit
  Assert-FgoSilverApInventorySame $silverBeforeInventory ($ctx.reader.ReadSilverApInventory());return (Get-FgoSilverApEntry $v) -ceq 'item-list'
 } -BeforeSend {
  Check-EventLimit;Record-Event 'input-attempt' @{kind='silver-apple-selection';itemId=101;questId=$q.QuestId}
 }
 Record-Event 'input-confirmed' $selectionReceipt
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30)
 do{Check-EventLimit;$silverConfirmation=$ctx.reader.ReadSilverApConfirmation($commonUiClass);if($silverConfirmation){break};Start-Sleep -Milliseconds 250}while([DateTimeOffset]::UtcNow -lt $until)
 Assert-FgoSilverApConfirmation $silverConfirmation $silverBeforeInventory $q.Cost
 $state.apRecoveryPending=@{before=$silverBeforeInventory;confirmation=$silverConfirmation;questId=$q.QuestId};Save-EventState
 Event-Button $silverConfirmation.Button.Text UILabel '白銀の果実' {param($v)
  $fresh=$ctx.reader.ReadSilverApConfirmation($commonUiClass);Assert-FgoSilverApConfirmation $fresh $silverBeforeInventory $q.Cost
  foreach($field in @('Root','Dialog','ItemId','UseCount','CurrentAp','MaxAp','ItemEntity')){if($fresh.$field -ne $silverConfirmation.$field){throw 'Silver apple confirmation changed before use'}}
  Assert-FgoSilverApInventorySame $silverBeforeInventory ($ctx.reader.ReadSilverApInventory())
  return (Get-FgoMemoryButton $v $silverConfirmation.Button.Text -RequiredText '白銀の果実').Address -eq $fresh.Button.Address
 }
 $until=[DateTimeOffset]::UtcNow.AddSeconds(40)
 do{
  Check-EventLimit;$silverAfterInventory=$ctx.reader.ReadSilverApInventory()
  if(Test-FgoSilverApConsumed $silverBeforeInventory $silverAfterInventory){
   $state.silverApplesUsed++;$state.silverApplesRemaining=$silverAfterInventory.Silver;$state.apRecoveryPending=$null
   Record-Event 'silver-apple-consumed' @{itemId=101;count=1;before=$silverBeforeInventory;after=$silverAfterInventory;questId=$q.QuestId};return
  }
  Start-Sleep -Milliseconds 300
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Silver apple recovery did not produce a verified inventory change; no retry'
}
function Get-EventKingGoldPolicy {
 if(-not $UseGoldApples){return $null}
 return @{enabled=$true;epoch=$state.goldRecoveryId;owner=$state.goldRecoveryOwner;limit=[int]$state.goldAppleLimit;used=[int]$state.goldApplesUsed}
}
function Assert-EventGoldRecovery($Snapshot,$ConfirmedInventory=$null){
 if($settings.expectedMasterSkill){
  $inventory=if($ConfirmedInventory){$ConfirmedInventory}else{(Read-FgoFixedFarmApSource $ctx $settings $q $state.before {Check-EventLimit} $Snapshot).inventory}
  if(-not (Test-FgoKingRaidGoldBudget (Get-EventKingGoldPolicy) $inventory)){throw '90++ gold apple budget or stock is exhausted'}
  return $inventory
 }
 $inv=$ctx.reader.ReadSilverApInventory();$policy=Get-EventKingGoldPolicy
 if(-not (Test-FgoKingRaidGoldBudget $policy $inv)){throw 'King raid gold apple budget or stock is exhausted'}
 if(-not (Test-FgoKingRaidQuest $q)){throw 'Gold recovery is not the requested king raid'}
 $raid=Read-FgoKingRaidStatus $ctx $settings {Check-EventLimit};$progress=Read-FgoEventProgress $ctx ([int]$q.QuestId) {Check-EventLimit}
 if($raid.Owner -ne $inv.Owner -or $inv.Owner -ne $state.before.Owner){throw 'King raid recovery owner changed'}
 foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount','Status')){if($progress.$key -ne $state.before.$key){throw 'King raid progressed before gold recovery'}}
 return $inv
}
function Recover-EventGoldAp($Snapshot){
 if(-not $UseGoldApples -or (-not $Raid -and -not $settings.expectedMasterSkill) -or $state.apRecoveryPending){throw 'Gold recovery has no unique authorized request'}
 $screen=if($settings.expectedMasterSkill -and $Snapshot){$Snapshot}else{Read-FgoEventSnapshot $ctx {Check-EventLimit}}
 $entry=Get-FgoSilverApEntry $screen
 if($entry -cnotin @('quest-confirmation','item-list')){throw 'King gold recovery is not at a recognized AP entry'}
 $confirmedInventory=$null
 if($settings.expectedMasterSkill -and $state.pending.data.kind -ceq 'quest'){
  $proof=Confirm-FgoFixedFarmApEntry $ctx $settings $q $state.before $state.pending {Check-EventLimit} $screen
  if($proof.kind -cne 'fixed-farm-ap-entry'){throw 'The 90++ AP entry was not confirmed'}
  $confirmedInventory=$proof.inventory
  Record-Event 'input-confirmed' $proof
 }
 $beforeGold=Assert-EventGoldRecovery $screen $confirmedInventory
 if($entry -ceq 'quest-confirmation'){
  Event-Button 'APを回復する' UILabel $q.Name {param($v)
   $null=Assert-EventGoldRecovery $v;$ap=Get-FgoConfirmationAp $v 'APを回復する';return -not $ap.enough -and $ap.cost -eq $q.Cost
  }
 }
 if($entry -ceq 'quest-confirmation' -or -not $settings.expectedMasterSkill){
  $null=Wait-FgoFlow $ctx {param($v)Check-EventLimit;(Get-FgoSilverApEntry $v) -ceq 'item-list'} 30
 }
 $selection=Invoke-FgoMemoryButton $ctx '黄金の果実' -SnapshotValidator {param($v)
  $freshInv=Assert-EventGoldRecovery $v;Assert-FgoSilverApInventorySame $beforeGold $freshInv;return (Get-FgoSilverApEntry $v) -ceq 'item-list'
 } -BeforeSend {Check-EventLimit;Record-Event 'input-attempt' @{kind='gold-apple-selection';itemId=100;questId=$q.QuestId;epoch=$state.goldRecoveryId;used=$state.goldApplesUsed;limit=$state.goldAppleLimit}}
 Record-Event 'input-confirmed' $selection
 $confirmation=$null;$until=[DateTimeOffset]::UtcNow.AddSeconds(30)
 do{Check-EventLimit;$confirmation=$ctx.reader.ReadAppleApConfirmation($commonUiClass,100);if($confirmation){break};Start-Sleep -Milliseconds 250}while([DateTimeOffset]::UtcNow -lt $until)
 Assert-FgoAppleApConfirmation $confirmation $beforeGold 40 100 -GoldOnly
 $state.apRecoveryPending=@{itemId=100;epoch=$state.goldRecoveryId;usedBefore=$state.goldApplesUsed;limit=$state.goldAppleLimit;before=$beforeGold;confirmation=$confirmation;questId=$q.QuestId;originRun=$dir};Save-EventState
 Event-Button $confirmation.Button.Text UILabel '黄金の果実' {param($v)
  $freshInv=Assert-EventGoldRecovery $v;Assert-FgoSilverApInventorySame $beforeGold $freshInv
  $fresh=$ctx.reader.ReadAppleApConfirmation($commonUiClass,100);Assert-FgoAppleApConfirmation $fresh $beforeGold 40 100 -GoldOnly
  foreach($key in @('Root','Dialog','ItemId','UseCount','CurrentAp','MaxAp','ItemEntity','Owner','Callback','RecoveryRow','RecoveryDialog','QuestCost','RecoveredAp','AfterAp','MaxCount')){if($fresh.$key -ne $confirmation.$key){throw 'King gold confirmation changed before use'}}
  return (Get-FgoMemoryButton $v $confirmation.Button.Text -RequiredText '黄金の果実').Address -eq $fresh.Button.Address
 }
 $until=[DateTimeOffset]::UtcNow.AddSeconds(40)
 do{
  Check-EventLimit;$afterGold=Read-FgoPointMapObservation {$ctx.reader.ReadSilverApInventory()} {Check-EventLimit}
  if(Test-FgoAppleApConsumed $beforeGold $afterGold 100){
   $state.goldApplesUsed++;$state.goldApplesRemaining=$afterGold.Gold;$state.apRecoveryPending=$null
   Record-Event 'gold-apple-consumed' @{itemId=100;count=1;before=$beforeGold;after=$afterGold;questId=$q.QuestId;epoch=$state.goldRecoveryId;used=$state.goldApplesUsed;limit=$state.goldAppleLimit};return
  }
  Start-Sleep -Milliseconds 300
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Gold recovery did not produce a verified one-item AP receipt; no retry'
}
function Close-EventReward {
 $ui=Read-FgoEventSnapshot $ctx {Check-EventLimit}
 if($settings.pointMapNavigation -and ($state.before.QuestId -eq 94164005 -or $state.pointMapPending.kind -ceq 'np-notice') -and $ui.Scene -ceq 'TerminalSceneComponent' -and $ui.SceneState -ceq 'Idle' -and -not $ui.SceneChanging){
  if($state.pointMapPending){
   if($state.pointMapPending.kind -cne 'np-notice'){throw 'Point-map input is still unconfirmed; no underlying reward input sent'}
   Complete-FgoPointMapPending $ctx $settings $state.pointMapPending {Check-EventLimit} {param($n,$d)Record-Event $n $d};return
  }
  if(Invoke-FgoPointNpNotice $ctx $settings {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return}
 }
 if($ui.Scene -eq 'EventRewardRootComponent'){
  if(-not $state.before -or -not (Test-FgoEventProgressAdvanced $state.before (Read-FgoEventProgress $ctx ([int]$state.before.QuestId) {Check-EventLimit}))){throw 'An automatic event reward visit needs confirmed quest progress'}
  $panel=$ctx.reader.ReadEventRewardPanel([int]$state.warId)
  $close=@($ui.Widgets|Where-Object {$_.Type -eq 'UISprite' -and $_.Text -ceq 'btn_close01' -and $_.CenterVisible -and $_.PanelDepth -gt 100})
  if($panel.Tutorial -and $close.Count -eq 1){
   Event-Button 'btn_close01' UISprite '' {param($v)
    $fresh=$ctx.reader.ReadEventRewardPanel([int]$state.warId)
    return $v.SceneRoot -eq $panel.Root -and $fresh.Root -eq $panel.Root -and $fresh.EventId -eq $panel.EventId -and $fresh.HelpObject -eq $panel.HelpObject -and $fresh.Tutorial
   }
  }
  Event-Button 'icon_return_bg' UISprite '' {param($v)
   $fresh=$ctx.reader.ReadEventRewardPanel([int]$state.warId)
   return $v.SceneRoot -eq $panel.Root -and $fresh.Root -eq $panel.Root -and $fresh.EventId -eq $panel.EventId
  }
  $null=Wait-FgoFlow $ctx {param($v)$v.Scene -eq 'TerminalSceneComponent' -and $v.SceneState -eq 'Idle' -and -not $v.SceneChanging} 60
 }
 Invoke-FgoEventReward $ctx $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}
}
function Close-MapEventReward {
 $screen=Read-FgoEventSnapshot $ctx {Check-EventLimit}
 if($state.mapClearRewardPending){throw 'Map clear reward input is still unconfirmed; no underlying input sent'}
 if($state.terminalItemRewardPending){throw 'Terminal item display close is still unconfirmed; no underlying input sent'}
 if($state.terminalLandExperiencePending){throw 'Experience display close is still unconfirmed; no underlying input sent'}
 if($state.terminalMissionSilverPending){throw 'Silver grant display close is still unconfirmed; no underlying input sent'}
 if($state.terminalMaleSilverPending){throw 'Male silver grant display close is still unconfirmed; no underlying input sent'}
 if($state.terminalLandQpPending){throw 'QP display close is still unconfirmed; no underlying input sent'}
 if($state.terminalInterludeSeedPending){throw 'Seed display close is still unconfirmed; no underlying input sent'}
 if($state.terminalInterludeThreadPending){throw 'Thread display close is still unconfirmed; no underlying input sent'}
 if($state.terminalLaterDefenseBonePending){throw 'Later bone display close is still unconfirmed; no underlying input sent'}
 if($state.terminalLaterDefenseFluidPending){throw 'Fluid display close is still unconfirmed; no underlying input sent'}
 if($state.terminalTerritoryBellPending){throw 'Territory bell close is unconfirmed; no underlying input sent'}
 if($state.terminalInterludeCrownPending){throw 'Interlude crown close is unconfirmed; no underlying input sent'}
 if($state.terminalTerritoryStakePending){throw 'Territory stake close is unconfirmed; no underlying input sent'}
 if($state.terminalTerritorySeedPending){throw 'Territory seed close is unconfirmed; no underlying input sent'}
 if($state.terminalTerritoryIcePending){throw 'Territory ice close is unconfirmed; no underlying input sent'}
 if($state.terminalExtraDefenseFluidPending){throw 'Extra defense fluid close is unconfirmed; no underlying input sent'}
 if($state.terminalDefenseBonePending){throw 'Bone display close is still unconfirmed; no underlying input sent'}
 if($state.terminalSeventhStonePending){throw 'Stone display close is still unconfirmed; no underlying input sent'}
 if($state.terminalNinthStonePending){throw 'Ninth stone display close is still unconfirmed; no underlying input sent'}
 if($state.terminalTwelfthStonePending){throw 'Twelfth stone display close is still unconfirmed; no underlying input sent'}
 if($state.defenseNoticePending){throw 'Defense notice input is still unconfirmed; no underlying input sent'}
 if($state.defenseBothGroupsNoticePending){throw 'Both-group notice close is still unconfirmed; no underlying input sent'}
 if($state.defenseCompletionNoticePending){throw 'Defense completion notice is still unconfirmed; no underlying input sent'}
 if($state.terminalInterludeFeatherPending){throw 'Feather display close is still unconfirmed; no underlying input sent'}
 if($state.defenseLaterNoticePending){throw 'Later defense notice is still unconfirmed; no underlying input sent'}
 if($state.territoryReleaseNoticePending){throw 'Territory release notice is still unconfirmed; no underlying input sent'}
 if($screen.Scene -ceq 'TerminalSceneComponent'){

  if(Invoke-FgoTerminalLaterDefenseBone $ctx $settings.expectedEvent $state.laterDefensePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalLaterDefenseFluid $ctx $settings.expectedEvent $state.laterDefensePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalTerritoryBell $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalInterludeCrown $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalTerritoryStake $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalTerritorySeed $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalTerritoryIce $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoExtraDefenseFluid $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoDefenseBothGroupsNotice $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalInterludeFeather $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoDefenseLaterNotice $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoDefenseCompletionNotice $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalDefenseBone $ctx $settings.expectedEvent $state.requiredDefensePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalSeventhStone $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalNinthStone $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalTwelfthStone $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerritoryReleaseNotice $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoDefenseNotice $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalInterludeThread $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalInterludeSeed $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalLandQp $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalMissionSilver $ctx $settings.expectedEvent $state.before $state.missionQuestPending.objective {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalMaleSilver $ctx $settings.expectedEvent $state.before $state.missionQuestPending.objective {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalKingGold $ctx $settings.expectedEvent $state.before $state.missionQuestPending.objective {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalLandExperience $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  if(Invoke-FgoTerminalItemReward $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}){return $true}
  $mapReward=Get-FgoEventRewardAction $screen
  if(-not $mapReward -or $mapReward.kind -ceq 'event-reward-touch'){
   return (Invoke-FgoEventMapClearReward $ctx $settings.expectedEvent $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d})
  }
 }
 if($screen.Scene -ceq 'EventRewardRootComponent'){
  if(-not $state.before -or -not (Test-FgoEventProgressAdvanced $state.before (Read-FgoEventProgress $ctx ([int]$state.before.QuestId) {Check-EventLimit}))){throw 'A map reward tutorial needs confirmed quest progress'}
  Invoke-FgoEventMapRewardTutorial $ctx $settings.expectedEvent -CheckLimit {Check-EventLimit} -Record {param($n,$d)Record-Event $n $d}
  if($state.missionActionPending){throw 'Mission action chain is still pending; no underlying reward input sent'}
 }
 Close-EventReward
 return $true
}
function Open-ConfiguredEventFolder {
 if($settings.expectedMasterSkill){Assert-FgoEventTarget ($ctx.reader.ReadEventTarget(9208,80639)) $settings.expectedEvent}
 if($settings.raidTarget){
  $value=Read-FgoKingRaidTerminal $ctx $settings {Check-EventLimit} (Get-EventKingGoldPolicy);$state.warId=$value.WarId;$state.warName=$value.WarName;return $value
 }
 if($settings.pointMapNavigation -or $settings.expectedMasterSkill){
  Check-EventLimit
  if($ctx.target.versionCode -eq 506 -and $state.pointFarmContext.gate.QuestId -eq 94164009 -and -not $state.activeQuest -and -not $state.pending -and -not $state.pointMapPending){
   $proof=Confirm-FgoCompletedPointNinthMain $ctx $settings $state.pointFarmContext {Check-EventLimit}
   if($proof){Record-Event 'point-farm-context-retired' $proof}
  }
  $value=Open-FgoPointMapQuestList $ctx $settings $state.pointMapPending {Check-EventLimit} {param($n,$d)Record-Event $n $d} -HandleReward {Close-EventReward} -FarmContext $state.pointFarmContext
  if($state.pointFarmContext){$value=Add-FgoPointFarmGate $ctx $settings $value $state.pointFarmContext}
  $state.warId=$value.WarId;$state.warName=$value.WarName
  return $value
 }
 if($settings.navigationType -ceq 'map'){
  Check-EventLimit;Assert-FgoEventMapRuntime $ctx;$null=Close-MapEventReward
  if(-not $state.activeQuest -and -not $state.pending -and $state.laterDefensePending){Confirm-FgoLaterDefenseCompleted $ctx $settings.expectedEvent $state.laterDefensePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}}
  if(-not $state.activeQuest -and -not $state.pending -and $state.requiredDefensePending){Confirm-FgoRequiredDefenseCompleted $ctx $settings.expectedEvent $state.requiredDefensePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}}
  if(-not $state.activeQuest -and -not $state.pending -and $state.missionQuestPending.objective.MissionId -eq 80632007){Confirm-FgoHumanoidMissionQuestPending $ctx $settings.expectedEvent $state.missionQuestPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}}
  if(-not $state.activeQuest -and -not $state.pending -and $state.missionQuestPending.objective.MissionId -eq 80632008){Confirm-FgoKingMissionQuestPending $ctx $settings.expectedEvent $state.missionQuestPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}}
  if(-not $state.activeQuest -and -not $state.pending -and $state.missionQuestPending.objective.MissionId -eq 80632006){
   Confirm-FgoMaleMissionQuestPending $ctx $settings.expectedEvent $state.missionQuestPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
  }
  $value=Open-FgoEventMapQuestList $ctx $settings -CheckLimit {Check-EventLimit} -Record {param($n,$d)Record-Event $n $d} -HandleNotice {param($n)Event-CommonNotice $n} -HandleReward {Close-MapEventReward} -AvoidMasterMissionBanner
  $state.warId=$value.WarId;$state.warName=$value.WarName
  return $value
 }
 return Open-EventFolder
}
function Open-EventFolder {
 $readyUntil=[DateTimeOffset]::UtcNow.AddSeconds(120)
 do {
  Check-EventLimit;Close-EventReward
  $s=Read-FgoEventSnapshot $ctx {Check-EventLimit}
  if($commonNotice=Get-FgoCommonNotice $s){
   Event-CommonNotice $commonNotice
   $readyUntil=[DateTimeOffset]::UtcNow.AddSeconds(120);continue
  }
  $t=Read-FgoEventTerminal $ctx {Check-EventLimit}
  if($t.WarId -gt 0){break}
  $s=Read-FgoEventSnapshot $ctx {Check-EventLimit}
  $banners=@($s.Widgets|Where-Object {$_.Type -ceq 'UISprite' -and $_.CenterVisible -and $_.Text -match '^event_war_\d+$'})
  if(-not $banners.Count -and $state.before -and [DateTimeOffset]::UtcNow -lt $readyUntil -and (Test-FgoEventProgressAdvanced $state.before (Read-FgoEventProgress $ctx ([int]$state.before.QuestId) {Check-EventLimit}))){
   Start-Sleep -Milliseconds 250;continue
  }
  $banner=Get-FgoEventEntrance $s $eventTarget
  Event-Button $banner.Text UISprite '' {param($v)
   if($settings.expectedEvent){
    $freshTarget=$ctx.reader.ReadEventTarget($WarId,$settings.expectedEvent.eventId);Assert-FgoEventTarget $freshTarget $settings.expectedEvent
    if($freshTarget.BannerId -ne $eventTarget.BannerId){throw 'Event entrance banner changed before input'}
   }
   (Get-FgoEventEntrance $v $eventTarget).Address -eq $banner.Address
  }
  $null=Wait-FgoFlow $ctx {param($v)$v.Scene -eq 'TerminalSceneComponent' -and $v.SceneState -eq 'Idle'} 60
  $t=Read-FgoEventTerminal $ctx {Check-EventLimit}
  break
 }while($true)
 $expected=if($WarId){$WarId}elseif($state.warId -gt 0){$state.warId}else{$t.WarId}
 if($expected -le 0 -or $t.WarId -ne $expected){throw 'The open event does not match WarId'}
 if($settings.expectedEvent){
  Assert-FgoEventTarget ($ctx.reader.ReadEventTarget($expected,$settings.expectedEvent.eventId)) $settings.expectedEvent
  if($t.EventId -ne $settings.expectedEvent.eventId){throw 'The open event does not match the configured event ID'}
 }
 $state.warId=$expected;$state.warName=$t.WarName
 return $t
}
function Event-Child([string]$Name,[string[]]$Arguments,[switch]$ReturnStopped,[switch]$ReturnUnavailable,[switch]$ReturnUnsent,[switch]$ReturnSupportNotSelected){
 Check-EventLimit;$info=[Diagnostics.ProcessStartInfo]::new((Join-Path $PSHOME 'pwsh.exe'))
 $info.UseShellExecute=$false;$info.CreateNoWindow=$true;$info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true
 $info.StandardOutputEncoding=[Text.Encoding]::UTF8;$info.StandardErrorEncoding=[Text.Encoding]::UTF8
 foreach($arg in (@('-NoProfile','-File',(Join-Path $PSScriptRoot $Name))+$Arguments)){$info.ArgumentList.Add($arg)}
 $child=[Diagnostics.Process]::new();$child.StartInfo=$info
 $path=Join-Path $dir ($Name+'.'+[guid]::NewGuid().ToString('N')+'.json')
 try {
  if(-not $child.Start()){throw 'Event child did not start'}
  $output=$child.StandardOutput.ReadToEndAsync();$errors=$child.StandardError.ReadToEndAsync();$childWaitSeconds=Get-FgoEventSupportChildWaitSeconds $Name $settings $state.activeQuest;$deadline=[DateTimeOffset]::UtcNow.AddSeconds($childWaitSeconds)
  while(-not $child.WaitForExit(200)){Check-EventLimit;if([DateTimeOffset]::UtcNow -ge $deadline){throw "Event child timed out: $Name"}}
  $raw=if($output.Wait(3000)){$output.Result}else{''};$stderr=if($errors.Wait(3000)){$errors.Result}else{''};$raw|Set-Content -LiteralPath $path -Encoding utf8
  $stderr|Set-Content -LiteralPath ($path+'.stderr') -Encoding utf8
  $value=$raw|ConvertFrom-Json
  if($child.ExitCode -ne 0 -and -not (($ReturnStopped -and $value.status -eq 'stopped') -or ($ReturnUnavailable -and $value.status -eq 'unavailable') -or ($ReturnUnsent -and (Test-FgoEventSupportUnsent $value)) -or ($ReturnSupportNotSelected -and $Name -ceq 'Select-FgoSupport.ps1' -and (Test-FgoEventMapSupportZeroSelection $value)))){throw "Event child stopped: $Name; $($value.reason); see $path"}
  return $value
 }finally{if($child.Id -and -not $child.HasExited){$child.Kill($true);$child.WaitForExit()};$child.Dispose()}
}
try {
 if($PrepareOnly -and ($Inspect -or $Farm -or $Continuous -or $UseSilverApples -or $RetryFailedQuest -or $PSBoundParameters.ContainsKey('MaxRuns'))){throw 'PrepareOnly cannot be combined with inspection, retries or farming options'}
 if(($Continuous -or $UseSilverApples) -and -not $Farm){throw 'Continuous operation and silver apples require the explicit quest farming mode'}
 if(-not $ConfigPath){$ConfigPath=Join-Path $repo 'presets/fgo-event/main.json'}
 $settings=Read-FgoEventConfig $ConfigPath
 if($settings.expectedEvent){
  if($WarId -and $WarId -ne $settings.expectedEvent.warId){throw 'WarId conflicts with the configured event'}
  $WarId=[int]$settings.expectedEvent.warId
 }
 if($Raid -and (-not $settings.raidTarget -or $UseSilverApples -or ($Continuous -and -not $UseGoldApples))){throw 'Raid mode requires its scoped target; continuous operation requires bounded gold recovery'}
 if($UseGoldApples -and ((-not $Raid -and (-not $Farm -or -not $settings.expectedMasterSkill)) -or $UseSilverApples -or $Inspect -or $PrepareOnly -or $PreparePartyOnly -or -not $PSBoundParameters.ContainsKey('GoldAppleLimit') -or $GoldRecoveryId -cnotmatch '^[0-9a-f]{32}$')){throw 'Gold recovery requires a supported quest, explicit limit and a durable request ID'}
 if(-not $UseGoldApples -and ($GoldRecoveryId -or $PSBoundParameters.ContainsKey('GoldAppleLimit'))){throw 'Gold recovery parameters require UseGoldApples'}
 if($UseGoldApples){$state.useGoldApples=$true;$state.goldApplesUsed=0;$state.goldAppleLimit=$GoldAppleLimit;$state.goldRecoveryId=$GoldRecoveryId}
 if($Raid -and -not $settings.raidBattleProcedureReady -and -not $PreparePartyOnly -and -not $Inspect -and -not $PrepareOnly){throw 'Raid battle procedure is pending; stopped before gameplay'}
 if($settings.raidTarget -and -not $Raid){throw 'King raid settings require explicit Raid mode'}
 if($Farm){if($settings.navigationType -ceq 'map'){throw 'Map navigation currently supports event main progression, not fixed quest farming'};if(-not $settings.expectedQuest -or (-not $settings.waves -and -not ($Raid -and $settings.partyRouting))){throw 'Farm mode requires an explicit quest and wave plan or verified raid party policy'};$settings.farmMode=$true}
 elseif($settings.waves){throw 'Wave farming presets require -Farm'}
 if($Farm -and -not $Raid){
  $root=Get-FgoQuestFarmStateRoot $root $settings
  $statePath=Join-Path $root 'state.json'
  $dir=Join-Path $root $runPath
  $state.evidence=$dir
 }
 New-Item -ItemType Directory -Path $dir -Force|Out-Null
 if($PSBoundParameters.ContainsKey('MaxRuns')){$settings.maxQuests=$MaxRuns}
 $settings|ConvertTo-Json -Depth 10|Set-Content -LiteralPath (Join-Path $dir 'configuration.json') -Encoding utf8
 try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true}
 if(-not $locked){throw 'Another FGO flow is running; event automation did not start'}
 if(-not $Inspect -and (Test-Path -LiteralPath $stopPath)){Remove-Item -LiteralPath $stopPath}
 if(-not $Inspect -and (Test-Path -LiteralPath $statePath)){
  $preserveSavedState=$true
  $previous=Get-Content -LiteralPath $statePath -Raw|ConvertFrom-Json -AsHashtable
  if($previous.goldRecoveryId){
   if(-not $UseGoldApples -or $previous.goldRecoveryId -cne $GoldRecoveryId -or $previous.goldAppleLimit -ne $GoldAppleLimit){
    $preserveSavedState=$true;throw 'Existing gold recovery request/budget must not be replaced on resume'
   }
   $state.goldApplesUsed=[int]$previous.goldApplesUsed;$state.goldRecoveryOwner=$previous.goldRecoveryOwner
   if($settings.expectedMasterSkill){$completed=[int]$previous.completedPhases;$state.completedPhases=$completed}
  }
  if($previous.activeQuest){
   $state.activeQuest=$previous.activeQuest;$state.before=$previous.before;$state.warId=$previous.warId;$state.warName=$previous.warName;$state.pending=$previous.pending;$state.battleCompleted=$previous.battleCompleted
   if($settings.navigationType -ceq 'map'){Set-FgoEventMapSupportOrigin $state.pending $previous.evidence}
   $state.confirmedHand=$previous.confirmedHand;$resumeHand=$previous.confirmedHand;$state.battleEnded=$previous.battleEnded;$state.activeQuestKind=$previous.activeQuestKind
   if($previous.waveReceipts){$state.waveReceipts=@($previous.waveReceipts)}
   if($WarId -and $WarId -ne $state.warId){throw 'An unfinished quest belongs to another event; finish it before changing WarId'}
  }
  elseif($previous.before){$state.before=$previous.before;$state.warId=$previous.warId;$state.warName=$previous.warName}
  if($previous.missionActionPending){$state.missionActionPending=$previous.missionActionPending;throw 'Previous mission action chain is unconfirmed; inspect its owned queue before resuming. No underlying input sent.'}
  if($previous.missionPending){$state.missionPending=$previous.missionPending}
  if($previous.mapListReturnPending){$state.mapListReturnPending=$previous.mapListReturnPending}
  if($previous.mapCameraPending){$state.mapCameraPending=$previous.mapCameraPending}
  if($previous.missionRouteContext){$state.missionRouteContext=$previous.missionRouteContext}
  if($previous.missionRoutePending){$state.missionRoutePending=$previous.missionRoutePending}
  if($previous.missionScrollPending){$state.missionScrollPending=$previous.missionScrollPending}
  if($previous.missionClearScrollPending){$state.missionClearScrollPending=$previous.missionClearScrollPending}
  if($previous.kingMissionBaseline){$state.kingMissionBaseline=$previous.kingMissionBaseline}
  if($previous.eleventhStorySkipHistory){$state.eleventhStorySkipHistory=@($previous.eleventhStorySkipHistory);foreach($entry in $state.eleventhStorySkipHistory){Assert-FgoEleventhStorySkipSource $entry}}
  if($previous.terminalKingGoldPending){$state.terminalKingGoldPending=$previous.terminalKingGoldPending}
  if($previous.missionFilterPending){$state.missionFilterPending=$previous.missionFilterPending}
  if($previous.missionFilterTarget){$state.missionFilterTarget=$previous.missionFilterTarget}
  if($previous.mapIoriWarningPending){$state.mapIoriWarningPending=$previous.mapIoriWarningPending}
  if($previous.mapIoriAutoPending){$state.mapIoriAutoPending=$previous.mapIoriAutoPending}
  if($previous.mapIoriConfirmPending){$state.mapIoriConfirmPending=$previous.mapIoriConfirmPending}
  if($previous.partyRouteReceipt){$state.partyRouteReceipt=$previous.partyRouteReceipt}
  if($previous.kingRaidSupport){$state.kingRaidSupport=$previous.kingRaidSupport}
  if($previous.kingRaidResume){$state.kingRaidResume=$previous.kingRaidResume}
  if($previous.partyRouteSwitchPending){$state.partyRouteSwitchPending=$previous.partyRouteSwitchPending}
  if($previous.partyAutoReceipt){$state.partyAutoReceipt=$previous.partyAutoReceipt}
  if($previous.tenthIoriAutoPending){$state.tenthIoriAutoPending=$previous.tenthIoriAutoPending}
  if($previous.twelfthIoriAutoPending){Assert-FgoTwelfthIoriIntent $previous.twelfthIoriAutoPending;$state.twelfthIoriAutoPending=$previous.twelfthIoriAutoPending}
  if($previous.mapNpcSupportPending){$state.mapNpcSupportPending=$previous.mapNpcSupportPending}
  if($previous.terminalLandExperiencePending){$state.terminalLandExperiencePending=$previous.terminalLandExperiencePending}
  if($previous.terminalMissionSilverPending){$state.terminalMissionSilverPending=$previous.terminalMissionSilverPending}
  if($previous.terminalMaleSilverPending){$state.terminalMaleSilverPending=$previous.terminalMaleSilverPending}
  if($previous.terminalLandQpPending){$state.terminalLandQpPending=$previous.terminalLandQpPending}
  if($previous.terminalInterludeSeedPending){$state.terminalInterludeSeedPending=$previous.terminalInterludeSeedPending}
  if($previous.terminalInterludeThreadPending){$state.terminalInterludeThreadPending=$previous.terminalInterludeThreadPending}
  if($previous.terminalSeventhStonePending){$state.terminalSeventhStonePending=$previous.terminalSeventhStonePending}
  if($previous.terminalNinthStonePending){$state.terminalNinthStonePending=$previous.terminalNinthStonePending}
  if($previous.terminalTwelfthStonePending){$state.terminalTwelfthStonePending=$previous.terminalTwelfthStonePending}
  if($previous.defenseNoticePending){$state.defenseNoticePending=$previous.defenseNoticePending}
  if($previous.defenseLaterNoticePending){$state.defenseLaterNoticePending=$previous.defenseLaterNoticePending}
  if($previous.territoryReleaseNoticePending){$state.territoryReleaseNoticePending=$previous.territoryReleaseNoticePending}
  if($previous.terminalInterludeFeatherPending){$state.terminalInterludeFeatherPending=$previous.terminalInterludeFeatherPending}
  if($previous.defenseBothGroupsNoticePending){$state.defenseBothGroupsNoticePending=$previous.defenseBothGroupsNoticePending}
  if($previous.defenseCompletionNoticePending){$state.defenseCompletionNoticePending=$previous.defenseCompletionNoticePending}
  if($previous.terminalLaterDefenseBonePending){$state.terminalLaterDefenseBonePending=$previous.terminalLaterDefenseBonePending}
  if($previous.terminalLaterDefenseFluidPending){$state.terminalLaterDefenseFluidPending=$previous.terminalLaterDefenseFluidPending}
  if($previous.terminalTerritoryBellPending){$state.terminalTerritoryBellPending=$previous.terminalTerritoryBellPending}
  if($previous.terminalInterludeCrownPending){$state.terminalInterludeCrownPending=$previous.terminalInterludeCrownPending}
  if($previous.terminalTerritoryStakePending){$state.terminalTerritoryStakePending=$previous.terminalTerritoryStakePending}
  if($previous.terminalTerritorySeedPending){$state.terminalTerritorySeedPending=$previous.terminalTerritorySeedPending}
  if($previous.terminalTerritoryIcePending){$state.terminalTerritoryIcePending=$previous.terminalTerritoryIcePending}
  if($previous.terminalExtraDefenseFluidPending){$state.terminalExtraDefenseFluidPending=$previous.terminalExtraDefenseFluidPending}
  if($previous.terminalDefenseBonePending){$state.terminalDefenseBonePending=$previous.terminalDefenseBonePending}
  if($previous.laterDefenseRoute){$state.laterDefenseRoute=$previous.laterDefenseRoute}
  if($previous.laterDefenseRoutePending){$state.laterDefenseRoutePending=$previous.laterDefenseRoutePending}
  if($previous.laterDefensePending){$state.laterDefensePending=$previous.laterDefensePending}
  if($previous.requiredDefenseRoute){$state.requiredDefenseRoute=$previous.requiredDefenseRoute}
  if($previous.requiredDefenseRoutePending){$state.requiredDefenseRoutePending=$previous.requiredDefenseRoutePending}
  if($previous.requiredDefensePending){$state.requiredDefensePending=$previous.requiredDefensePending}
  if($previous.mapPartyStartPending){$state.mapPartyStartPending=$previous.mapPartyStartPending;if(-not $state.activeQuest){throw 'Saved map party start has no active quest; no retry'}}
  if($previous.missionQuestBaseline){$state.missionQuestBaseline=$previous.missionQuestBaseline}
  if($previous.missionQuestPending){$state.missionQuestPending=$previous.missionQuestPending}
  if($previous.terminalItemRewardPending){$state.terminalItemRewardPending=$previous.terminalItemRewardPending;Set-FgoTerminalRewardAttemptStamp $repo $state.terminalItemRewardPending $previous.evidence}
  if($previous.mapStorySkipPending){$state.mapStorySkipPending=$previous.mapStorySkipPending}
  if($previous.listStorySkipPending){$state.listStorySkipPending=$previous.listStorySkipPending}
  if($previous.pointNpcPending){$state.pointNpcPending=$previous.pointNpcPending;if(-not $settings.pointMapNavigation -or $state.activeQuest.QuestId -ne 94164003 -or $state.pending){throw 'Saved point NPC input has no unique active quest; no retry'}}
  if($previous.pointFarmContext){if(-not $settings.pointMapNavigation){throw 'Saved point-farm context has no configured point event'};Assert-FgoPointFarmContextShape $previous.pointFarmContext;$state.pointFarmContext=$previous.pointFarmContext}
  if($previous.pointMapPending){
   $state.pointMapPending=$previous.pointMapPending
   if((-not $settings.pointMapNavigation -and -not $settings.expectedMasterSkill) -or $state.activeQuest -or $state.pending){throw 'Saved point-map input conflicts with another quest or input; no retry'}
  }
  if($previous.mapClearRewardPending){$state.mapClearRewardPending=$previous.mapClearRewardPending}
  if($previous.noticePending){$state.noticePending=$previous.noticePending;$state.noticePendingEvidence=if($previous.noticePendingEvidence){$previous.noticePendingEvidence}else{$previous.evidence}}
  if($previous.pending.data.kind -ceq 'map-entrance'){$state.pending=$previous.pending;throw 'Previous map entrance is unconfirmed; inspect the saved receipt before resuming. No automatic retry.'}
  if($previous.pending.data.kind -cin @('map-spot','map-tutorial')){$state.pending=$previous.pending}
  if($previous.apRecoveryPending){
   $state.apRecoveryPending=$previous.apRecoveryPending
   if(-not ($settings.expectedMasterSkill -and $UseGoldApples)){throw 'Previous apple consumption requires inspection; no automatic retry'}
   if(-not $state.apRecoveryPending.originRun){$state.apRecoveryPending.originRun=$previous.evidence}
  }
  $preserveSavedState=$false
 }
 if($settings.navigationType -ceq 'map' -and $state.pending.action -ceq 'battle-input-attempt' -and $state.pending.data.action -ceq 'CS3-L' -and (Test-FgoTenthIoriScope $settings.expectedEvent $state.activeQuest)){
  Set-FgoTenthIoriSkillOrigin $repo $settings.expectedEvent $state $previous.evidence
 }
 if($PrepareOnly -and ($state.activeQuest -or $state.pending)){throw 'Finish or inspect the saved active quest before preparing another event'}
 if($Launch -and -not $Inspect){$stage='launch';& (Join-Path $PSScriptRoot 'Start-FgoManaged.ps1')|Out-Host}
 $stage='runtime'
 # Load the shared flow and battle types together once in this independent worker.
 if(-not ('FgoFlowReader' -as [type])){
  Add-Type -Path @('GuestMemory.cs','HostMemory.cs','BattleReader.cs','SkillTargetReader.cs','ResultReader.cs','ResultNavigationReader.cs','AutomationSession.cs','RuntimeDiscovery.cs','SupportReader.cs','SupportMetadata.cs','RuntimeCatalog.cs','FlowReader.cs','FlowShop.cs','FlowQuest.cs','EventReader.cs','EventMapReader.cs','EventMapIoriPartyReader.cs','EventPartyRouteReader.cs','EventKingRaidReader.cs','EventPointNpcPartyReader.cs','EventPointNpRewardReader.cs','EventPointFarmReader.cs','EventTenthIoriReader.cs','EventTwelfthIoriReader.cs','EventMapMissionReader.cs','EventMissionServantReward.cs','EventFemaleMissionReader.cs','EventMachineMissionReader.cs','EventTerminalRewards.cs','EventRequiredDefenseReader.cs','EventLaterDefenseReader.cs','EventHumanoidMissionReader.cs','EventKingMissionReader.cs','EventMissionEfficiencyReader.cs'|ForEach-Object {Join-Path $lib $_})
 }
 $runtimeDeadline=[DateTimeOffset]::UtcNow.AddSeconds(120)
 do {
  Check-EventLimit
  try{$ctx=New-FgoFlowContext -Repo $repo;break}catch{
   if($Inspect -or -not (Test-FgoRetryableLoginDiscoveryFailure $_.Exception.GetBaseException().Message) -or [DateTimeOffset]::UtcNow -ge $runtimeDeadline){throw}
   Start-Sleep -Milliseconds 750
  }
 }while($true)
 if($settings.navigationType -ceq 'map'){Assert-FgoEventMapRuntime $ctx}
 $ctx.eventPath=Join-Path $dir 'flow-events.jsonl'
 if($state.noticePending){
  if($Inspect -or $PrepareOnly -or $settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Previous common notice input is unconfirmed; no automatic retry'}
  foreach($key in $state.Keys){if($key -cmatch 'Pending$' -and $key -cne 'noticePending' -and $null -ne $state[$key]){throw 'Another pending input prevents login successor confirmation'}}
  $stage='resume-login-defense-successor'
  Confirm-FgoDefenseLoginSuccessor $ctx $settings.expectedEvent $state.before $state.noticePending $state.noticePendingEvidence {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 $s=Read-FgoEventSnapshot $ctx {Check-EventLimit}
 if(-not $Inspect -and ($s.Scene -eq 'TitleRootComponent' -or -not $s.Scene)){
  $stage='login';$s=Initialize-FgoMemoryLogin $ctx 180 -CheckLimit {Check-EventLimit} -ReadyOverride {
   param($v)
   return $state.before -and (Get-FgoEventRewardAction $v) -and (Test-FgoEventProgressAdvanced $state.before (Read-FgoEventProgress $ctx ([int]$state.before.QuestId) {Check-EventLimit}))
  }
 }
 if($settings.expectedEvent -and $s.Scene -and $s.Scene -cne 'TitleRootComponent'){
  $stage='event-identity'
  if($settings.expectedMasterSkill -and $ctx.target.versionCode -ne 506){throw 'Unsupported build for the fixed-quest master skill'}
  $eventTarget=$ctx.reader.ReadEventTarget($WarId,$settings.expectedEvent.eventId)
  Assert-FgoEventTarget $eventTarget $settings.expectedEvent
 }
 if($UseGoldApples){$goldInv=$ctx.reader.ReadSilverApInventory();if(-not $state.goldRecoveryOwner){$state.goldRecoveryOwner=$goldInv.Owner};$null=Test-FgoKingRaidGoldBudget (Get-EventKingGoldPolicy) $goldInv;Save-EventState}
 if($Inspect){
  if($settings.navigationType -ceq 'map'){
   Assert-FgoEventMapRuntime $ctx
   $t=Read-FgoEventMapTerminal $ctx {Check-EventLimit};$map=$null;$selection=$null
   if($t.WarId -eq $WarId -and -not $t.Terminal.InputEnabled){$map=Read-FgoEventMap $ctx $WarId {Check-EventLimit};if(-not $map.ListInputEnabled){$selection=Get-FgoEventMapSelection $map}}
   elseif($t.WarId -eq $WarId -and $t.Terminal.InputEnabled){$selection=Get-FgoEventQuestSelection $t $WarId $settings {param($id)Read-FgoEventProgress $ctx $id {Check-EventLimit}}}
   $preview=@{status='preview';source='host-memory';navigationType='map';versionCode=$ctx.target.versionCode;target=$eventTarget;warId=$t.WarId;eventId=$t.EventId;map=$map;selection=$selection;nextQuest=$selection.quest;inputSent=0;evidence=$dir}
   $preview|ConvertTo-Json -Depth 10|Set-Content -LiteralPath (Join-Path $dir 'result.json') -Encoding utf8
   $preview|ConvertTo-Json -Depth 10;return
  }
  $t=$null
  if($s.Scene -ceq 'TerminalSceneComponent' -and $s.SceneState -ceq 'Idle' -and -not $s.SceneChanging){
   $t=Read-FgoEventTerminal $ctx {Check-EventLimit}
   $s=Read-FgoEventSnapshot $ctx {Check-EventLimit}
  }
  $readiness=Get-FgoEventReadiness $s $t $WarId
  $selection=if($readiness.ready){Get-FgoEventQuestSelection $t $t.WarId $settings {param($questId)Read-FgoEventProgress $ctx $questId {Check-EventLimit}}}else{$null}
  $preview=@{status='preview';source='host-memory';versionCode=$ctx.target.versionCode;target=$eventTarget;scene=$s.Scene;sceneState=$s.SceneState;readiness=$readiness;warId=$t.WarId;eventId=$t.EventId;warName=$t.WarName;nextQuest=$selection.quest;selection=$selection;quests=@($t.Quests|Where-Object {$null -ne $_});inputSent=0;evidence=$dir}
  $preview|ConvertTo-Json -Depth 7|Set-Content -LiteralPath (Join-Path $dir 'result.json') -Encoding utf8
  $preview|ConvertTo-Json -Depth 7
  return
 }
 if($state.terminalItemRewardPending){
  if($settings.navigationType -cne 'map' -or $state.mapClearRewardPending){throw 'Saved terminal item display requires its unique map-event context'}
  $stage='resume-terminal-item-display'
  Complete-FgoTerminalItemReward $ctx $settings.expectedEvent $state.terminalItemRewardPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalLandExperiencePending){
  if($settings.navigationType -cne 'map'){throw 'Saved territory experience display requires its map event'}
  $stage='resume-terminal-land-experience'
  Complete-FgoTerminalLandExperience $ctx $settings.expectedEvent $state.terminalLandExperiencePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalMissionSilverPending){
  if($settings.navigationType -cne 'map'){throw 'Saved silver display requires its map event'}
  $stage='resume-terminal-mission-silver'
  Complete-FgoTerminalMissionSilver $ctx $settings.expectedEvent $state.terminalMissionSilverPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalMaleSilverPending){
  if($settings.navigationType -cne 'map'){throw 'Saved male silver display requires map navigation'}
  $stage='resume-terminal-male-silver'
  Complete-FgoTerminalMaleSilver $ctx $settings.expectedEvent $state.terminalMaleSilverPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalLandQpPending){
  if($settings.navigationType -cne 'map'){throw 'Saved territory QP display requires its map event'}
  $stage='resume-terminal-land-qp'
  Complete-FgoTerminalLandQp $ctx $settings.expectedEvent $state.terminalLandQpPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalInterludeSeedPending){
  if($settings.navigationType -cne 'map'){throw 'Saved seed display requires its map event'}
  $stage='resume-terminal-interlude-seed'
  Complete-FgoTerminalInterludeSeed $ctx $settings.expectedEvent $state.terminalInterludeSeedPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.defenseLaterNoticePending){
  if($settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Saved later defense notice conflicts with quest input'}
  $stage='resume-defense-later-notice';Complete-FgoDefenseLaterNotice $ctx $settings.expectedEvent $state.defenseLaterNoticePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.territoryReleaseNoticePending){
  if($settings.navigationType -cne 'map' -or $state.pending -or $state.activeQuest){throw 'Saved territory notice conflicts with active input'}
  $stage='resume-territory-release-notice';Complete-FgoTerritoryReleaseNotice $ctx $settings.expectedEvent $state.territoryReleaseNoticePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalInterludeFeatherPending){
  if($settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Saved feather display conflicts with quest input'}
  $stage='resume-terminal-interlude-feather';Complete-FgoTerminalInterludeFeather $ctx $settings.expectedEvent $state.terminalInterludeFeatherPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.defenseCompletionNoticePending){
  if($settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Saved completion notice conflicts with quest input'}
  $stage='resume-defense-completion-notice';Complete-FgoDefenseCompletionNotice $ctx $settings.expectedEvent $state.defenseCompletionNoticePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalLaterDefenseBonePending){
  if($settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Saved later bone display conflicts with quest input'}
  $stage='resume-terminal-later-defense-bone';Complete-FgoTerminalLaterDefenseBone $ctx $settings.expectedEvent $state.terminalLaterDefenseBonePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalLaterDefenseFluidPending){
  if($settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Saved fluid display conflicts with quest input'}
  $stage='resume-terminal-later-defense-fluid';Complete-FgoTerminalLaterDefenseFluid $ctx $settings.expectedEvent $state.terminalLaterDefenseFluidPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalExtraDefenseFluidPending){
  if($settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Saved extra defense fluid conflicts with quest input'}
  $stage='resume-terminal-extra-defense-fluid';Complete-FgoExtraDefenseFluid $ctx $settings.expectedEvent $state.terminalExtraDefenseFluidPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalTerritoryBellPending){
  if($settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Saved territory bell display conflicts with quest input'}
  $stage='resume-terminal-territory-bell';Complete-FgoTerminalTerritoryBell $ctx $settings.expectedEvent $state.terminalTerritoryBellPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalInterludeCrownPending){
  if($settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Saved interlude crown display conflicts with quest input'}
  $stage='resume-terminal-interlude-crown';Complete-FgoTerminalInterludeCrown $ctx $settings.expectedEvent $state.terminalInterludeCrownPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalTerritoryStakePending){
  if($settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Saved territory stake display conflicts with quest input'}
  $stage='resume-terminal-territory-stake';Complete-FgoTerminalTerritoryStake $ctx $settings.expectedEvent $state.terminalTerritoryStakePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalTerritorySeedPending){
  if($settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Saved territory seed display conflicts with quest input'}
  $stage='resume-terminal-territory-seed';Complete-FgoTerminalTerritorySeed $ctx $settings.expectedEvent $state.terminalTerritorySeedPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalTerritoryIcePending){
  if($settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Saved ice display conflicts with quest input'}
  $stage='resume-terminal-territory-ice';Complete-FgoTerminalTerritoryIce $ctx $settings.expectedEvent $state.terminalTerritoryIcePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalDefenseBonePending){
  if($settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Saved bone display conflicts with quest input'}
  $stage='resume-terminal-defense-bone';Complete-FgoTerminalDefenseBone $ctx $settings.expectedEvent $state.terminalDefenseBonePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.laterDefenseRoutePending){
  if($settings.navigationType -cne 'map' -or -not $state.laterDefenseRoute -or $state.activeQuest -or $state.pending){throw 'Saved later defense movement conflicts with quest input'}
  $stage='resume-later-defense-route';Complete-FgoLaterDefenseRoutePending $ctx $settings.expectedEvent $state.laterDefenseRoute $state.laterDefenseRoutePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.requiredDefenseRoutePending){
  if($settings.navigationType -cne 'map' -or -not $state.requiredDefenseRoute -or $state.activeQuest -or $state.pending){throw 'Saved required defense movement conflicts with quest input'}
  $stage='resume-required-defense-route';Complete-FgoRequiredDefenseRoutePending $ctx $settings.expectedEvent $state.requiredDefenseRoute $state.requiredDefenseRoutePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.defenseBothGroupsNoticePending){
  if($settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Saved both-group notice conflicts with quest input'}
  $stage='resume-defense-both-groups-notice';Complete-FgoDefenseBothGroupsNotice $ctx $settings.expectedEvent $state.defenseBothGroupsNoticePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.defenseNoticePending){
  if($settings.navigationType -cne 'map' -or $state.activeQuest -or $state.pending){throw 'Saved defense notice conflicts with quest input'}
  $stage='resume-defense-notice'
  Complete-FgoDefenseNotice $ctx $settings.expectedEvent $state.defenseNoticePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalSeventhStonePending){
  if($settings.navigationType -cne 'map' -or $state.pending -or $state.activeQuest){throw 'Saved stone display conflicts with active quest input'}
  $stage='resume-terminal-seventh-stone'
  Complete-FgoTerminalSeventhStone $ctx $settings.expectedEvent $state.terminalSeventhStonePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalNinthStonePending){
  if($settings.navigationType -cne 'map' -or $state.pending -or $state.activeQuest){throw 'Saved ninth stone display conflicts with active quest input'}
  $stage='resume-terminal-ninth-stone'
  Complete-FgoTerminalNinthStone $ctx $settings.expectedEvent $state.terminalNinthStonePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalTwelfthStonePending){
  if($settings.navigationType -cne 'map' -or $state.pending -or $state.activeQuest){throw 'Saved twelfth stone display conflicts with active quest input'}
  $stage='resume-terminal-twelfth-stone'
  Complete-FgoTerminalTwelfthStone $ctx $settings.expectedEvent $state.terminalTwelfthStonePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.terminalInterludeThreadPending){
  if($settings.navigationType -cne 'map'){throw 'Thread display requires map navigation'}
  $stage='resume-terminal-interlude-thread'
  Complete-FgoTerminalInterludeThread $ctx $settings.expectedEvent $state.terminalInterludeThreadPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.mapClearRewardPending){
  if($settings.navigationType -cne 'map'){throw 'Saved map clear reward requires its original map event'}
  $stage='resume-map-clear-reward'
  Complete-FgoEventMapClearReward $ctx $settings.expectedEvent $state.mapClearRewardPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.pending.data.kind -ceq 'support' -and $settings.navigationType -ceq 'map'){
  $stage='resume-map-support'
  if(@(Get-ChildItem -LiteralPath $state.pending.data.originRun -Filter 'Select-FgoSupport.ps1.*.json').Count){
   Confirm-FgoEventMapSupportPending $ctx $state.activeQuest $state.before $state.pending $state.pending.data.originRun {Check-EventLimit} {param($n,$d)Record-Event $n $d}
  }else{
   Confirm-FgoEventMapInterruptedNpcSearch $ctx $settings.expectedEvent $state.activeQuest $state.before $state.pending $previous {Check-EventLimit} {param($n,$d)Record-Event $n $d}
  }
 }
 if($state.terminalKingGoldPending){
  $stage='resume-king-gold-display'
  Complete-FgoTerminalKingGold $ctx $settings.expectedEvent $state.terminalKingGoldPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.missionClearScrollPending){
  if($settings.navigationType -cne 'map'){throw 'Saved CLEAR mission scroll requires its original map event'}
  $stage='resume-CLEAR-mission-scroll'
  Resume-FgoClearMissionScroll $ctx $settings.expectedEvent $state {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.missionScrollPending){
  if($settings.navigationType -cne 'map'){throw 'Saved mission scroll requires its original map event'}
  $stage='resume-mission-scroll'
  Confirm-FgoEventMissionScrollPending $ctx $settings.expectedEvent $state.missionScrollPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.missionFilterPending){
  if($settings.navigationType -cne 'map'){throw 'Saved mission filter requires its original map event'}
  $stage='resume-mission-filter'
  $null=Confirm-FgoEventMissionFilterPending $ctx $settings.expectedEvent $state.missionFilterPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.missionFilterTarget){
  if($settings.navigationType -cne 'map'){throw 'Saved mission filter target requires its original map event'}
  $stage='resume-mission-filter-target'
  Set-FgoEventMissionClearFilter $ctx $settings.expectedEvent ([int]$state.missionFilterTarget.MissionId) $state.missionFilterTarget {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.partyRouteSwitchPending){
  $stage='resume-party-route-switch';Complete-FgoRoutedPartySwitch $ctx $state.activeQuest $state.before $state.partyRouteSwitchPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.mapIoriWarningPending){
  if(($settings.navigationType -cne 'map' -and -not ($settings.pointMapNavigation -and (Test-FgoPointEighthPartyScope $settings.expectedEvent $state.activeQuest))) -or -not $state.activeQuest){throw 'Saved Iori warning requires its active map quest'}
  $stage='resume-iori-warning-close'
  Complete-FgoEventMapIoriWarningClose $ctx $settings.expectedEvent $state.activeQuest $state.mapIoriWarningPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.mapIoriAutoPending){
  if(($settings.navigationType -cne 'map' -and -not ($settings.pointMapNavigation -and (Test-FgoPointEighthPartyScope $settings.expectedEvent $state.activeQuest))) -or -not $state.activeQuest){throw 'Saved Iori auto-formation requires its active map quest'}
  $stage='resume-iori-auto-open'
  Complete-FgoEventMapIoriAutoOpen $ctx $settings.expectedEvent $state.activeQuest $state.mapIoriAutoPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.tenthIoriAutoPending){
  $stage='resume-tenth-iori-auto'
  if($settings.navigationType -cne 'map' -or -not (Test-FgoTenthIoriScope $settings.expectedEvent $state.activeQuest) -or $state.pending){throw 'Saved tenth Iori input has no unique prepared quest'}
  Complete-FgoTenthIoriAuto $ctx $settings.expectedEvent $state.tenthIoriAutoPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.twelfthIoriAutoPending){
  if($settings.navigationType -cne 'map' -or -not (Test-FgoTwelfthIoriScope $settings.expectedEvent $state.activeQuest)){throw 'Saved twelfth auto formation has another quest'}
  $stage='resume-twelfth-iori-auto'
  Complete-FgoTwelfthIoriAuto $ctx $settings.expectedEvent $state.twelfthIoriAutoPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.mapIoriConfirmPending){
  if(($settings.navigationType -cne 'map' -and -not ($settings.pointMapNavigation -and (Test-FgoPointEighthPartyScope $settings.expectedEvent $state.activeQuest))) -or -not $state.activeQuest){throw 'Saved Iori automatic formation execution requires its active map quest'}
  $stage='resume-iori-auto-confirm'
  Complete-FgoEventMapIoriAutoConfirm $ctx $settings.expectedEvent $state.activeQuest $state.mapIoriConfirmPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.mapNpcSupportPending){
  if($settings.navigationType -cne 'map' -or -not $state.activeQuest){throw 'Saved NPC support requires its active map quest'}
  $stage='resume-map-npc-support'
  Complete-FgoEventMapNpcSupport $ctx $settings.expectedEvent $state.activeQuest $state.mapNpcSupportPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.missionPending){
  if($settings.navigationType -cne 'map' -or -not $state.before.Owner){throw 'Saved mission input requires its map event and user identity'}
  $stage='resume-mission-receipt'
  Confirm-FgoEventMissionPending $ctx $settings.expectedEvent $state.missionPending ([ulong]$state.before.Owner) {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.mapCameraPending){
  if($settings.navigationType -cne 'map' -or $state.pending -or $state.activeQuest){throw 'Saved main map camera input conflicts with quest input'}
  $stage='resume-main-map-camera'
  Resume-FgoMainMapCamera $ctx $settings.expectedEvent $state {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.mapListReturnPending){
  if($settings.navigationType -cne 'map'){throw 'Saved map list return requires its original map event'}
  $stage='resume-map-list-return'
  Complete-FgoEventMapListReturn $ctx $settings.expectedEvent $state.mapListReturnPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.missionRoutePending){
  if(-not $state.missionRouteContext){throw 'Mission route pending has no saved context'}
  $stage='resume-mission-route'
  Complete-FgoRequiredMissionRoutePending $ctx $settings.expectedEvent $state.missionRouteContext $state.missionRoutePending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.pending.data.kind -cin @('map-spot','map-tutorial')){
  if($settings.navigationType -cne 'map' -or -not $settings.expectedEvent){throw 'A pending map tutorial requires its original map event configuration'}
  $stage='resume-map-navigation'
  if($state.pending.data.kind -ceq 'map-tutorial'){Confirm-FgoEventMapTutorialPending $ctx $settings.expectedEvent $state.pending -CheckLimit {Check-EventLimit} -Record {param($n,$d)Record-Event $n $d}}
  else{Confirm-FgoEventMapSpotPending $ctx $settings.expectedEvent $state.pending -CheckLimit {Check-EventLimit} -Record {param($n,$d)Record-Event $n $d}}
 }
 if($PrepareOnly){
  $stage='event-entrance';$t=Open-ConfiguredEventFolder
  $s=Read-FgoEventSnapshot $ctx {Check-EventLimit};$readiness=Get-FgoEventReadiness $s $t $WarId
  if(-not $readiness.ready){throw "Event preparation stopped: $($readiness.status); $($readiness.reason)"}
  $result=@{status='prepared';source='host-memory';versionCode=$ctx.target.versionCode;target=$eventTarget;warId=$t.WarId;eventId=$t.EventId;warName=$t.WarName;readiness=$readiness;quests=$t.Quests;completedPhases=0;newQuestStarts=0;silverApplesUsed=0;evidence=$dir}
  $result|ConvertTo-Json -Depth 7|Set-Content -LiteralPath (Join-Path $dir 'result.json') -Encoding utf8
  $result|ConvertTo-Json -Depth 7
  return
 }
 # Battle children need the current verified paging context after a restart.
 # Cache identity and metadata only; battle values are always read live.
 Save-FgoFlowContext $ctx
 $scriptClass=Get-FgoEventStoryClass $ctx
 $commonUiClass=Resolve-FgoFlowCommonUiClass $ctx
 if($state.apRecoveryPending){
  $stage='reconcile-gold-consumption'
  $goldReceipt=Confirm-FgoFixedFarmGoldReceipt $ctx $state (Get-EventKingGoldPolicy) (Join-Path $root 'runs') {Check-EventLimit}
  $state.goldApplesUsed=$goldReceipt.used;$state.goldApplesRemaining=$goldReceipt.after.Gold;$state.apRecoveryPending=$null
  Record-Event 'gold-apple-consumed' $goldReceipt
 }
 if($state.listStorySkipPending){
  if($settings.navigationType -cne 'list' -or -not $state.activeQuest){throw 'Saved list story skip requires its original list quest'}
  $stage='resume-list-story-skip'
  Complete-FgoEventListStorySkip $ctx $settings.expectedEvent $state.activeQuest $state.before $scriptClass $state.listStorySkipPending $state.pending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($state.mapStorySkipPending){
  if($settings.navigationType -cne 'map'){throw 'Saved map story skip requires its original map event'}
  $stage='resume-map-story-skip'
  Complete-FgoEventMapStorySkip $ctx $settings.expectedEvent $state.activeQuest $scriptClass $state.mapStorySkipPending $state.pending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($settings.pointMapNavigation -and $state.pending.action -ceq 'battle-input-attempt' -and $state.pending.data.action -ceq 'result-Next'){
  $stage='resume-point-map-result-story'
  $resultStoryProof=Confirm-FgoPointMapResultStoryPending $ctx $settings $state.activeQuest $state.before $state.pending $scriptClass {Check-EventLimit}
  if($resultStoryProof){$state.battleCompleted=$true;Record-Event 'input-confirmed' $resultStoryProof}
 }
 $resumedThroughNotice=$false
 if($state.pending.data.kind -eq 'quest'){
  $noticeIndex=0;$noticeReadyUntil=[DateTimeOffset]::UtcNow.AddSeconds(30)
  do {
   $screen=Read-FgoEventSnapshot $ctx {Check-EventLimit};$commonNotice=Get-FgoCommonNotice $screen
   if($commonNotice){
    if($noticeIndex++ -ge 8){throw 'Too many deferred common notices before quest reconciliation'}
    $stage='resume-common-notice';Event-CommonNotice $commonNotice;$resumedThroughNotice=$true
    $noticeReadyUntil=[DateTimeOffset]::UtcNow.AddSeconds(30);continue
   }
   if($resumedThroughNotice -and @($screen.Widgets|Where-Object {$_.CenterVisible -and $_.PanelDepth -gt 100}).Count){
    Check-EventLimit
    if([DateTimeOffset]::UtcNow -ge $noticeReadyUntil){throw 'A deferred common notice did not settle into a supported screen'}
    Start-Sleep -Milliseconds 250;continue
   }
   break
  }while($true)
 }
 if($RetryFailedQuest -and $state.activeQuest){
  $stage='retry-failed-quest'
  if($state.pending -or $s.Scene -cne 'TerminalSceneComponent' -or $s.SceneState -cne 'Idle' -or $s.SceneChanging){throw 'A failed quest retry requires a stable quest list and no uncertain input'}
  $after=Read-FgoEventProgress $ctx ([int]$state.activeQuest.QuestId) {Check-EventLimit}
  if(-not (Test-FgoEventProgressAdvanced $state.before $after)){
   $terminal=Read-FgoEventTerminal $ctx {Check-EventLimit}
   $selection=Get-FgoEventQuestSelection $terminal ([int]$state.warId) $settings {param($questId)Read-FgoEventProgress $ctx $questId {Check-EventLimit}};$playable=$selection.quest
   if(-not $playable -or $playable.QuestId -ne $state.activeQuest.QuestId -or $playable.Phase -ne $state.activeQuest.Phase -or $after.ChallengeCount -le $state.before.ChallengeCount){throw 'No concluded failed attempt is available for the selected event quest'}
   $retryProof=@{questId=$playable.QuestId;phase=$playable.Phase;before=$state.before;after=$after;proof='same-playable-event-phase-and-increased-challenge-count'}
   $state.activeQuest=$null;$state.before=$after;$state.battleCompleted=$false;$state.battleEnded=$false
   $state.waveReceipts=@();$state.confirmedHand=$null;$state.kingRaidResume=$null;$resumeHand=$null
   Record-Event 'failed-quest-retry-prepared' $retryProof
  }
 }
 if($settings.navigationType -ceq 'map' -and $state.pending.data.kind -ceq 'map-party-condition-close'){
  $stage='resume-map-party-condition'
  Complete-FgoEventMapPartyConditionClose $ctx $settings.expectedEvent $state.activeQuest $state.pending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if($settings.navigationType -ceq 'map' -and $state.pending.data.kind -ceq 'quest'){
  $partyPreview=Read-FgoEventSnapshot $ctx {Check-EventLimit}
  if($partyPreview.Scene -ceq 'PartyOrganizationRootComponent' -and -not $partyPreview.SceneChanging){
   $partyProof=Confirm-FgoEventMapQuestPartyPending $ctx $state.activeQuest $state.before $state.pending {Check-EventLimit};Record-Event 'input-confirmed' $partyProof
  }
  elseif((Test-FgoKandaSupportEntryScope $settings.expectedEvent $state.activeQuest) -and $partyPreview.Scene -ceq 'FollowerRootComponent' -and $partyPreview.SceneState -ceq 'WaitShowFriend' -and -not $partyPreview.SceneChanging){
   $heldKandaEntry=$state.pending
   $kandaEntryProof=Confirm-FgoKandaQuestSupportEntry $ctx $settings.expectedEvent $state.activeQuest $state.before $heldKandaEntry {Event-Child 'Read-FgoSupport.ps1' @() -ReturnUnavailable} {Check-EventLimit}
   try{Record-Event 'input-confirmed' $kandaEntryProof}catch{$state.pending=$heldKandaEntry;throw}
  }
 }
 if($settings.navigationType -ceq 'map' -and $state.pending.data.kind -ceq 'quest' -and $state.missionQuestPending.objective.MissionId -eq 80632005){
  $machineHome=Read-FgoEventSnapshot $ctx {Check-EventLimit}
  if($machineHome.Scene -ceq 'TerminalSceneComponent' -and $machineHome.SceneState -ceq 'Idle' -and -not $machineHome.SceneChanging){
   $stage='resume-machine-unstarted'
   $machineProof=Confirm-FgoMachineUnstartedQuest $ctx $settings.expectedEvent $state $scriptClass {Check-EventLimit}
   Record-Event 'machine-quest-unstarted-confirmed' $machineProof
  }
 }
 if($state.pending){
  if($settings.navigationType -ceq 'map' -and $state.pending.action -ceq 'battle-input-attempt' -and $state.pending.data.action -ceq 'result-Next'){
   $stage='resume-map-result'
   $returnProof=$null
   if($state.activeQuestKind -ceq 'main' -and $state.activeQuest.QuestId -eq 94162600){$returnProof=Confirm-FgoTerminalTerritoryBellResultPending $ctx $settings.expectedEvent $state.activeQuest $state.before $state.pending {Check-EventLimit}}
   if($state.activeQuestKind -ceq 'main' -and $state.activeQuest.QuestId -eq 94162503){$returnProof=Confirm-FgoExtraDefenseFluidResultPending $ctx $settings.expectedEvent $state.activeQuest $state.before $state.pending {Check-EventLimit}}
   if($state.activeQuestKind -ceq 'later-defense' -and $state.activeQuest.QuestId -eq 94162506){$returnProof=Confirm-FgoTerminalLaterDefenseBoneResultPending $ctx $settings.expectedEvent $state.activeQuest $state.before $state.laterDefensePending $state.pending {Check-EventLimit}}
   if($state.activeQuestKind -ceq 'later-defense' -and $state.activeQuest.QuestId -eq 94162504){$returnProof=Confirm-FgoTerminalLaterDefenseFluidResultPending $ctx $settings.expectedEvent $state.activeQuest $state.before $state.laterDefensePending $state.pending {Check-EventLimit}}
   if($state.activeQuestKind -ceq 'required-defense' -and $state.activeQuest.QuestId -in @(94162500,94162501)){$returnProof=Confirm-FgoTerminalDefenseBoneResultPending $ctx $settings.expectedEvent $state.activeQuest $state.before $state.requiredDefensePending $state.pending {Check-EventLimit}}
   if(Test-FgoTerminalLandExperienceQuestId ([int]$state.activeQuest.QuestId)){$returnProof=Confirm-FgoTerminalLandResultPending $ctx $settings.expectedEvent $state.activeQuest $state.before $state.pending {Check-EventLimit}}
   if($state.activeQuest.QuestId -eq 94162803){$returnProof=Confirm-FgoTerminalMissionSilverResultPending $ctx $settings.expectedEvent $state.activeQuest $state.before $state.missionQuestPending.objective $state.pending {Check-EventLimit}}
   if($state.activeQuest.QuestId -eq 94162804 -and $state.missionQuestPending.objective.MissionId -eq 80632006){$returnProof=Confirm-FgoTerminalMaleSilverResultPending $ctx $settings.expectedEvent $state.activeQuest $state.before $state.missionQuestPending.objective $state.pending {Check-EventLimit}}
   if($state.activeQuest.QuestId -eq 94162806 -and $state.missionQuestPending.objective.MissionId -eq 80632008){$returnProof=Confirm-FgoTerminalKingGoldResultPending $ctx $settings.expectedEvent $state.activeQuest $state.before $state.missionQuestPending.objective $state.pending {Check-EventLimit} $state.missionQuestPending}
   if($state.activeQuest.QuestId -eq 94163001){$returnProof=Confirm-FgoTerminalLandQpResultPending $ctx $settings.expectedEvent $state.activeQuest $state.before $state.pending {Check-EventLimit}}
   if(-not $returnProof){$returnProof=Confirm-FgoEventMapResultPending $ctx $settings.expectedEvent $state.activeQuest $state.before $state.pending {Check-EventLimit}}
   $state.activeQuest=$null;Record-Event 'quest-progressed' $returnProof.after
   Record-Event 'map-result-return-confirmed' $returnProof
  }
 }
 if($state.pending.action -ceq 'battle-input-attempt' -and $state.pending.data.action -ceq 'CS3-L' -and (Test-FgoTenthIoriScope $settings.expectedEvent $state.activeQuest)){
  $stage='resume-tenth-iori-closed-skill';$closedSkillBattle=$null;$heldSkillInput=$state.pending
  try{
   $origin=Read-FgoTenthIoriSkillOrigin $repo $state.pending.data.originRun $state $ctx
   $closedSkillBattle=New-FgoAutomationContext $repo -InspectRuntime
   $proof=Confirm-FgoTenthIoriCancelledSkill $ctx $settings.expectedEvent $state $origin $closedSkillBattle {Check-EventLimit}
   try{Record-Event 'tenth-iori-skill-closed-uncommitted' $proof}catch{$state.pending=$heldSkillInput;throw}
  }finally{if($closedSkillBattle){$closedSkillBattle.session.Dispose()}}
 }
 if($settings.pointMapNavigation -and $state.activeQuestKind -ceq 'point-farm' -and $state.pending.data.kind -ceq 'quest'){
  $resumeScreen=Read-FgoEventSnapshot $ctx {Check-EventLimit}
  if($resumeScreen.Scene -ceq 'TerminalSceneComponent' -and $resumeScreen.SceneState -ceq 'Idle' -and -not $resumeScreen.SceneChanging){
   $resumeTerminal=$ctx.reader.ReadPointMapTerminal505()
   if($resumeTerminal.WarId -eq 9208 -and -not $resumeTerminal.Terminal.InputEnabled){
    $stage='resume-point-farm-unstarted'
    $farmUnstartedProof=Confirm-FgoPointFarmUnstartedQuest $ctx $settings $state $scriptClass {Check-EventLimit}
    Record-Event 'point-farm-unstarted-confirmed' $farmUnstartedProof
   }
  }
 }
 if($settings.expectedMasterSkill -and $UseGoldApples -and $state.pending.data.kind -ceq 'quest' -and
    $s.Scene -ceq 'TerminalSceneComponent' -and $s.SceneState -ceq 'Idle'){
  $stage='resume-fixed-farm-ap-entry'
  $proof=Confirm-FgoFixedFarmApEntry $ctx $settings $state.activeQuest $state.before $state.pending {Check-EventLimit}
  if($proof.kind -ceq 'fixed-farm-unstarted'){$state.activeQuest=$null;$state.before=$proof.progress}
  Record-Event 'input-confirmed' $proof
 }
 if($settings.expectedMasterSkill -and $state.pending.data.kind -ceq 'quest' -and
    $s.Scene -ceq 'FollowerRootComponent' -and $s.SceneState -ceq 'WaitShowFriend' -and -not $s.SceneChanging){
  $stage='resume-fixed-farm-support-entry';$held=$state.pending
  $proof=Confirm-FgoFixedFarmSupportEntry $ctx $settings $state.activeQuest $state.before $held {Check-EventLimit}
  try{Record-Event 'input-confirmed' $proof}catch{$state.pending=$held;throw}
 }
 if($state.pending){
  $after=Read-FgoEventProgress $ctx ([int]$state.activeQuest.QuestId) {Check-EventLimit}
  if(Test-FgoEventProgressAdvanced $state.before $after){$state.activeQuest=$null;$state.pending=$null;Record-Event 'quest-progressed' $after}
  elseif($state.pending.action -eq 'battle-input-attempt' -and ($state.pending.data.kind -in @('sealed-normal-card','card') -or $state.pending.data.action -eq 'open-attack')){
   $intent=$state.pending.data;$battleCtx=$null
   try{
    $battleCtx=New-FgoAutomationContext $repo -InspectRuntime
    foreach($field in @('deviceId','hostPid','guestPid','guestStartTicks')){if($battleCtx.target.$field -ne $ctx.target.$field){throw 'Saved input battle process differs from navigation'}}
    if($battleCtx.battle.Status -ne 'matched'){throw 'No live battle can confirm the saved card input'}
    $envAddress=[Convert]::ToUInt64($battleCtx.battle.EnvironmentAddress.Substring(2),16)
    $identity=$ctx.reader.ReadEventBattleIdentity([ulong[]]@($envAddress));$hand=$battleCtx.session.Reader.ReadParty([ulong[]]@($envAddress),$true,$true)
    $expectedEnv=if($intent.environment -is [string]){$intent.environment}else{'0x'+([ulong]$intent.environment).ToString('X')}
    $prefix=if($intent.action -eq 'open-attack'){@()}elseif($intent.kind -eq 'sealed-normal-card'){@([string]$intent.card)}else{@($intent.prefix)}
    $expectedWave=if($intent.Contains('wave')){[int]$intent.wave}else{0}
    $resumeHand=@{environment=$expectedEnv;turn=$intent.turn;wave=$expectedWave;prefix=$prefix}
    if($identity.QuestId -ne $state.activeQuest.QuestId -or $identity.Phase -ne ($state.activeQuest.Phase+1) -or $intent.questId -ne $identity.QuestId -or $intent.phase -ne $identity.Phase){throw 'Saved input belongs to another quest'}
    Assert-FgoEventResumeHand (ConvertTo-FgoAutomationBattle $hand $battleCtx) ($battleCtx.session.Reader.ReadControl($envAddress)) $resumeHand
    if($intent.action -ne 'open-attack'){
     $card=@($hand.Cards|Where-Object Key -ceq $intent.card)
     if($card.Count -ne 1 -or $card[0].OwnerUniqueId -ne $intent.ownerUniqueId){throw 'Saved card actor changed'}
    }
    Record-Event 'input-confirmed' @{kind=$(if($intent.action -eq 'open-attack'){'attack-open'}else{'card'});proof='live-owned-command-hand';questId=$identity.QuestId;phase=$identity.Phase;prefix=$prefix;environment=$expectedEnv;turn=$intent.turn;wave=$expectedWave}
   }finally{if($battleCtx){$battleCtx.session.Dispose()}}
  }
  elseif($state.pending.data.kind -eq 'support'){
   $priorDir=[IO.Path]::GetFullPath([string]$previous.evidence)
   $runsDir=[IO.Path]::GetFullPath((Join-Path $root 'runs'))+[IO.Path]::DirectorySeparatorChar
   if(-not $priorDir.StartsWith($runsDir,[StringComparison]::OrdinalIgnoreCase) -or (Split-Path $priorDir -Leaf) -notmatch '^[a-f0-9]{32}$'){throw 'Saved support evidence is outside the event run directory'}
   $proofs=@(Get-ChildItem -LiteralPath $priorDir -Filter 'Select-FgoSupport.ps1.*.json' -File)
   if($settings.useOwnedAttacker -and $s.Scene -ceq 'PartyOrganizationRootComponent' -and $s.SceneState -ceq 'WaitQuest'){
    $q=$state.activeQuest
    $failed=@($proofs|Where-Object {$previous.reason.EndsWith("; see $($_.FullName)",[StringComparison]::OrdinalIgnoreCase)})
    $last=Get-Content -LiteralPath (Join-Path $priorDir 'events.jsonl') -Tail 1|ConvertFrom-Json
    if($failed.Count -ne 1 -or $last.action -cne 'input-attempt' -or $last.data.kind -cne 'support' -or
       $last.data.questId -ne $q.QuestId -or $state.pending.data.questId -ne $q.QuestId -or
       $failed[0].LastWriteTimeUtc -lt ([DateTimeOffset]$last.at).UtcDateTime){throw 'No matching recorded support attempt for the prepared party'}
    $result=Get-Content -LiteralPath $failed[0].FullName -Raw|ConvertFrom-Json
    if(-not (Test-FgoEventMapSupportZeroSelection $result) -or $result.deliveryPending -cne $false){throw 'Previous support selection may have been sent'}
    $actionDir=[IO.Path]::GetFullPath([string]$result.evidence)
    $actionRoot=[IO.Path]::GetFullPath((Join-Path $repo 'artifacts/runtime/fgo-support-actions'))
    if((Split-Path $actionDir -Parent) -ine $actionRoot -or (Split-Path $actionDir -Leaf) -cnotmatch '^[a-f0-9]{32}$' -or
       (Test-Path -LiteralPath (Join-Path $actionDir 'select-request.json'))){throw 'Invalid evidence for an unselected support'}
    $initial=Get-Content -LiteralPath (Join-Path $actionDir 'initial.json') -Raw|ConvertFrom-Json
    if($initial.questId -ne $q.QuestId -or $initial.questPhase -ne ($q.Phase+1)){throw 'Support receipt belongs to another quest phase'}
    foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){
     if($after.$key -ne $state.before.$key){throw 'Quest progress changed after the support attempt'}
    }
    Assert-FgoFixedFarmPreparedParty $ctx $settings ($ctx.reader.ReadEventSetup()) $state.before
    Record-Event 'input-rejected' @{kind='support';proof='zero-selection-taps-and-live-prepared-owned-party';questId=$q.QuestId;phase=$initial.questPhase;evidence=$failed[0].FullName}
   }else{
    if($proofs.Count -ne 1 -or -not (Test-FgoEventSupportUnsent (Get-Content -LiteralPath $proofs[0].FullName -Raw|ConvertFrom-Json))){throw 'Previous support input has no unique unsent receipt; no retry'}
    $support=Event-Child 'Read-FgoSupport.ps1' @()
    if($support.questId -ne $state.activeQuest.QuestId -or $support.questPhase -ne ($state.activeQuest.Phase+1)){throw 'Unsent support receipt belongs to another current quest'}
    Record-Event 'input-rejected' @{kind='support';proof='child-rejected-before-runtime-and-input';questId=$support.questId;phase=$support.questPhase;evidence=$proofs[0].FullName}
   }
  }
  else {
   $live=Read-FgoEventStory $ctx $scriptClass {Check-EventLimit} $state.activeQuest
   $notice=$null
   if($state.pending.data.kind -eq 'quest' -and (Test-FgoEventQuestNoticeScreen (Read-FgoEventSnapshot $ctx {Check-EventLimit}))){
    $notice=$ctx.reader.ReadEventQuestNotice($commonUiClass,[int]$state.activeQuest.QuestId,[int]$state.activeQuest.Phase)
   }
   if($notice){
    Record-Event 'input-confirmed' @{kind='quest';proof='live-owned-quest-start-notice';questId=$notice.QuestId;phase=$notice.Phase}
   }elseif($state.pending.data.kind -eq 'quest' -and -not $live.Active){
    # A deferred notice can intercept the quest tap. Clear that intent only
    # after two live reads prove an uncovered home/list, inactive story and
    # unchanged authoritative quest progress. Never resend a pending tap.
    $proofDestination=$null
    for($proofIndex=0;$proofIndex -lt 2;$proofIndex++){
     Check-EventLimit;$terminal=Read-FgoEventTerminal $ctx {Check-EventLimit}
     $progress=Read-FgoEventProgress $ctx ([int]$state.activeQuest.QuestId) {Check-EventLimit}
     $screen=Read-FgoEventSnapshot $ctx {Check-EventLimit}
     $freshStory=Read-FgoEventStory $ctx $scriptClass {Check-EventLimit}
     $destination="$($screen.SceneRoot)/$($terminal.WarId)"
     if($freshStory.Active -or $freshStory.SceneRoot -ne $screen.SceneRoot -or ($proofDestination -and $proofDestination -cne $destination) -or
      -not (Test-FgoEventUnstartedQuest $terminal $screen $state.activeQuest $state.before $progress -AllowHome)){throw 'The saved quest input remains unconfirmed; no retry'}
     $proofDestination=$destination
    }
    $proof=if($terminal.WarId -le 0){'verified-terminal-home-with-inactive-story-and-unchanged-quest-progress'}else{'same-uncovered-playable-row-with-inactive-story-and-unchanged-progress'}
    Record-Event 'input-rejected' @{kind='quest';questId=$state.activeQuest.QuestId;phase=$state.activeQuest.Phase;proof=$proof;progress=$progress}
    $state.activeQuest=$null;$state.before=$progress;Save-EventState
   }elseif($state.pending.data.kind -ne 'quest' -or -not $live.Active -or $live.QuestId -ne $state.activeQuest.QuestId -or $live.Phase -ne ($state.activeQuest.Phase+1)){
    throw 'Previous game input is unconfirmed. Inspect the current quest and its saved events before resuming.'
   }else{
    if($settings.navigationType -ceq 'map'){
     $storyEntryProof=Confirm-EventQuestStory $state.activeQuest
     Record-Event 'input-confirmed' $storyEntryProof
    }else{Record-Event 'input-confirmed' @{kind='quest';proof='live-story-identity';questId=$live.QuestId;phase=$live.Phase}}
   }
  }
 }
 if($settings.pointMapNavigation -and $state.activeQuest -and -not $state.pending -and -not $state.battleCompleted -and -not $state.battleEnded){
  $pointScreen=Read-FgoEventSnapshot $ctx {Check-EventLimit}
  if($pointScreen.Scene -ceq 'TerminalSceneComponent' -and $pointScreen.SceneState -ceq 'Idle' -and -not $pointScreen.SceneChanging){
   $pointTerminal=$ctx.reader.ReadEventTerminal()
   if($pointTerminal.WarId -eq 9208 -and -not $pointTerminal.Terminal.InputEnabled){
    if($state.activeQuestKind -ceq 'point-farm' -and $state.partyRouteReceipt){
     $stage='resume-point-farm-login-return';$pointProof=Confirm-FgoPointFarmLoginReturn $ctx $settings $state $scriptClass {Check-EventLimit}
     Record-Event 'point-farm-login-return-confirmed' $pointProof
    }else{
     $stage='resume-point-map-unstarted-main'
     $pointProof=Confirm-FgoPointMapUnstartedMain $ctx $settings $state $scriptClass {Check-EventLimit}
     Record-Event 'point-map-main-unstarted-confirmed' $pointProof
    }
   }
  }
 }
 if(-not $state.activeQuest -and -not $state.pending -and $state.missionQuestPending.objective.MissionId -eq 80632005){
  $stage='resume-machine-mission-progress';Initialize-FgoMachineMissionContinuation $ctx $settings.expectedEvent $state.missionQuestPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
 }
 if(-not $state.activeQuest){
  if($Farm -and $s.Scene -in @('PartyOrganizationRootComponent','FollowerRootComponent')){
   # Reopen the live quest list to establish repeatability and progress from its
   # owned row. This also makes the next support selection use the saved filter.
   for($back=0;$back -lt 2 -and $s.Scene -in @('PartyOrganizationRootComponent','FollowerRootComponent');$back++){
    if($s.Scene -ceq 'PartyOrganizationRootComponent'){$prepared=$ctx.reader.ReadEventSetup();$preparedId=$prepared.QuestId;$preparedPhase=$prepared.Phase}
    else{$prepared=Event-Child 'Read-FgoSupport.ps1' @();$preparedId=$prepared.questId;$preparedPhase=$prepared.questPhase}
    if($preparedId -ne $settings.expectedQuest.questId -or $preparedPhase -ne ($settings.expectedQuest.phase+1)){throw 'The prepared quest differs from the farming preset'}
    $previousScene=$s.Scene;$buttons=@($s.Widgets|Where-Object {$_.Type -ceq 'UISprite' -and $_.CenterVisible -and $_.Text -cin @('img_return_modoru','img_return_modoru2')})
    if($buttons.Count -ne 1){throw 'The prepared quest return button is ambiguous'}
    Event-Button $buttons[0].Text UISprite '' {param($v)$v.Scene -ceq $previousScene -and $v.SceneRoot -eq $s.SceneRoot}
    $s=Wait-FgoFlow $ctx {param($v)-not $v.SceneChanging -and $v.Scene -cne $previousScene} 30
   }
  }
  $stage='event-entrance';$t=if($state.missionRouteContext -or $state.requiredDefenseRoute -or $state.laterDefenseRoute){Read-FgoEventMapTerminal $ctx {Check-EventLimit}}else{Open-ConfiguredEventFolder}
 }
 $state.status='running';Save-EventState
 while($Continuous -or $completed -lt $settings.maxQuests){
  Check-EventLimit
  if(-not $state.activeQuest){
   if($state.missionQuestPending){
    $stage='verify-required-mission-progress'
    if($state.missionQuestPending.objective.MissionId -eq 80632005){Initialize-FgoMachineMissionContinuation $ctx $settings.expectedEvent $state.missionQuestPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}}
    else{Confirm-FgoEventMissionQuestPending $ctx $settings.expectedEvent $state.missionQuestPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}}
   }
   if($state.laterDefenseRoute){
    $stage='later-defense-route';$route=$state.laterDefenseRoute
    $t=Open-FgoLaterDefenseQuestList $ctx $settings.expectedEvent $route {Check-EventLimit} {param($n,$d)Record-Event $n $d} -HandleNotice {param($n)Event-CommonNotice $n}
    $selection=Get-FgoLaterDefenseQuestSelection $t $settings.expectedEvent $route.context $route.member;$selection.target=$route.target;$q=$selection.quest
   }elseif($state.requiredDefenseRoute){
    $stage='required-defense-route';$route=$state.requiredDefenseRoute
    $t=Open-FgoRequiredDefenseQuestList $ctx $settings.expectedEvent $route {Check-EventLimit} {param($n,$d)Record-Event $n $d} -HandleNotice {param($n)Event-CommonNotice $n}
    $selection=Get-FgoRequiredDefenseQuestSelection $t $settings.expectedEvent $route.context $route.member;$selection.target=$route.target;$q=$selection.quest
   }elseif($state.missionRouteContext){
    $stage='required-mission-route'
    $objective=Assert-FgoRequiredMissionRouteContext $ctx $settings.expectedEvent $state.missionRouteContext {Check-EventLimit}
    $t=Open-FgoRequiredMissionQuestList $ctx $settings.expectedEvent $state.missionRouteContext {Check-EventLimit} {param($n,$d)Record-Event $n $d}
    $selection=Get-FgoEventMissionQuestSelection $t $settings.expectedEvent $objective {param($id)Read-FgoEventProgress $ctx $id {Check-EventLimit}} $state.missionRouteContext.gate;if($objective.MissionId -eq 80632008){$selection.baseline=$state.missionRouteContext.baseline};$q=$selection.quest
   }else{
   $stage='next-event-quest';$t=Open-ConfiguredEventFolder
   $selection=Get-FgoEventQuestSelection $t $state.warId $settings {param($questId)Read-FgoEventProgress $ctx $questId {Check-EventLimit}};$q=$selection.quest
   if($settings.pointMapNavigation -and -not $q -and $selection.pointGate -and -not $state.pointFarmContext){
    $pointFarmPlan=New-FgoPointFarmContext $ctx $settings $t $selection
    Record-Event 'point-farm-context-created' $pointFarmPlan;continue
   }
   if($state.pointFarmContext){$selection.pointFarmContext=$state.pointFarmContext;$selection.pointFarmSettings=$settings}
   if(-not $q -and $settings.navigationType -ceq 'map' -and @($selection.unlockRequirements|Where-Object {$_.questId -eq 94162311 -and $_.phase -eq 0 -and $_.message -cmatch '^ミッションNo\.8達成(?:\r?\n|$)'}).Count -eq 1){
    $stage='king-mission-source';$kingNative=$ctx.reader.ReadEventKingMissionObjective(9206,80632,94162808)
    if(-not $kingNative.CounterPresent -and -not $state.kingMissionBaseline){
     $stage='king-mission-zero-baseline'
     $null=Invoke-FgoEventMapMissions $ctx $settings.expectedEvent {Check-EventLimit} {param($n,$d)Record-Event $n $d}
     $baseline=New-FgoKingMissionZeroBaseline $ctx $settings.expectedEvent {Check-EventLimit}
     Record-Event 'king-mission-zero-baseline' $baseline
     $t=Open-ConfiguredEventFolder
    }
    $kingObjective=Read-FgoKingMissionObjective $ctx $settings.expectedEvent $state.kingMissionBaseline
    $kingPlan=Read-FgoKingMissionEfficiencyPlan $ctx $settings.expectedEvent $state.kingMissionBaseline $kingObjective
    Record-Event 'king-mission-efficiency-calculated' $kingPlan
    if($kingObjective.Count -ge 5){
     $claimed=Invoke-FgoEventMapMissions $ctx $settings.expectedEvent {Check-EventLimit} {param($n,$d)Record-Event $n $d}
     if($claimed -gt 0){continue};throw 'King mission is complete but its gate remains closed'
    }
    if($kingPlan.questId -ne 94162806){throw 'Most efficient king quest execution profile needs support; no lower-ranked sortie'}
    $kingObjective=Read-FgoKingMissionObjective $ctx $settings.expectedEvent $state.kingMissionBaseline 94162806
    $gates=@($t.Quests|Where-Object {$_.QuestId -eq 94162311 -and $_.Phase -eq 0 -and $_.TouchType -eq 0 -and $_.DisplayType -eq 2 -and $_.UnlockMessage -cmatch '^ミッションNo\.8達成(?:\r?\n|$)'})
    if($gates.Count -ne 1){throw 'King mission has no current owned eleventh-act gate'}
    $identity=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$identity[$key]=$ctx.target.$key}
    Record-Event 'mission-route-planned' @{objective=$kingObjective;gate=$gates[0];target=$identity;baseline=$state.kingMissionBaseline}
    $t=Open-FgoRequiredMissionQuestList $ctx $settings.expectedEvent $state.missionRouteContext {Check-EventLimit} {param($n,$d)Record-Event $n $d}
    $selection=Get-FgoEventMissionQuestSelection $t $settings.expectedEvent $kingObjective {param($id)Read-FgoEventProgress $ctx $id {Check-EventLimit}} $gates[0]
    $selection.baseline=$state.kingMissionBaseline;$q=$selection.quest
   }
   if(-not $q -and $settings.navigationType -ceq 'map' -and @($selection.unlockRequirements|Where-Object {$_.message -match 'ミッションNo\.'}).Count){
    $missionId=if(@($selection.unlockRequirements|Where-Object {$_.questId -eq 94162305 -and $_.phase -eq 0 -and $_.message -cmatch '^ミッションNo\.4達成(?:\r?\n|$)'}).Count -eq 1){80632004}elseif(@($selection.unlockRequirements|Where-Object {$_.questId -eq 94162402 -and $_.phase -eq 0 -and $_.message -cmatch '^ミッションNo\.5達成で開放$'}).Count -eq 1){80632005}elseif(@($selection.unlockRequirements|Where-Object {$_.questId -eq 94162307 -and $_.phase -eq 0 -and $_.message -cmatch '^ミッションNo\.6達成(?:\r?\n|$)'}).Count -eq 1){80632006}elseif(@($selection.unlockRequirements|Where-Object {$_.questId -eq 94162309 -and $_.phase -eq 0 -and $_.message -cmatch '^ミッションNo\.7達成(?:\r?\n|$)'}).Count -eq 1){80632007}else{80632003}
    $femaleObjective=if($missionId -in @(80632004,80632005,80632006,80632007)){Read-FgoEventMissionObjectiveSource $ctx $settings.expectedEvent $missionId}else{$null}
    if(-not $femaleObjective -or $femaleObjective.Count -ge $femaleObjective.Target){
     $stage='event-missions';$claimed=Invoke-FgoEventMapMissions $ctx $settings.expectedEvent {Check-EventLimit} {param($n,$d)Record-Event $n $d}
     if($claimed -gt 0){continue}
    }
    $objective=Read-FgoEventMissionObjectiveSource $ctx $settings.expectedEvent $missionId
    if($objective){
     if(-not $objective.CounterPresent -and -not $state.missionQuestBaseline){
      $baseline=New-FgoEventMissionQuestBaseline $ctx $settings.expectedEvent {Check-EventLimit}
      Record-Event 'mission-quest-baseline' $baseline
     }
     $objective=Read-FgoEventMissionQuestObjective $ctx $settings.expectedEvent $state.missionQuestBaseline {Check-EventLimit} $missionId
     if($objective.Count -lt $objective.Target){
      if($missionId -eq 80632007){$efficiency=Assert-FgoEventMissionEfficientQuest $ctx $settings.expectedEvent $objective;Record-Event 'mission-efficiency-selected' @{missionId=$missionId;count=$objective.Count;target=$objective.Target;plan=$efficiency}}
      $t=Open-ConfiguredEventFolder
      $gate=$null
      if($missionId -in @(80632004,80632005,80632006,80632007)){
       $gateQuestId=if($missionId -eq 80632004){94162305}elseif($missionId -eq 80632006){94162307}elseif($missionId -eq 80632007){94162309}else{94162402};$gateMessage=if($missionId -eq 80632004){'^ミッションNo\.4達成(?:\r?\n|$)'}elseif($missionId -eq 80632006){'^ミッションNo\.6達成(?:\r?\n|$)'}elseif($missionId -eq 80632007){'^ミッションNo\.7達成(?:\r?\n|$)'}else{'^ミッションNo\.5達成で開放$'}
       $gates=@($t.Quests|Where-Object {$_.QuestId -eq $gateQuestId -and $_.TouchType -eq 0 -and $_.DisplayType -eq 2 -and $_.UnlockMessage -cmatch $gateMessage})
       if($gates.Count -ne 1){throw 'Mission route has no current owned unlock gate'};$gate=$gates[0]
       $identity=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$identity[$key]=$ctx.target.$key}
       Record-Event 'mission-route-planned' @{objective=$objective;gate=$gate;target=$identity}
       $t=Open-FgoRequiredMissionQuestList $ctx $settings.expectedEvent $state.missionRouteContext {Check-EventLimit} {param($n,$d)Record-Event $n $d}
      }
      $selection=Get-FgoEventMissionQuestSelection $t $settings.expectedEvent $objective {param($id)Read-FgoEventProgress $ctx $id {Check-EventLimit}} $gate;$q=$selection.quest
     }
    }
   }
   if(-not $q -and $settings.navigationType -ceq 'map' -and @($selection.unlockRequirements|Where-Object {$_.questId -eq 94162404 -and $_.phase -eq 0 -and $_.message -ceq '迎撃戦を2つクリアで開放'}).Count -eq 1){
    $stage='required-defense-source';$defenseContext=Read-FgoRequiredDefenseContext $ctx $settings.expectedEvent {Check-EventLimit};$member=Get-FgoRequiredDefenseMember $defenseContext
    if($member){
     $gates=@($t.Quests|Where-Object {$_.QuestId -eq 94162404 -and $_.Phase -eq 0 -and $_.TouchType -eq 0 -and $_.DisplayType -eq 2 -and $_.UnlockMessage -ceq '迎撃戦を2つクリアで開放'});if($gates.Count -ne 1){throw 'Required defense has no exact current gate'}
     $identity=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$identity[$key]=$ctx.target.$key}
     Record-Event 'required-defense-route-planned' @{kind='required-defense-route';context=$defenseContext;member=$member;gate=$gates[0];target=$identity}
     $t=Open-FgoRequiredDefenseQuestList $ctx $settings.expectedEvent $state.requiredDefenseRoute {Check-EventLimit} {param($n,$d)Record-Event $n $d} -HandleNotice {param($n)Event-CommonNotice $n}
     $selection=Get-FgoRequiredDefenseQuestSelection $t $settings.expectedEvent $defenseContext $member;$selection.target=$identity;$q=$selection.quest
    }
   }
   }
   if(-not $q -and $settings.navigationType -ceq 'map' -and @($selection.unlockRequirements|Where-Object {$_.questId -eq 94162308 -and $_.phase -eq 0 -and $_.message -ceq (Get-FgoLaterDefenseGateMessage)}).Count -eq 1){
    $stage='later-defense-source';$laterContext=Read-FgoLaterDefenseContext $ctx $settings.expectedEvent {Check-EventLimit};$member=Get-FgoLaterDefenseMember $laterContext
    if($member){
     $gates=@($t.Quests|Where-Object {$_.QuestId -eq 94162308 -and $_.Phase -eq 0 -and $_.TouchType -eq 0 -and $_.DisplayType -eq 2 -and $_.UnlockMessage -ceq (Get-FgoLaterDefenseGateMessage)});if($gates.Count -ne 1){throw 'Later defense has no exact current gate'}
     $identity=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$identity[$key]=$ctx.target.$key}
     Record-Event 'later-defense-route-planned' @{kind='later-defense-route';context=$laterContext;member=$member;gate=$gates[0];target=$identity}
     $t=Open-FgoLaterDefenseQuestList $ctx $settings.expectedEvent $state.laterDefenseRoute {Check-EventLimit} {param($n,$d)Record-Event $n $d} -HandleNotice {param($n)Event-CommonNotice $n}
     $selection=Get-FgoLaterDefenseQuestSelection $t $settings.expectedEvent $laterContext $member;$selection.target=$identity;$q=$selection.quest
    }
   }
   if($q.QuestId -in @(94162504,94162505,94162506,94162507) -and $selection.kind -cne 'later-defense'){throw 'Later defense requires its own quota and source proof'}
   if(-not $q){$state.status='waiting-for-unlock-or-finished';$state.reason=$selection.reason;$state.pointGate=$selection.pointGate;$state.unlockRequirements=$selection.unlockRequirements;break}
   Assert-FgoEventExpectedQuest $settings $q
   $before=$selection.before
   if($selection.objective.MissionId -in @(80632007,80632008)){$selection.target=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$selection.target[$key]=$ctx.target.$key}}
   $state.activeQuest=$q;$state.activeQuestKind=$selection.kind;$state.pointGate=$selection.pointGate;$state.before=$before;$state.battleCompleted=$false;$state.battleEnded=$false;Save-EventState
   Record-Event 'quest-selected' @{kind=$selection.kind;questId=$q.QuestId;phase=$q.Phase;before=$before;pointGate=$selection.pointGate;pointEfficiency=$selection.pointEfficiency}
   if($selection.kind -ceq 'mission-required'){$missionIntent=@{kind='mission-required';objective=$selection.objective;before=$before};if($selection.objective.MissionId -in @(80632007,80632008)){$missionIntent.target=$selection.target};if($selection.objective.MissionId -eq 80632008){$missionIntent.baseline=$selection.baseline};Record-Event 'mission-quest-planned' $missionIntent}
   if($selection.kind -ceq 'later-defense'){Record-Event 'later-defense-quest-planned' @{kind='later-defense';context=$selection.context;member=$selection.member;before=$before;target=$selection.target}}
   if($selection.kind -ceq 'required-defense'){Record-Event 'required-defense-quest-planned' @{kind='required-defense';context=$selection.context;member=$selection.member;before=$before;target=$selection.target}}
   $listQuest=if($selection.listQuest){$selection.listQuest}else{$q}
   if($selection.kind -ceq 'mission-required'){Open-FgoEventMissionQuest $ctx $settings.expectedEvent $selection $state.missionQuestBaseline {Check-EventLimit} {param($n,$d)Record-Event $n $d}}
   elseif($selection.kind -ceq 'later-defense'){Open-FgoLaterDefenseQuest $ctx $settings.expectedEvent $selection {Check-EventLimit} {param($n,$d)Record-Event $n $d}}
   elseif($selection.kind -ceq 'required-defense'){Open-FgoRequiredDefenseQuest $ctx $settings.expectedEvent $selection {Check-EventLimit} {param($n,$d)Record-Event $n $d}}
   elseif($settings.navigationType -ceq 'map'){Open-FgoEventMapMainQuest $ctx $settings.expectedEvent $selection {Check-EventLimit} {param($n,$d)Record-Event $n $d}}
   else{Open-FgoEventQuest $ctx $listQuest {Check-EventLimit} {param($n,$d)Record-Event $n $d} -Selection $selection}
  }
  $q=$state.activeQuest;Assert-FgoEventExpectedQuest $settings $q;$transition=[Diagnostics.Stopwatch]::StartNew();$battleCompleted=[bool]$state.battleCompleted
  while($true){
   Check-EventLimit;$stage='quest-transition';$s=Read-FgoEventSnapshot $ctx {Check-EventLimit}
   if($s.SceneChanging){Start-Sleep -Milliseconds 250;continue}
   # A legacy saved selection may already have entered an optional defense
   # story. Block preparation inputs; only the already-entered 503 battle
   # can be completed through the normal native battle identity checks.
   if($settings.navigationType -ceq 'map' -and $state.activeQuestKind -ceq 'main' -and $q.Type -eq 5 -and $q.AfterClear -eq 1 -and
    ($s.Scene -in @('FollowerRootComponent','PartyOrganizationRootComponent','BattleRootComponent') -or ($s.Scene -ceq 'BattleScriptRootComponent' -and -not $battleCompleted) -or (Test-FgoEventRecoveryDecision $s) -or (Test-FgoFlowText $s 'クエストを開始'))){
    if($s.Scene -cne 'BattleRootComponent' -or $q.QuestId -ne 94162503 -or $q.WarId -ne 9206 -or $q.Phase -ne 0 -or $q.PhaseCount -ne 1 -or $state.before.QuestId -ne 94162503 -or -not $state.before.Owner -or $state.before.Phase -ne 0 -or $state.before.ClearCount -ne 0 -or $state.before.ChallengeCount -ne 0 -or $state.before.Status -ne 0){throw 'Optional defense preparation requires a verified return; no sortie input sent'}
    if(-not $battleCompleted){
     $enteredDefense=$ctx.reader.ReadEventProgress(94162503)
     if($enteredDefense.QuestId -ne 94162503 -or $enteredDefense.Owner -ne $state.before.Owner -or $enteredDefense.Phase -ne 0 -or $enteredDefense.ClearCount -ne 0 -or $enteredDefense.ChallengeCount -ne 1 -or $enteredDefense.Status -ne 16){throw 'Entered optional defense progress changed owner or start state'}
    }
   }
   if($commonNotice=Get-FgoCommonNotice $s){
    $stage='event-notice';Event-CommonNotice $commonNotice
    $transition.Restart();continue
   }
   if(Test-FgoEventQuestNoticeScreen $s){
    $stage='quest-start-notice';$notice=$ctx.reader.ReadEventQuestNotice($commonUiClass,[int]$q.QuestId,[int]$q.Phase)
    if(-not $notice){throw 'The event quest start notice is not enabled'}
    Event-Button '開始' UILabel $notice.Message {param($v)
     $fresh=$ctx.reader.ReadEventQuestNotice($commonUiClass,[int]$q.QuestId,[int]$q.Phase)
     Assert-FgoEventQuestNoticeSame $fresh $notice
     return (Test-FgoEventQuestNoticeScreen $v) -and $v.SceneRoot -eq $fresh.Root
    }
    $transition.Restart();continue
   }
   if($battleCompleted -and (Test-FgoEventPointRewardScreen $s)){
    $stage='event-points-reward';$reward=$ctx.reader.ReadEventPointReward([int]$state.warId,[int]$q.QuestId,[int]($q.Phase+1))
    if(-not $reward){Start-Sleep -Milliseconds 250;continue}
    Event-Button 'btn_txt_next' UISprite '' {param($v)
     $fresh=$ctx.reader.ReadEventPointReward([int]$state.warId,[int]$q.QuestId,[int]($q.Phase+1));Assert-FgoEventPointRewardSame $fresh $reward
     return (Test-FgoEventPointRewardScreen $v) -and $v.SceneRoot -eq $fresh.Root
    }
    Record-Event 'event-points-reward-advanced' @{questId=$reward.QuestId;phase=$reward.Phase;eventId=$reward.EventId;battleId=$reward.BattleId;proof='owned-battle-result-event-item-panel'}
    $transition.Restart();continue
   }
   if($battleCompleted -and $s.Scene -ceq 'BattleRootComponent' -and (Get-FgoEventRewardAction $s -AllowBattleResult)){
    $stage='event-point-acquisition'
    Invoke-FgoEventReward $ctx $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d} -ReadBattleReward {$ctx.reader.ReadEventPointAcquisition([int]$state.warId,[int]$q.QuestId,[int]($q.Phase+1))}
    $transition.Restart();continue
   }
   if($battleCompleted -and (Test-FgoEventRepeatConfirmationScreen $s)){
    $stage='repeat-confirmation-close';$repeat=$ctx.reader.ReadEventRepeatConfirmation([int]$q.QuestId,[int]($q.Phase+1))
    if(-not $repeat){Start-Sleep -Milliseconds 250;continue}
    if(-not (Test-FgoEventProgressAdvanced $state.before (Read-FgoEventProgress $ctx ([int]$q.QuestId) {Check-EventLimit}))){throw 'Repeat confirmation needs confirmed quest progress'}
    Event-Button '閉じる' UILabel '連続して同じクエストに出撃しますか？' {param($v)
     $fresh=$ctx.reader.ReadEventRepeatConfirmation([int]$q.QuestId,[int]($q.Phase+1));Assert-FgoEventRepeatConfirmationSame $fresh $repeat
     return (Test-FgoEventRepeatConfirmationScreen $v) -and $v.SceneRoot -eq $fresh.Root -and (Test-FgoEventProgressAdvanced $state.before (Read-FgoEventProgress $ctx ([int]$q.QuestId) {Check-EventLimit}))
    }
    Record-Event 'repeat-confirmation-closed' @{questId=$repeat.QuestId;phase=$repeat.Phase;battleId=$repeat.BattleId;proof='owned-completed-result-and-increased-progress'}
    $transition.Restart();continue
   }
   $story=Read-FgoEventStory $ctx $scriptClass {Check-EventLimit} $q
   if($story.Active){
    if($story.QuestId -ne $q.QuestId -or $story.Phase -ne ($q.Phase+1)){throw 'The active story belongs to a different quest or phase'}
    if($settings.navigationType -ceq 'map' -and $state.pending.data.kind -ceq 'quest'){
     $storyEntryProof=Confirm-EventQuestStory $q
     Record-Event 'input-confirmed' $storyEntryProof;$transition.Restart();continue
    }
    $stage='story'
    try{$skip=$ctx.reader.ReadEventSkipConfirmation($scriptClass)}catch{
     if($_.Exception.GetBaseException().Message -in @('Story scene is changing','Flow state changed during read','Flow changed before snapshot validation')){Start-Sleep -Milliseconds 250;continue};throw
    }
    if($skip -and $skip.CenterVisible){
     if($settings.navigationType -ceq 'map'){Record-Event 'map-story-skip-pending' @{questId=$q.QuestId;phase=$q.Phase;story=$story;button=$skip}}
     Event-Button $skip.Text UILabel -StorySource $story -Validator {param($v)
      $live=$ctx.reader.ReadEventStory($scriptClass);$owned=$ctx.reader.ReadEventSkipConfirmation($scriptClass)
      return $live.Active -and $live.QuestId -eq $q.QuestId -and $live.Phase -eq ($q.Phase+1) -and $owned -and $owned.Address -eq $skip.Address -and $v.SceneRoot -eq $live.SceneRoot
     }
     if($settings.navigationType -ceq 'map'){Complete-FgoEventMapStorySkip $ctx $settings.expectedEvent $q $scriptClass $state.mapStorySkipPending $state.pending {Check-EventLimit} {param($n,$d)Record-Event $n $d}}
     else{Complete-FgoEventListStorySkip $ctx $settings.expectedEvent $q $state.before $scriptClass $state.listStorySkipPending $state.pending {Check-EventLimit} {param($n,$d)Record-Event $n $d}}
    }elseif((Test-FgoEventStorySkipReady $story) -and @($s.Widgets|Where-Object {$_.CenterVisible -and $_.Type -eq 'UISprite' -and $_.Text -ceq 'btn_skip'}).Count -eq 1){
     Event-Button 'btn_skip' UISprite -StorySource $story -Validator {param($v)
      $live=$ctx.reader.ReadEventStory($scriptClass)
      return (Test-FgoEventStorySkipReady $live) -and $live.QuestId -eq $q.QuestId -and $live.Phase -eq ($q.Phase+1) -and $v.SceneRoot -eq $live.SceneRoot
     }
    }elseif($story.Choosing){
     $key="$($story.Manager)/$($story.QuestId)/$($story.Phase)/$($story.Index)/choice"
     if(-not $storyInputs.Add($key)){throw 'A submitted story choice returned without advancing; no retry'}
     Invoke-FgoEventChoice $ctx $q $scriptClass $settings.choiceIndex {Check-EventLimit} {param($n,$d)Record-Event $n $d}
    }elseif($story.WaitingForText){
     $key="$($story.Manager)/$($story.QuestId)/$($story.Phase)/$($story.Index)/text"
     if(-not $storyInputs.Add($key)){throw 'A submitted story text input returned without advancing; no retry'}
     Start-Sleep -Milliseconds $settings.textWaitMilliseconds
     Invoke-FgoEventStoryText $ctx $q $scriptClass {Check-EventLimit} {param($n,$d)Record-Event $n $d}
    }else{Start-Sleep -Milliseconds 250}
    $transition.Restart();continue
   }
   if($PreparePartyOnly -and $s.Scene -ceq 'PartyOrganizationRootComponent'){
    $stage='party-policy-verification';throw 'Party preparation reached; stopped before party input or battle start'
   }
   if($UseGoldApples -and (Get-FgoSilverApEntry $s)){
    $stage='gold-apple-recovery';Recover-EventGoldAp $s;$transition.Restart();continue
   }
   if($UseSilverApples -and (Get-FgoSilverApEntry $s)){
    $stage='silver-apple-recovery';Recover-EventSilverAp;$transition.Restart();continue
   }
   if(Test-FgoEventRecoveryDecision $s){throw 'AP is insufficient, the party was defeated, or a recovery decision is required'}
   if(Test-FgoEventBattleEndScreen $s){
    $stage='battle-end-notice';$notice=$ctx.reader.ReadEventBattleEndNotice($commonUiClass,[int]$q.QuestId,[int]($q.Phase+1))
    Event-Button '閉じる' UILabel $notice.Message {param($v)
     $fresh=$ctx.reader.ReadEventBattleEndNotice($commonUiClass,[int]$q.QuestId,[int]($q.Phase+1));Assert-FgoEventBattleEndNoticeSame $fresh $notice
     return (Test-FgoEventBattleEndScreen $v) -and $v.SceneRoot -eq $fresh.Root
    }
    $state.battleEnded=$true;Record-Event 'battle-end-notice-closed' @{questId=$q.QuestId;phase=($q.Phase+1);proof='owned-battle-logic-end-notice'}
    $transition.Restart();continue
   }
   if(Test-FgoFlowText $s 'クエストを開始'){
    $stage='quest-confirmation';$null=Get-FgoMemoryButton $s 'クエストを開始' -RequiredText $q.Name
    $ap=Get-FgoConfirmationAp $s 'クエストを開始' -AllowZeroCost
    if(-not $ap.enough){throw 'Insufficient AP for this event quest'}
    if($state.activeQuestKind -ceq 'mission-required'){
     Event-Button 'クエストを開始' UILabel $q.Name {param($v)
      Assert-FgoEventMissionSortieStillNeeded $ctx $settings.expectedEvent $state.missionQuestPending $state.missionQuestBaseline {Check-EventLimit}
      $freshAp=Get-FgoConfirmationAp $v 'クエストを開始';return $freshAp.enough -and $freshAp.cost -eq (Get-FgoEventMissionApCost $state.missionQuestPending)
     }
    }elseif($state.activeQuestKind -ceq 'later-defense'){
     Event-Button 'クエストを開始' UILabel $q.Name {param($v)Assert-FgoLaterDefenseSortieNeeded $ctx $settings.expectedEvent $state.laterDefensePending {Check-EventLimit};$freshAp=Get-FgoConfirmationAp $v 'クエストを開始';return $freshAp.enough -and $freshAp.cost -eq 5}
    }elseif($state.activeQuestKind -ceq 'required-defense'){
     Event-Button 'クエストを開始' UILabel $q.Name {param($v)Assert-FgoRequiredDefenseSortieNeeded $ctx $settings.expectedEvent $state.requiredDefensePending {Check-EventLimit};$freshAp=Get-FgoConfirmationAp $v 'クエストを開始';return $freshAp.enough -and $freshAp.cost -eq 5}
    }else{Event-Button 'クエストを開始' UILabel $q.Name}
    $transition.Restart();Start-Sleep -Milliseconds 400;continue
   }
   if($s.Scene -eq 'FollowerRootComponent'){
    # Fixed-support quests can pass through this scene without accepting input.
    if($s.SceneState -ne 'WaitShowFriend'){Start-Sleep -Milliseconds 300;continue}
    if($settings.navigationType -ceq 'map' -and $state.pending.data.kind -ceq 'quest' -and (Test-FgoKandaSupportEntryScope $settings.expectedEvent $q)){
     $heldKandaEntry=$state.pending
     $kandaEntryProof=Confirm-FgoKandaQuestSupportEntry $ctx $settings.expectedEvent $q $state.before $heldKandaEntry {Event-Child 'Read-FgoSupport.ps1' @() -ReturnUnavailable} {Check-EventLimit}
     try{Record-Event 'input-confirmed' $kandaEntryProof}catch{$state.pending=$heldKandaEntry;throw}
     $transition.Restart();continue
    }
    $stage='support'
    $supportLocator=$null
    # The fixed farm always uses the ordinary selector. It reads the list and
    # checks the expected quest and phase itself before any selection input.
    if($settings.expectedMasterSkill){
     $supportLocator=Read-FgoPointMapObservation {$ctx.reader.ReadEventSupportLocator([int]$q.QuestId,[int]($q.Phase+1))} {Check-EventLimit}
    }else{
     $support=Event-Child 'Read-FgoSupport.ps1' @() -ReturnUnavailable
     if($support.status -eq 'unavailable'){
      $fresh=Read-FgoEventSnapshot $ctx {Check-EventLimit}
      if($fresh.Scene -ne 'FollowerRootComponent' -or $fresh.SceneState -ne 'WaitShowFriend'){$transition.Restart();continue}
      throw "Event support read stopped: $($support.reason)"
     }
     if($support.questId -ne $q.QuestId -or $support.questPhase -ne ($q.Phase+1)){throw 'Event support belongs to a different quest or phase'}
     if($settings.navigationType -ceq 'map' -and @($support.candidates).Count -gt 0 -and -not @($support.candidates|Where-Object {-not $_.npc}).Count){
      $stage='map-npc-support';Invoke-FgoEventMapNpcSupport $ctx $settings.expectedEvent $q $settings $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}
      $transition.Restart();continue
     }
    }
    $args=Get-FgoEventSupportArguments $settings $q
    if($supportLocator){$args+=@('-OwnedManager',('0x{0:X}' -f $supportLocator.Manager),'-OwnedRoot',('0x{0:X}' -f $supportLocator.Root))}
    $supportIntent=@{kind='support';questId=$q.QuestId}
    if($settings.navigationType -ceq 'map'){$supportIntent.originRun=$dir;$supportIntent.phase=$q.Phase}
    Record-Event 'input-attempt' $supportIntent
    $selected=Event-Child 'Select-FgoSupport.ps1' $args -ReturnUnsent -ReturnSupportNotSelected:($settings.navigationType -ceq 'map')
    if($settings.navigationType -ceq 'map' -and (Test-FgoEventMapSupportZeroSelection $selected)){
     Confirm-FgoEventMapSupportPending $ctx $q $state.before $state.pending $dir {Check-EventLimit} {param($n,$d)Record-Event $n $d}
     throw "Map support selection stopped without choosing a candidate: $($selected.reason)"
    }
    if(Test-FgoEventSupportUnsent $selected){Record-Event 'input-rejected' @{kind='support';proof='child-rejected-before-runtime-and-input';questId=$q.QuestId;reason=$selected.reason};throw "Event support selection was rejected before input: $($selected.reason)"}
    if($selected.status -ne 'selected' -or $selected.receipt.QuestId -ne $q.QuestId -or $selected.receipt.QuestPhase -ne ($q.Phase+1)){throw 'Event support selection was not confirmed'}
    if($settings.expectedMasterSkill -and -not $settings.useOwnedAttacker -and
       ($selected.selected.servantId -ne $settings.supportServantId -or $selected.selected.level -ne $settings.supportLevel -or $selected.selected.npc)){
     throw 'The selected support is not the requested level 120 U-Olga Marie'
    }
    if($settings.raidTarget){if($selected.selected.servantId -ne 700600 -or $selected.selected.level -ne 120 -or $selected.selected.npc){throw 'King raid support is not the requested Kintoki120'};$state.kingRaidSupport=$selected.selected;Record-Event 'king-raid-support-verified' @{questId=$q.QuestId;phase=($q.Phase+1);support=$selected.selected}}
    Record-Event 'input-confirmed' $selected.receipt;$transition.Restart();continue
   }
   if($settings.navigationType -ceq 'map' -and $s.Scene -ceq 'PartyOrganizationRootComponent' -and $state.pending.data.kind -ceq 'quest'){
    try{$partyProof=Confirm-FgoEventMapQuestPartyPending $ctx $q $state.before $state.pending {Check-EventLimit}}catch{
     if($_.Exception.GetBaseException().Message -cne 'Map quest did not reach a stable party screen'){throw}
     # The party scene can be a transient source for a direct story entry.
     # Reconcile the saved quest input from its owned destination; never tap again.
     $partyProof=Confirm-EventQuestStory $q
    }
    Record-Event 'input-confirmed' $partyProof
    $transition.Restart();continue
   }
   if($settings.partyRouting -and $s.Scene -ceq 'PartyOrganizationRootComponent' -and $s.SceneState -ceq 'WaitQuest'){
    $routeGuard=$ctx.reader.ReadEventPartyRoute505([int]$q.QuestId,[int]($q.Phase+1))
    $routeRole=if($routeGuard.Restricted){'restricted'}else{'normal'}
    if($routeGuard.PartyNumber -ne $settings.partyRouting[$routeRole].partyNumber){
     $direction=[Math]::Sign($settings.partyRouting[$routeRole].partyNumber-$routeGuard.PartyNumber)
     $stage='party-route-switch';Invoke-FgoRoutedPartySwitch $ctx $q $state.before $direction {Check-EventLimit} {param($n,$d)Record-Event $n $d} -Settings $settings;$transition.Restart();continue
    }
    if($routeGuard.Restricted -and -not (Test-FgoRoutedAutoReceipt $state.partyAutoReceipt $routeGuard $q $state.before (Get-FgoEventStoryProcessIdentity $ctx.target))){
     $routeWarning=$ctx.reader.ReadEventMapIoriWarning([int]$q.QuestId,[int]($q.Phase+1),[int]$settings.expectedEvent.eventId)
     $routeConfirm=$ctx.reader.ReadEventMapIoriAutoConfirm([int]$q.QuestId,[int]($q.Phase+1),[int]$settings.expectedEvent.eventId)
     if(-not $routeWarning -and -not $routeConfirm -and -not (Test-FgoEventPartyRestrictionScreen $s) -and -not (Get-FgoEventMapPartyConditionScreen $s)){
      $stage='party-route-auto';Invoke-FgoEventMapIoriAutoOpen $ctx $settings.expectedEvent $q $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d} -Force;$transition.Restart();continue
     }
    }
   }
   if(($settings.navigationType -ceq 'map' -or ($settings.pointMapNavigation -and (Test-FgoPointEighthPartyScope $settings.expectedEvent $q))) -and $state.mapPartyStartPending -and $s.Scene -ceq 'PartyOrganizationRootComponent' -and $s.SceneState -ceq 'WaitQuest'){
    $startRejection=$ctx.reader.ReadEventMapIoriWarning([int]$q.QuestId,[int]($q.Phase+1),[int]$settings.expectedEvent.eventId)
    if(-not $startRejection){throw 'Previous map party start has no positive battle or owned rejection; no retry'}
    Confirm-FgoEventMapIoriStartRejected $ctx $settings.expectedEvent $q $state.before $startRejection {Check-EventLimit} {param($n,$d)Record-Event $n $d}
   }
   if($settings.navigationType -ceq 'map' -and (Test-FgoTenthIoriScope $settings.expectedEvent $q) -and $s.Scene -ceq 'PartyOrganizationRootComponent' -and $s.SceneState -ceq 'WaitQuest' -and
    -not (Get-FgoEventMapPartyConditionScreen $s) -and -not (Test-FgoEventPartyRestrictionScreen $s)){
    $tenthIoriParty=$ctx.reader.ReadTenthIoriParty();Assert-FgoTenthIoriParty $tenthIoriParty
    if(-not $tenthIoriParty.Ready){
     $stage='tenth-iori-auto';Invoke-FgoTenthIoriAuto $ctx $settings.expectedEvent $q $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}
     $transition.Restart();continue
    }
   }
   if($settings.navigationType -ceq 'map' -and (Test-FgoTwelfthIoriScope $settings.expectedEvent $q) -and $s.Scene -ceq 'PartyOrganizationRootComponent' -and $s.SceneState -ceq 'WaitQuest' -and
    -not (Get-FgoEventMapPartyConditionScreen $s) -and -not (Test-FgoEventPartyRestrictionScreen $s)){
    $twelfthIoriParty=$ctx.reader.ReadTwelfthIoriParty();Assert-FgoTwelfthIoriParty $twelfthIoriParty
    if(-not $twelfthIoriParty.Ready){
     $stage='twelfth-iori-auto';Invoke-FgoTwelfthIoriAuto $ctx $settings.expectedEvent $q $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}
     $transition.Restart();continue
    }
   }
   if($settings.navigationType -ceq 'map' -and -not (Test-FgoTenthIoriScope $settings.expectedEvent $q) -and -not (Test-FgoTwelfthIoriScope $settings.expectedEvent $q) -and $s.Scene -ceq 'PartyOrganizationRootComponent' -and $s.SceneState -ceq 'WaitQuest' -and
    -not (Get-FgoEventMapPartyConditionScreen $s) -and -not (Test-FgoEventPartyRestrictionScreen $s) -and -not (Test-FgoEventAutoFormationScreen $s)){
    $ioriParty=(Read-FgoEventIoriPartyGate $ctx $settings.expectedEvent $q)
    if($ioriParty){
     $ioriWarning=$ctx.reader.ReadEventMapIoriWarning([int]$q.QuestId,[int]($q.Phase+1),[int]$settings.expectedEvent.eventId)
     if($ioriWarning){
      $stage='iori-warning-close';Invoke-FgoEventMapIoriWarningClose $ctx $settings.expectedEvent $q $state.before $ioriWarning {Check-EventLimit} {param($n,$d)Record-Event $n $d}
      $transition.Restart();continue
     }
     $ioriConfirm=$ctx.reader.ReadEventMapIoriAutoConfirm([int]$q.QuestId,[int]($q.Phase+1),[int]$settings.expectedEvent.eventId)
     if($ioriConfirm){
      $stage='iori-auto-confirm';Invoke-FgoEventMapIoriAutoConfirm $ctx $settings.expectedEvent $q $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}
      $transition.Restart();continue
     }
     if(-not $ioriParty.Ready){
      $stage='iori-auto-open';Invoke-FgoEventMapIoriAutoOpen $ctx $settings.expectedEvent $q $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d}
      $transition.Restart();continue
     }
    }
   }
   if($settings.navigationType -ceq 'map' -and (Get-FgoEventMapPartyConditionScreen $s)){
    $stage='map-party-condition';$condition=$ctx.reader.ReadEventMapPartyCondition([int]$q.QuestId,[int]($q.Phase+1),[int]$settings.expectedEvent.eventId)
    Invoke-FgoEventMapPartyConditionClose $ctx $settings.expectedEvent $q $condition {Check-EventLimit} {param($n,$d)Record-Event $n $d}
    $transition.Restart();continue
   }
   if($settings.pointMapNavigation -and $s.Scene -ceq 'PartyOrganizationRootComponent' -and $q.QuestId -eq 94164003){
    if($state.mapPartyStartPending){throw 'Previous point NPC party start is unconfirmed; no retry'}
    $stage='point-npc-party';$npcChanged=Invoke-FgoPointNpcPreparation $ctx $settings $q $state.before $state.pointNpcPending {Check-EventLimit} {param($n,$d)Record-Event $n $d}
    if($npcChanged){$transition.Restart();continue}
   }
   if($settings.pointMapNavigation -and (Test-FgoPointEighthPartyScope $settings.expectedEvent $q) -and $s.Scene -ceq 'PartyOrganizationRootComponent' -and $s.SceneState -ceq 'WaitQuest' -and -not (Test-FgoEventPartyRestrictionScreen $s)){
    $eighthParty=$ctx.reader.ReadEventMapIoriParty(94164008,2,80639)
    $eighthWarning=$ctx.reader.ReadEventMapIoriWarning(94164008,2,80639)
    if($eighthWarning){$stage='eighth-warning-close';Invoke-FgoEventMapIoriWarningClose $ctx $settings.expectedEvent $q $state.before $eighthWarning {Check-EventLimit} {param($n,$d)Record-Event $n $d};$transition.Restart();continue}
    $eighthConfirm=$ctx.reader.ReadEventMapIoriAutoConfirm(94164008,2,80639)
    if($eighthConfirm){$stage='eighth-auto-confirm';Invoke-FgoEventMapIoriAutoConfirm $ctx $settings.expectedEvent $q $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d};$transition.Restart();continue}
    if(-not $eighthParty.Ready){$stage='eighth-auto-open';Invoke-FgoEventMapIoriAutoOpen $ctx $settings.expectedEvent $q $state.before {Check-EventLimit} {param($n,$d)Record-Event $n $d};$transition.Restart();continue}
   }
   if($settings.pointMapNavigation -and $s.Scene -ceq 'PartyOrganizationRootComponent'){Assert-FgoPointMapPartySupported $ctx $settings $q}
   if(Test-FgoEventPartyRestrictionScreen $s){
    $stage='party-restriction';$setup=$ctx.reader.ReadEventSetup()
    if($setup.QuestId -ne $q.QuestId -or $setup.Phase -ne ($q.Phase+1)){throw 'Party restriction belongs to a different quest'}
    Event-Button '閉じる' UILabel '編成制限' {param($v)
     $fresh=$ctx.reader.ReadEventSetup()
     return $v.Scene -eq 'PartyOrganizationRootComponent' -and $fresh.Root -eq $setup.Root -and $fresh.Setup -eq $setup.Setup -and $fresh.QuestId -eq $q.QuestId -and $fresh.Phase -eq ($q.Phase+1)
    }
    $transition.Restart();continue
   }
   if(Test-FgoEventAutoFormationScreen $s){
    if($settings.navigationType -ceq 'map'){$ioriParty=(Read-FgoEventIoriPartyGate $ctx $settings.expectedEvent $q);if($ioriParty){throw 'Iori automatic formation confirmation requires inspection; no confirmation input sent'}}
    $stage='event-party-auto-formation';$setup=$ctx.reader.ReadEventSetup()
    if($setup.QuestId -ne $q.QuestId -or $setup.Phase -ne ($q.Phase+1)){throw 'Automatic formation belongs to a different quest'}
    Event-Button '自動編成する' UILabel '自動編成の実行確認' {param($v)
     $fresh=$ctx.reader.ReadEventSetup()
     return $v.Scene -eq 'PartyOrganizationRootComponent' -and $fresh.Root -eq $setup.Root -and $fresh.Setup -eq $setup.Setup -and $fresh.QuestId -eq $q.QuestId -and $fresh.Phase -eq ($q.Phase+1)
    }
    $transition.Restart();continue
   }
   if($s.Scene -eq 'PartyOrganizationRootComponent' -and $s.SceneState -eq 'WaitOrganizationSwap' -and (Test-FgoFlowText $s 'buttontxt_formation_05' UISprite)){
    if($settings.navigationType -ceq 'map'){
     $ioriParty=(Read-FgoEventIoriPartyGate $ctx $settings.expectedEvent $q)
     if($ioriParty -and -not $ioriParty.Ready){throw 'Iori formation proposal does not satisfy the owned starting-party requirement'}
    }
    $stage='event-party-confirm';$setup=$ctx.reader.ReadEventFormation()
    if($setup.QuestId -ne $q.QuestId -or $setup.Phase -ne ($q.Phase+1)){throw 'Event formation belongs to another quest'}
    if($settings.pointMapNavigation -and $q.QuestId -eq 94164008){$null=Assert-FgoPointEighthPrepared $ctx $settings.expectedEvent $q $state.before $setup}
    Event-Button 'buttontxt_formation_05' UISprite '' {param($v)
     $fresh=$ctx.reader.ReadEventFormation()
     if($settings.pointMapNavigation -and $q.QuestId -eq 94164008){$null=Assert-FgoPointEighthPrepared $ctx $settings.expectedEvent $q $state.before $fresh}
     if($settings.navigationType -ceq 'map'){$ioriGate=(Read-FgoEventIoriPartyGate $ctx $settings.expectedEvent $q);Assert-FgoEventIoriPreparedOwner $settings.expectedEvent $q $state.before $ioriGate $fresh;if($ioriGate -and -not $ioriGate.Ready){throw 'Iori starting-party condition changed before formation confirmation'}}
     return $v.Scene -eq 'PartyOrganizationRootComponent' -and $v.SceneState -eq 'WaitOrganizationSwap' -and $fresh.Root -eq $setup.Root -and $fresh.Setup -eq $setup.Setup -and $fresh.QuestId -eq $q.QuestId -and $fresh.Phase -eq ($q.Phase+1)
    }
    $transition.Restart();continue
   }
   if($s.Scene -eq 'PartyOrganizationRootComponent' -and $s.SceneState -eq 'WaitQuest'){
    $startButtons=@('buttontxt_queststart','buttontxt_battlestart'|Where-Object {Test-FgoFlowText $s $_ UISprite})
    if($startButtons.Count -gt 1){throw 'Event quest start is ambiguous'}
    if(-not $startButtons.Count){
     if($transition.Elapsed.TotalSeconds -gt 180){throw 'The event party is not ready for quest start'}
     Start-Sleep -Milliseconds 300;continue
    }
    $stage='party';$setup=$ctx.reader.ReadEventSetup()
    if($setup.QuestId -ne $q.QuestId -or $setup.Phase -ne ($q.Phase+1)){throw 'The prepared party belongs to a different event quest phase'}
    if($settings.expectedMasterSkill){Assert-FgoFixedFarmPreparedParty $ctx $settings $setup $state.before}
    if($settings.raidTarget){$preparedKing=Assert-FgoKingRaidPreparedSupport $ctx $settings $state.before $state.kingRaidSupport;Record-Event 'king-raid-party4-support-ready' $preparedKing}
    if($settings.partyRouting){$state.partyRouteReceipt=Confirm-FgoRoutedParty $ctx $settings $q $state.before {Check-EventLimit} $state.partyAutoReceipt;Record-Event 'party-route-ready' $state.partyRouteReceipt}
    try {Event-Button $startButtons[0] UISprite '' {
     param($v)$fresh=$ctx.reader.ReadEventSetup()
     if($settings.expectedMasterSkill){Assert-FgoFixedFarmPreparedParty $ctx $settings $fresh $state.before}
     if($settings.raidTarget){$liveRaid=Read-FgoKingRaidStatus $ctx $settings {Check-EventLimit};if($liveRaid.Owner -ne $state.before.Owner){throw 'King raid owner changed before sortie'}}
     if($settings.raidTarget){$null=Assert-FgoKingRaidPreparedSupport $ctx $settings $state.before $state.kingRaidSupport}
     if($settings.partyRouting){Assert-FgoRoutedPartyStart $ctx $settings $q $state.before $state.partyRouteReceipt}
     if($settings.pointMapNavigation -and $q.QuestId -eq 94164008){$null=Assert-FgoPointEighthPrepared $ctx $settings.expectedEvent $q $state.before $fresh}
     if($settings.pointMapNavigation -and $q.QuestId -eq 94164003){$pointNpcStart=$ctx.reader.ReadPointNpcStart505();$pointNpcWidget=Get-FgoMemoryButton $v $pointNpcStart.Button.Text -Type 'UISprite' -OwnedAddress $pointNpcStart.Button.Address -OwnedPanel $pointNpcStart.Button.Panel;Assert-FgoPointNpcStartSource $pointNpcStart $q $state.before $fresh $pointNpcWidget}
     if($settings.navigationType -ceq 'map' -and (Test-FgoKandaSupportEntryScope $settings.expectedEvent $q)){$null=Assert-FgoKandaNoPartyItems $ctx $fresh}
     if($settings.navigationType -ceq 'map'){$ioriGate=(Read-FgoEventIoriPartyGate $ctx $settings.expectedEvent $q);Assert-FgoEventIoriPreparedOwner $settings.expectedEvent $q $state.before $ioriGate $fresh;if($ioriGate -and -not $ioriGate.Ready){throw 'Iori starting-party condition changed before quest start'}}
     if($state.activeQuestKind -ceq 'mission-required'){Assert-FgoEventMissionSortieStillNeeded $ctx $settings.expectedEvent $state.missionQuestPending $state.missionQuestBaseline {Check-EventLimit}}
     if($state.activeQuestKind -ceq 'later-defense'){Assert-FgoLaterDefenseSortieNeeded $ctx $settings.expectedEvent $state.laterDefensePending {Check-EventLimit}}
     if($state.activeQuestKind -ceq 'required-defense'){Assert-FgoRequiredDefenseSortieNeeded $ctx $settings.expectedEvent $state.requiredDefensePending {Check-EventLimit}}
     return $v.Scene -eq 'PartyOrganizationRootComponent' -and $v.SceneState -eq 'WaitQuest' -and $fresh.Root -eq $setup.Root -and $fresh.Setup -eq $setup.Setup -and $fresh.QuestId -eq $setup.QuestId -and $fresh.Phase -eq $setup.Phase
    }}catch{
     if($_.Exception.GetBaseException().Message -cne 'Another active UI panel covers the button' -or $state.pending){throw}
     $freshUi=Read-FgoEventSnapshot $ctx {Check-EventLimit}
     if(-not (Test-FgoEventAutoFormationScreen $freshUi) -and -not (Test-FgoEventPartyRestrictionScreen $freshUi) -and -not ($settings.navigationType -ceq 'map' -and (Get-FgoEventMapPartyConditionScreen $freshUi))){throw}
     $freshSetup=$ctx.reader.ReadEventSetup()
     foreach($key in @('Root','Setup','QuestId','Phase')){if($freshSetup.$key -ne $setup.$key){throw 'The late formation dialog belongs to another party'}}
     Record-Event 'input-deferred' @{kind='party-start';questId=$q.QuestId;phase=($q.Phase+1);proof='same-party-owned-dialog-before-input'}
     $transition.Restart();continue
    }
    $transition.Restart();Start-Sleep -Milliseconds 500;continue
   }
   if($s.Scene -eq 'BattleRootComponent' -and -not $battleCompleted){
    $battleOptions=@{}
    $stage='battle-ready'
    if($settings.expectedMasterSkill){
     $battleOptions.CreateContext={param($repo) Wait-FgoOwnedEventBattleRuntime $ctx {Check-EventLimit}}
    }else{
     $null=Wait-FgoBattleReady -ReadinessTimeoutSeconds 360 -CheckLimit {Check-EventLimit} -Probe {
      $probe=Event-Child 'Invoke-FgoFastRun.ps1' @('-CheckRuntime') -ReturnStopped
      if($probe.status -eq 'runtime-verified' -and $probe.battleStatus -eq 'matched' -and $probe.control.BattlePhase -eq 'Tactical_Command'){$probe.battleReady=$true}
      return $probe
     }
    }
    if($settings.navigationType -ceq 'map'){$battleOptions.RequireAlternativeCompletion=$true;$battleOptions.ResultTransitionSeconds=180;$battleOptions.ReadAlternativeCompletion={param($flow,$quest,$identity,$before,$battleContext,$resultOwner,$limit)$completion=Read-FgoEventMapBattleCompletion $flow $quest $identity $before $battleContext $resultOwner $settings.expectedEvent $limit;if($completion){return $completion};if($state.activeQuestKind -ceq 'later-defense' -and $quest.QuestId -eq 94162506){return Read-FgoTerminalLaterDefenseBoneBattleCompletion $flow $settings.expectedEvent $quest $state.before $state.laterDefensePending $state.pending $resultOwner $limit};if($state.activeQuestKind -ceq 'later-defense' -and $quest.QuestId -eq 94162504){return Read-FgoTerminalLaterDefenseFluidBattleCompletion $flow $settings.expectedEvent $quest $state.before $state.laterDefensePending $state.pending $resultOwner $limit};if($state.activeQuestKind -ceq 'required-defense'){return Read-FgoTerminalDefenseBoneBattleCompletion $flow $settings.expectedEvent $quest $state.before $state.requiredDefensePending $state.pending $resultOwner $limit}}}
    if($settings.pointMapNavigation){
     $battleOptions.RequireAlternativeCompletion=$true;$battleOptions.ResultTransitionSeconds=180
     $battleOptions.ReadAlternativeCompletion={param($flow,$quest,$identity,$before,$battleContext,$resultOwner,$limit)
      return Read-FgoPointMapBattleCompletion $flow $settings $quest $identity $before $battleContext $resultOwner $limit
     }
    }
    $currentBattleSettings=Get-FgoTenthIoriBattleSettings $settings $settings.expectedEvent $q
    if($settings.partyRouting){$currentBattleSettings=Get-FgoRoutedBattleSettings $settings $q $state.before $state.partyRouteReceipt (Get-FgoEventStoryProcessIdentity $ctx.target)}
    $stage='battle';$receipt=Invoke-FgoEventBattle $ctx $q $currentBattleSettings {Check-EventLimit} {param($n,$d)Record-Event $n $d} -ResumeHand $resumeHand -WaveReceipts $state.waveReceipts -WaveSkillResume $state.kingRaidResume @battleOptions;$resumeHand=$null
    if($receipt.status -eq 'ended-without-result'){$state.battleEnded=$true;Record-Event 'event-battle-ended' $receipt}else{Record-Event 'event-battle-completed' $receipt;$battleCompleted=$true}
    $transition.Restart();continue
   }
   if($battleCompleted -and (Test-FgoFriendRequestScreen $s)){
    $stage='friend-request';Event-Button '終了する' UILabel "サポートしてくれたプレイヤーに`nフレンド申請を送りますか？";$transition.Restart();continue
   }
   if($s.Scene -eq 'TerminalSceneComponent' -and $s.SceneState -eq 'Idle'){
    $after=Read-FgoEventProgress $ctx ([int]$q.QuestId) {Check-EventLimit}
    if(Test-FgoEventProgressAdvanced $state.before $after){
     $completed++;$state.completedPhases=$completed;$state.activeQuest=$null
     Record-Event 'quest-progressed' @{questId=$q.QuestId;name=$q.Name;before=$state.before;after=$after}
     $sentButtons.Clear();$storyInputs.Clear();$interruptedQuests.Clear()
     Save-FgoFlowContext $ctx;break
    }
    if($state.battleEnded -and $transition.Elapsed.TotalSeconds -ge 5){throw 'Battle ended without quest progress; a different battle strategy is required'}
    if(-not $battleCompleted -and $transition.Elapsed.TotalSeconds -ge 5 -and $after.ChallengeCount -eq $state.before.ChallengeCount -and $after.Phase -eq $state.before.Phase -and $after.ClearCount -eq $state.before.ClearCount){
     if(@($s.Widgets|Where-Object {$_.CenterVisible -and $_.PanelDepth -gt 32}).Count){Start-Sleep -Milliseconds 300;continue}
     if($settings.partyRouting -and $state.activeQuestKind -ceq 'point-farm' -and -not $state.pending -and $state.partyRouteReceipt){
      $returnTerminal=$ctx.reader.ReadEventTerminal()
      if($returnTerminal.WarId -eq 9208 -and -not $returnTerminal.Terminal.InputEnabled){
       $key="$($q.QuestId)/$($q.Phase)";if($interruptedQuests.Contains($key)){throw 'Routed point quest returned without starting twice'}
       $returnProof=Confirm-FgoPointFarmLoginReturn $ctx $settings $state $scriptClass {Check-EventLimit}
       Record-Event 'point-farm-login-return-confirmed' $returnProof;$null=$interruptedQuests.Add($key);break
      }
     }
     if($settings.pointMapNavigation -and -not $state.pending -and $q.Type -eq 1 -and $q.AfterClear -eq 1){
      $pointTerminal=$ctx.reader.ReadEventTerminal()
      if($pointTerminal.WarId -eq 9208 -and -not $pointTerminal.Terminal.InputEnabled){
       $key="$($q.QuestId)/$($q.Phase)"
       if($interruptedQuests.Contains($key)){throw 'The point-event main returned to its map twice without progressing'}
       $stage='resume-point-map-unstarted-main'
       $pointProof=Confirm-FgoPointMapUnstartedMain $ctx $settings $state $scriptClass {Check-EventLimit}
       Record-Event 'point-map-main-unstarted-confirmed' $pointProof
       $null=$interruptedQuests.Add($key);break
      }
     }
     if($settings.navigationType -ceq 'map' -and -not $state.pending -and $q.Type -eq 1 -and $q.AfterClear -eq 1){
      $mapTerminal=Read-FgoEventMapTerminal $ctx {Check-EventLimit}
      if($mapTerminal.WarId -eq $settings.expectedEvent.warId -and -not $mapTerminal.Terminal.InputEnabled){
       $key="$($q.QuestId)/$($q.Phase)"
       if($interruptedQuests.Contains($key)){throw 'The event main returned to its map twice without progressing'}
       $stage='resume-map-unstarted-main'
       $mapMainProof=Confirm-FgoMapUnstartedMain $ctx $settings.expectedEvent $state $scriptClass {Check-EventLimit}
       Record-Event 'map-main-unstarted-confirmed' $mapMainProof
       $null=$interruptedQuests.Add($key);break
      }
     }
     try{$t=if($settings.navigationType -ceq 'map' -and $state.activeQuestKind -ceq 'main'){Read-FgoEventMapTerminal $ctx {Check-EventLimit}}else{$ctx.reader.ReadEventTerminal()}}catch{
      # The submitted Kanda quest can reach support after the loop's Terminal
      # snapshot. Observe that destination; keep the intent for its normal
      # two-pass reconciliation on the next iteration, without another input.
      if($_.Exception.GetBaseException().Message -ceq 'Expected TerminalSceneComponent, found FollowerRootComponent' -and $settings.navigationType -ceq 'map' -and (Test-FgoKandaSupportEntryScope $settings.expectedEvent $q)){
       if(Test-FgoKandaSupportEntrySceneChange $settings.expectedEvent $q $state.pending ($ctx.reader.ReadScene())){Start-Sleep -Milliseconds 300;continue}
      }
      if($_.Exception.GetBaseException().Message -in @('Invalid flow memory range','Flow state changed during read','Flow changed before snapshot validation') -and $transition.Elapsed.TotalSeconds -lt 180){Start-Sleep -Milliseconds 300;continue};throw
     }
     if($t.WarId -le 0){
      $banners=@($s.Widgets|Where-Object {$_.Type -eq 'UISprite' -and $_.CenterVisible -and $_.Text -match '^event_war_\d+$'})
      if(-not $eventTarget -and $banners.Count -ne 1){throw 'The interrupted event entrance is ambiguous'}
      $banner=Get-FgoEventEntrance $s $eventTarget
      Event-Button $banner.Text UISprite '' {param($v)
       if($settings.expectedEvent){
        $freshTarget=$ctx.reader.ReadEventTarget($WarId,$settings.expectedEvent.eventId);Assert-FgoEventTarget $freshTarget $settings.expectedEvent
        if($freshTarget.BannerId -ne $eventTarget.BannerId){throw 'Event entrance banner changed before input'}
       }
       (Get-FgoEventEntrance $v $eventTarget).Address -eq $banner.Address
      }
      $transition.Restart();Start-Sleep -Milliseconds 500;continue
     }
     $listPhase=if($state.activeQuestKind -ceq 'fixed-farm' -or ($state.activeQuestKind -ceq 'mission-required' -and $q.RepeatProgress)){$q.Phase+1}else{$q.Phase}
     $same=@($t.Quests|Where-Object {$_.QuestId -eq $q.QuestId -and $_.Phase -eq $listPhase -and $_.TouchType -eq 1})
     if($t.WarId -eq $state.warId -and $t.Terminal.InputEnabled -and $same.Count -eq 1){
      $key="$($q.QuestId)/$($q.Phase)"
      if(-not $interruptedQuests.Add($key)){throw 'The event quest returned before battle twice without progressing'}
      Record-Event 'event-quest-interrupted' @{questId=$q.QuestId;phase=$q.Phase;before=$state.before;after=$after;proof='playable-quest-and-unchanged-challenge-count'}
      $state.activeQuest=$null;$state.pending=$null;Save-EventState;break
     }
    }
   }
   if($transition.Elapsed.TotalSeconds -gt 180){throw 'Event quest did not reach a recognized story, battle, or confirmed progress state'}
   Start-Sleep -Milliseconds 300
  }
 }
 if(-not $Continuous -and $completed -ge $settings.maxQuests){$state.status='limit-reached';$state.reason='Reached maxQuests'}
 Save-EventState
 $result=@{status=$state.status;source='host-memory';warId=$state.warId;warName=$state.warName;completedPhases=$completed;reason=$state.reason;elapsedSeconds=[Math]::Round($timer.Elapsed.TotalSeconds,3);evidence=$dir}
 if($UseGoldApples){$result.goldApplesUsed=$state.goldApplesUsed;$result.goldAppleLimit=$state.goldAppleLimit;$result.goldRecoveryId=$state.goldRecoveryId}
 $result|ConvertTo-Json -Depth 5|Set-Content -LiteralPath (Join-Path $dir 'result.json') -Encoding utf8;$result|ConvertTo-Json -Depth 5
}catch{
 $failure=$_
 New-Item -ItemType Directory -Path $dir -Force|Out-Null
 if($locked -and $ctx -and $ctx.kingRaidApStopProof -and -not $Inspect){$state.kingRaidApStopProof=$ctx.kingRaidApStopProof;Record-Event 'king-raid-ap-insufficient' $ctx.kingRaidApStopProof}
 if($locked -and $ctx -and $ctx.kingRaidApReadFailure -and -not $Inspect){$ctx.kingRaidApReadFailure|ConvertTo-Json -Depth 10|Set-Content (Join-Path $dir 'ap-read-failure.json') -Encoding utf8}
 if($locked -and $ctx -and $ctx.pointApStopProof -and -not $Inspect){$state.pointApStopProof=$ctx.pointApStopProof;Record-Event 'point-ap-insufficient' $ctx.pointApStopProof}
 $result=@{status='stopped';source='host-memory';stage=$stage;reason=$_.Exception.GetBaseException().Message;completedPhases=$completed;silverApplesUsed=$state.silverApplesUsed;goldApplesUsed=$state.goldApplesUsed;goldAppleLimit=$state.goldAppleLimit;goldRecoveryId=$state.goldRecoveryId;prepareOnly=[bool]$PrepareOnly;evidence=$dir}
 if($PrepareOnly){$result.newQuestStarts=0}
 Get-FgoEventFailureDetails $failure $stage|ConvertTo-Json -Depth 3|Set-Content -LiteralPath (Join-Path $dir 'failure.json') -Encoding utf8
 if($locked -and $ctx -and -not $Inspect){
  try{Read-FgoFlowSnapshot $ctx|ConvertTo-Json -Depth 6|Set-Content -LiteralPath (Join-Path $dir 'stop-screen.json') -Encoding utf8}catch{
   @{unavailable=$_.Exception.GetBaseException().Message}|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $dir 'stop-screen.json') -Encoding utf8
  }
 }
 if($locked -and -not $Inspect -and -not $preserveSavedState){$state.status='stopped';$state.reason=$result.reason;Save-EventState}
 $result|ConvertTo-Json -Depth 5|Set-Content -LiteralPath (Join-Path $dir 'result.json') -Encoding utf8;$result|ConvertTo-Json -Depth 5;exit 2
}finally{Close-FgoFlowContext $ctx;if($locked){$mutex.ReleaseMutex()};$mutex.Dispose()}


















