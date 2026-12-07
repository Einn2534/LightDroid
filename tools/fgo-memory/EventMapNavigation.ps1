. (Join-Path $PSScriptRoot 'EventMapPolicy.ps1')
. (Join-Path $PSScriptRoot 'EventMapListReturn.ps1')
. (Join-Path $PSScriptRoot 'EventSecondStageLoadWait.ps1')
function Assert-FgoEventMapRuntime($Context){
 if($Context.target.versionCode -ne 503){throw 'Ordinary event map navigation is verified only for FGO build 503'}
 Assert-FgoFlowReadTarget $Context
}
function Read-FgoEventMapTerminal($Context,[scriptblock]$CheckLimit){
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30)
 do {
  & $CheckLimit
  try{return $Context.reader.ReadEventMapNavigationTerminal()}catch{
   if($_.Exception.GetBaseException().Message -cin @('Quest label disagrees with source','Unsupported UI rotation/shear')){
    try{return $Context.reader.ReadEventMapQuestList()}catch{
     if($_.Exception.GetBaseException().Message -notin @('Event map quest list is not ready','Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $until){throw}
     Start-Sleep -Milliseconds 250;continue
    }
   }
   if($_.Exception.GetBaseException().Message -notin @('Scene is changing','Flow state changed during read','Flow changed before snapshot validation','Recycled quest row','Pointer outside supported user address space') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 250
  }
 }while($true)
}
function Read-FgoEventMapSpotListReady($Context,[scriptblock]$CheckLimit={},[ValidateRange(1,30)][int]$Seconds=30){
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)
 do{
  & $CheckLimit
  try{return Read-FgoEventMapTerminal $Context $CheckLimit}catch{
   # Only the list-opening animation after a submitted spot input is retried.
   if($_.Exception.GetBaseException().Message -cne 'Invalid list viewport' -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 250
  }
 }while($true)
}
function Read-FgoEventMap($Context,[int]$WarId,[scriptblock]$CheckLimit,[scriptblock]$HandleReward,[switch]$WaitForCameraTransform){
 Assert-FgoEventMapRuntime $Context
 $started=[DateTimeOffset]::UtcNow;$until=$started.AddSeconds(30);$lastState='unavailable';$rewardSteps=0;$secondStageLoad=$null
 do {
  & $CheckLimit
  $map=$null
  try{
   $map=$Context.reader.ReadEventMap($WarId)
   $lastState=$map.State
   if($secondStageLoad){Assert-FgoSecondStageLoadWaitSame $Context $map $secondStageLoad}
   else{
    $secondStageLoad=Get-FgoSecondStageLoadWait $Context $map
    if($secondStageLoad){$until=$started.AddSeconds($secondStageLoad.seconds)}
   }
   if($map.InputEnabled -or $map.ListInputEnabled){return $map}
  }catch{
   $reason=$_.Exception.GetBaseException().Message
   if($reason -notin @('Scene is changing','Flow state changed during read','Flow changed before snapshot validation','Pointer outside supported user address space') -and
    -not ($WaitForCameraTransform -and $reason -ceq 'Event map camera transform disagrees' -and [DateTimeOffset]::UtcNow -lt $until)){throw}
  }
  if($map -and $map.State -ceq 'State Roring' -and $HandleReward){
   if($rewardSteps -ge 8){throw 'Too many map rewards before spot input'}
   if(& $HandleReward){
    $rewardSteps++
    $until=[DateTimeOffset]::UtcNow.AddSeconds(30);continue
   }
  }
  if([DateTimeOffset]::UtcNow -ge $until){throw "The event map did not reach its verified spot-input state (state=$lastState)"}
  Start-Sleep -Milliseconds 250
 }while($true)
}
function Open-FgoEventMapQuestList {
 param($Context,$Settings,[scriptblock]$CheckLimit,[scriptblock]$Record,[scriptblock]$HandleNotice,[scriptblock]$HandleReward,[switch]$AvoidMasterMissionBanner)
 Assert-FgoEventMapRuntime $Context
 $expected=$Settings.expectedEvent;$target=$Context.reader.ReadEventTarget($expected.warId,$expected.eventId);Assert-FgoEventTarget $target $expected
 $entranceSent=$false;$step=0;$sceneReadyUntil=[DateTimeOffset]::UtcNow.AddSeconds(60)
 while($step -lt 12){
  & $CheckLimit;$screen=Read-FgoEventSnapshot $Context $CheckLimit
  if($screen.SceneChanging){if([DateTimeOffset]::UtcNow -ge $sceneReadyUntil){throw 'The event map scene did not settle'};Start-Sleep -Milliseconds 250;continue}
  if($commonNotice=Get-FgoCommonNotice $screen){$step++;& $HandleNotice $commonNotice;$sceneReadyUntil=[DateTimeOffset]::UtcNow.AddSeconds(60);continue}
  if($screen.Scene -ceq 'EventRewardRootComponent'){
   if(-not $HandleReward){throw 'The map returned to event rewards without a verified reward handler'}
   $step++;$null=& $HandleReward;$sceneReadyUntil=[DateTimeOffset]::UtcNow.AddSeconds(60);continue
  }
  if($screen.Scene -cne 'TerminalSceneComponent'){throw "Unsupported scene while opening the event map: $($screen.Scene)"}
  $terminal=Read-FgoEventMapTerminal $Context $CheckLimit
  if($terminal.WarId -le 0){
   # Terminal Idle precedes its map data after a story return. Do not treat
   # that intermediate frame as home or submit an entrance tap through it.
   $readyUntil=[DateTimeOffset]::UtcNow.AddSeconds(60)
   do {
    & $CheckLimit
    if($terminal.WarId -gt 0){break}
    if($HandleReward){
     if($step -ge 12){throw 'Too many deferred rewards before the event map'}
     if(& $HandleReward){
      $step++;$readyUntil=[DateTimeOffset]::UtcNow.AddSeconds(60)
      $screen=Read-FgoEventSnapshot $Context $CheckLimit;$terminal=Read-FgoEventMapTerminal $Context $CheckLimit;continue
     }
    }
    if($commonNotice=Get-FgoCommonNotice $screen){if($step++ -ge 12){throw 'Too many deferred notices before the event map'};& $HandleNotice $commonNotice}
    $banners=@($screen.Widgets|Where-Object {$_.Type -ceq 'UISprite' -and $_.CenterVisible -and $_.Text -ceq $target.Banner})
    if($banners.Count -gt 1){throw 'The target map entrance is ambiguous'}
    if($banners.Count -eq 1){
     try{$null=Get-FgoEventEntrance $screen $target;break}catch{
      if($_.Exception.GetBaseException().Message -notin @('Another active UI panel covers the button','Game UI is not stable')){throw}
     }
    }
    if([DateTimeOffset]::UtcNow -ge $readyUntil){throw 'The target event map data or its verified entrance did not become ready'}
    Start-Sleep -Milliseconds 250;$screen=Read-FgoEventSnapshot $Context $CheckLimit;$terminal=Read-FgoEventMapTerminal $Context $CheckLimit
   }while($true)
   if($terminal.WarId -gt 0){continue}
   if($entranceSent){throw 'The map entrance returned to home without entering the target event; no retry'}
   $banner=Get-FgoEventEntrance $screen $target
   $receipt=Invoke-FgoMemoryButton $Context $banner.Text -Type UISprite -SnapshotValidator {
    param($v)& $CheckLimit;$freshTarget=$Context.reader.ReadEventTarget($expected.warId,$expected.eventId);Assert-FgoEventTarget $freshTarget $expected
    return $freshTarget.BannerId -eq $target.BannerId -and (Get-FgoEventEntrance $v $target).Address -eq $banner.Address
   } -BeforeSend {& $CheckLimit;& $Record 'input-attempt' @{kind='map-entrance';warId=$expected.warId;eventId=$expected.eventId}}
   $entranceSent=$true;$until=[DateTimeOffset]::UtcNow.AddSeconds(60)
   do {
    & $CheckLimit;Start-Sleep -Milliseconds 250;$terminal=Read-FgoEventMapTerminal $Context $CheckLimit
    if($terminal.WarId -gt 0){break}
    if([DateTimeOffset]::UtcNow -ge $until){throw 'The event map entrance did not confirm; no retry'}
   }while($true)
   if($terminal.WarId -ne $expected.warId -or $terminal.EventId -ne $expected.eventId){throw 'The map entrance opened another event'}
   & $Record 'input-confirmed' @{kind='map-entrance';warId=$terminal.WarId;receipt=$receipt};continue
  }
  if($terminal.WarId -ne $expected.warId -or $terminal.EventId -ne $expected.eventId){throw 'The open map belongs to another event'}
  if($terminal.Terminal.InputEnabled -and @($terminal.Quests).Count){
   # Main selection records locked-main requirements and returns a waiting
   # state; it cannot choose free farming in a map preset.
   if($Settings.expectedQuest -or (Test-FgoEventMapListHasMain $terminal)){return $terminal}
   $step++;Invoke-FgoEventMapListReturn $Context $expected $CheckLimit $Record
   $sceneReadyUntil=[DateTimeOffset]::UtcNow.AddSeconds(60);continue
  }
  $readySelection=Wait-FgoEventMapQuestSelection $Context $expected $CheckLimit $HandleReward
  if($readySelection.terminal){continue}
  $before=$readySelection.map
  if($before.ListInputEnabled){continue}
  $selection=$readySelection.selection
  $cameraNeeded=-not $selection.spot.Button.FullyVisible
  if(-not $cameraNeeded -and $AvoidMasterMissionBanner){$cameraUi=Read-FgoEventSnapshot $Context $CheckLimit;$button=$selection.spot.Button;$cameraNeeded=@($cameraUi.Widgets|Where-Object {$_.PanelDepth -gt $button.PanelDepth -and $_.Left -lt $button.X -and $_.Right -gt $button.X -and $_.Top -lt $button.Y -and $_.Bottom -gt $button.Y}).Count -gt 0}
  if($cameraNeeded){
   Show-FgoMainMapSpot $Context $expected $CheckLimit $Record -AvoidMasterMissionBanner:$AvoidMasterMissionBanner
   continue
  }
  Assert-FgoEventExpectedQuest $Settings $selection.quest
  $progress=Read-FgoEventProgress $Context $selection.quest.QuestId $CheckLimit
  Assert-FgoEventUnclearedProgress $selection.quest $progress
  if($progress.ClearCount -ne 0){throw 'The selected map main quest is already cleared'}
  Assert-FgoEventMapSpotUncovered $before $selection (Read-FgoEventSnapshot $Context $CheckLimit)
  Assert-FgoFlowInputTarget $Context
  $fresh=Read-FgoEventMap $Context $expected.warId $CheckLimit;$confirmed=Get-FgoEventMapSelection $fresh -IncludeLocked
  Assert-FgoEventMapSelectionSame $fresh $confirmed $before $selection
  Assert-FgoEventMapSpotUncovered $fresh $confirmed (Read-FgoEventSnapshot $Context $CheckLimit)
  $afterProgress=Read-FgoEventProgress $Context $selection.quest.QuestId $CheckLimit
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($progress.$key -ne $afterProgress.$key){throw 'Map quest progress changed before spot input'}}
  Assert-FgoEventTarget ($Context.reader.ReadEventTarget($expected.warId,$expected.eventId)) $expected
  $point=Get-FgoButtonTouchPoint $confirmed.spot.Button
  & $CheckLimit;& $Record 'input-attempt' @{kind='map-spot';warId=$fresh.WarId;eventId=$fresh.EventId;root=$fresh.Root;mapId=$fresh.MapId;spotId=$confirmed.spot.SpotId;spotName=$confirmed.spot.Name;questId=$confirmed.quest.QuestId;phase=$confirmed.quest.Phase;map=$fresh.Map;cameraRect=$fresh.CameraRect;x=$point.X;y=$point.Y}
  Send-FgoFlowTap $Context $point.X $point.Y
  $until=[DateTimeOffset]::UtcNow.AddSeconds(30)
  do {
   & $CheckLimit;Start-Sleep -Milliseconds 250;$terminal=Read-FgoEventMapSpotListReady $Context $CheckLimit
   if(Test-FgoEventMapOpenedList $terminal $fresh $confirmed){
    & $Record 'input-confirmed' @{kind='map-spot';warId=$fresh.WarId;spotId=$confirmed.spot.SpotId;questId=$confirmed.quest.QuestId;phase=$confirmed.quest.Phase;proof='same-event-owned-list-with-requested-quest-phase'}
    return $terminal
   }
   if($terminal.WarId -ne $fresh.WarId -or $terminal.EventId -ne $fresh.EventId){throw 'The selected spot returned to another event; no retry'}
  }while([DateTimeOffset]::UtcNow -lt $until)
  throw 'The selected map spot did not confirm the requested quest list; no retry'
 }
 throw 'Too many notices while opening the event map'
}
function Wait-FgoEventMapQuestSelection {
 param($Context,$Expected,[scriptblock]$CheckLimit={},[scriptblock]$HandleReward,[ValidateRange(1,30)][int]$Seconds=30)
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)
 do{
  & $CheckLimit
  Assert-FgoEventTarget ($Context.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  # The next section can open its board while map reloading is finishing.
  # A ready owned list needs no camera/spot traversal. Let the caller apply
  # its normal main-list/free-list policy on the next iteration.
  $terminal=Read-FgoEventMapTerminal $Context $CheckLimit
  if($terminal.WarId -ne $Expected.warId -or $terminal.EventId -ne $Expected.eventId){throw 'Map selection wait returned to another event'}
  if($terminal.Terminal.InputEnabled -and @($terminal.Quests).Count){return @{terminal=$terminal;map=$null;selection=$null}}
  # Wait only inside the native read; reward callbacks may have submitted input
  # and must propagate their own failures without another callback invocation.
  $map=Read-FgoEventMap $Context $Expected.warId $CheckLimit $HandleReward -WaitForCameraTransform
  if($map.ListInputEnabled){return @{map=$map;selection=$null}}
  $selection=Get-FgoEventMapSelection $map -IncludeLocked
  if($selection){return @{map=$map;selection=$selection}}
  if([DateTimeOffset]::UtcNow -ge $until){throw 'No supported playable main quest on this map; mission or special progression needs support'}
  Start-Sleep -Milliseconds 250
 }while($true)
}
function Confirm-FgoEventMapSpotPending {
 param($Context,$Expected,$Pending,[scriptblock]$CheckLimit,[scriptblock]$Record)
 Assert-FgoEventMapRuntime $Context;$data=$Pending.data
 if($data.kind -cne 'map-spot' -or $data.warId -ne $Expected.warId -or ($data.eventId -and $data.eventId -ne $Expected.eventId)){throw 'Pending map spot belongs to another event; no retry'}
 $ownedList=$null
 for($i=0;$i -lt 2;$i++){
  & $CheckLimit;$currentList=Read-FgoEventMapSpotListReady $Context $CheckLimit
  if($currentList.WarId -ne $Expected.warId -or $currentList.EventId -ne $Expected.eventId -or -not $currentList.Terminal.InputEnabled -or
   ($data.root -and $currentList.Terminal.Root -ne $data.root) -or $Context.reader.P($currentList.Terminal.ListRoot,'mTerminalMap') -ne $data.map){throw 'Pending map spot did not open its owned event list; no retry'}
  $row=@($currentList.Quests|Where-Object QuestId -eq $data.questId)
  if($row.Count -ne 1 -or $row[0].Phase -ne $data.phase){throw 'Pending map spot did not confirm its requested quest phase; no retry'}
  $progress=Read-FgoEventProgress $Context $data.questId $CheckLimit;Assert-FgoEventUnclearedProgress $row[0] $progress
  if($progress.ClearCount -ne 0){throw 'Pending map quest was cleared by another input; no retry'}
  $identity=@($currentList.Terminal.Root,$currentList.Terminal.Manager,$row[0].Row.Info,$row[0].Row.Entity,$row[0].Phase,$row[0].TouchType,$row[0].DisplayType,$row[0].UnlockMessage) -join '/'
  if($i -and $identity -cne $ownedList){throw 'Pending map spot list changed during reconciliation'}
  $ownedList=$identity;Start-Sleep -Milliseconds 500
 }
 & $Record 'input-confirmed' @{kind='map-spot';questId=$data.questId;spotId=$data.spotId;phase=$data.phase;proof='reconciled-owned-map-list-and-unchanged-quest-progress';inputSent=0}
}
