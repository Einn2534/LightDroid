# Mission rewards belong to the map event. This never selects quests or spends AP.
. (Join-Path $PSScriptRoot 'EventMissionTab.ps1')
. (Join-Path $PSScriptRoot 'EventMissionSubstitution.ps1')
. (Join-Path $PSScriptRoot 'EventKingMissionTerminalReceipt.ps1')
function Read-FgoEventMissionRowsReady($Context,$Expected,[scriptblock]$CheckLimit={},[ValidateRange(1,30)][int]$Seconds=30){
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)
 do{
  & $CheckLimit
  try{return $Context.reader.ReadEventMissions([int]$Expected.warId,[int]$Expected.eventId)}catch{
   if($_.Exception.GetBaseException().Message -notin @('Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 250
  }
 }while($true)
}
function Read-FgoEventMissionProgressReady($Context,$Expected,[int]$MissionId,[scriptblock]$CheckLimit={},[ValidateRange(1,30)][int]$Seconds=30){
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)
 do{
  & $CheckLimit
  try{return $Context.reader.ReadEventMissionProgress([int]$Expected.eventId,$MissionId)}catch{
   if($_.Exception.GetBaseException().Message -notin @('Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 250
  }
 }while($true)
}
function Get-FgoEventUnclaimedMissionRows($Context,$Expected,$Rows,[scriptblock]$CheckLimit={}){
 $owner=0
 foreach($row in @($Rows|Where-Object Status -eq 3)){
  & $CheckLimit
  $proof=Read-FgoEventMissionProgressReady $Context $Expected ([int]$row.Id) $CheckLimit
  if($row.EventId -ne $Expected.eventId -or $proof.EventId -ne $Expected.eventId -or $proof.Id -ne $row.Id -or -not $proof.Owner -or -not $proof.Entity -or ($owner -and $owner -ne $proof.Owner)){throw 'Claimable mission display has no matching owned user record'}
  $owner=$proof.Owner
  if($proof.Status -eq 5){continue}
  if($proof.Status -ne 4){throw 'Claimable mission display disagrees with user status'}
  $row
 }
}
function Assert-FgoMissionIdle($Context,[ulong]$Root){
 $scene=$Context.reader.ReadScene()
 if($scene.SceneChanging -or $scene.Scene -cne 'EventRewardRootComponent' -or $scene.SceneState -cne 'Wait_Action' -or $scene.SceneRoot -ne $Root){throw 'Mission request is still active; no claim or retry'}
}
function Read-FgoMissionResultReady($Context,$Expected,[int]$Id,[ulong]$Class,[scriptblock]$CheckLimit,[ValidateRange(1,30)][int]$Seconds=30){
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)
 do{
  & $CheckLimit
  try{return $Context.reader.ReadEventMissionResult([int]$Expected.warId,[int]$Expected.eventId,$Id,$Class)}catch{
   if($_.Exception.GetBaseException().Message -notin @('Mission result is not ready','Mission result closure is not ready','Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 250
  }
 }while($true)
}
function Assert-FgoMissionReceived($Proof,$Expected,[int]$Id,[ulong]$Owner){
 if(-not $Proof -or -not $Owner -or $Proof.Owner -ne $Owner -or $Proof.Id -ne $Id -or $Proof.EventId -ne $Expected.eventId -or $Proof.Status -ne 5 -or -not $Proof.Entity){throw 'Mission has no owned received-user-data proof'}
}
function Assert-FgoMissionResultSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Mission result disappeared before close'}
 foreach($key in @('Root','Manager','Dialog','Callback','CloseEvent','Owner','Id','EventId','Message')){if($Before.$key -cne $After.$key){throw "Mission result changed before close: $key"}}
 foreach($key in @('Address','Panel','Text')){if($Before.Button.$key -cne $After.Button.$key){throw 'Mission result close control changed'}}
}
function Complete-FgoEventMissionTerminalReceipt {
 param($Context,$Expected,$Mission,[ulong]$Owner,$ClosePending,[ulong]$CommonClass,[scriptblock]$CheckLimit={},[scriptblock]$Record)
 if($ClosePending.kind -cne 'mission-result-close' -or $ClosePending.missionId -ne $Mission.Id -or $ClosePending.result.Id -ne $Mission.Id -or $ClosePending.result.EventId -ne $Expected.eventId -or $ClosePending.result.Owner -ne $Owner -or $ClosePending.result.Root -ne $Mission.Root -or $ClosePending.result.Manager -ne $Mission.Manager){throw 'Mission terminal return has no matching saved result close intent'}
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$last=$null;$stable=0
 do{
  & $CheckLimit
  Assert-FgoMissionReceived (Read-FgoEventMissionProgressReady $Context $Expected $Mission.Id $CheckLimit) $Expected $Mission.Id $Owner
  $scene=$Context.reader.ReadScene();$root=0;$proof=$null
  if(-not $scene.SceneChanging -and $scene.Scene -ceq 'TerminalSceneComponent' -and $scene.SceneState -ceq 'Idle'){
   $root=$Context.reader.ReadTerminalGrantIdleRoot()
   if(-not $root){$root=$Context.reader.ReadMissionTerminalAfterRetiredSilver([int]$Expected.warId,[int]$Expected.eventId,$Owner)}
   if($root -and $root -ne $scene.SceneRoot){throw 'Mission terminal changed during return read'}
  }elseif(-not $scene.SceneChanging -and ($scene.Scene -cne 'EventRewardRootComponent' -or $scene.SceneRoot -ne $Mission.Root)){
   throw 'Mission result returned to an unexpected scene'
  }
  if($root -and $Context.reader.ReadEventMissionResultAbsent($CommonClass)){
   $terminal=Read-FgoEventMapTerminal $Context $CheckLimit
   if($terminal.WarId -ne $Expected.warId -or $terminal.EventId -ne $Expected.eventId -or $terminal.Terminal.Root -ne $root){throw 'Mission result returned to another event terminal'}
   $map=$Context.reader.ReadEventMap([int]$Expected.warId)
   if($map.Root -eq $root -and $map.EventId -eq $Expected.eventId -and ($map.InputEnabled -or $map.ListInputEnabled)){$proof="$root/$($map.ListRoot)/$($map.Map)"}
  }
  if($proof){if($proof -ceq $last){$stable++}else{$stable=1};$last=$proof}else{$stable=0;$last=$null}
  if($stable -ge 2){& $Record 'mission-input-confirmed' @{missionId=$Mission.Id;proof='received-user-data-and-detached-result-and-owned-event-terminal-twice';userStatus=5;root=$root;inputSent=0};return}
  Start-Sleep -Milliseconds 300
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Mission result has no stable owned terminal return; no retry'
}
function Complete-FgoEventMissionReceipt {
 param($Context,$Expected,$Mission,[ulong]$Owner,$ClosePending,[scriptblock]$CheckLimit={},[scriptblock]$Record,$EffectPending=$null)
 Assert-FgoEventMapRuntime $Context
 $resultClass=Resolve-FgoFlowCommonUiClass $Context
 for($i=0;$i -lt 2;$i++){& $CheckLimit;Assert-FgoMissionReceived (Read-FgoEventMissionProgressReady $Context $Expected $Mission.Id $CheckLimit) $Expected $Mission.Id $Owner;Start-Sleep -Milliseconds 250}
 if($EffectPending -or ($Mission.Id -eq 80632091 -and $Context.reader.ReadScene().SceneState -ceq 'ShowEffect')){
  if($ClosePending){throw 'Mission effect overlaps an unconfirmed result close; no retry'}
  Invoke-FgoMissionServantReward $Context $Expected $Mission $Owner $EffectPending $CheckLimit $Record
 }
 if($Context.reader.ReadScene().Scene -ceq 'TerminalSceneComponent'){
  if($Expected.warId -eq 9206 -and $Expected.eventId -eq 80632 -and $Mission.Id -eq 80632008){Complete-FgoKingMissionTerminalReceipt $Context $Expected $Mission $Owner $ClosePending $resultClass $CheckLimit $Record;return}
  Complete-FgoEventMissionTerminalReceipt $Context $Expected $Mission $Owner $ClosePending $resultClass $CheckLimit $Record;return
 }
 $closeJournal=@{pending=$ClosePending}
 $missionResult=Read-FgoMissionResultReady $Context $Expected $Mission.Id $resultClass $CheckLimit
 if($missionResult){
  if($ClosePending){throw 'Previous mission result close is unconfirmed and still visible; no retry'}
  $null=Invoke-FgoMemoryButton $Context '閉じる' -SnapshotValidator {
   param($v)& $CheckLimit
   $freshResult=$Context.reader.ReadEventMissionResult([int]$Expected.warId,[int]$Expected.eventId,[int]$Mission.Id,$resultClass)
   Assert-FgoMissionResultSame $missionResult $freshResult
   Assert-FgoMissionReceived ($Context.reader.ReadEventMissionProgress([int]$Expected.eventId,[int]$Mission.Id)) $Expected $Mission.Id $Owner
   return $v.SceneRoot -eq $missionResult.Root -and (Get-FgoMemoryButton $v '閉じる').Address -eq $missionResult.Button.Address
  } -BeforeSend {& $CheckLimit;$closeJournal.pending=@{kind='mission-result-close';missionId=$Mission.Id;result=$missionResult};& $Record 'mission-result-input-attempt' $closeJournal.pending}
 }
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$stable=0
 do{
  & $CheckLimit;Start-Sleep -Milliseconds 300
  Assert-FgoMissionReceived (Read-FgoEventMissionProgressReady $Context $Expected $Mission.Id $CheckLimit) $Expected $Mission.Id $Owner
  if($Context.reader.ReadScene().Scene -ceq 'TerminalSceneComponent'){
   if($Expected.warId -eq 9206 -and $Expected.eventId -eq 80632 -and $Mission.Id -eq 80632008){Complete-FgoKingMissionTerminalReceipt $Context $Expected $Mission $Owner $closeJournal.pending $resultClass $CheckLimit $Record;return}
   Complete-FgoEventMissionTerminalReceipt $Context $Expected $Mission $Owner $closeJournal.pending $resultClass $CheckLimit $Record;return
  }
  $remaining=Read-FgoMissionResultReady $Context $Expected $Mission.Id $resultClass $CheckLimit
  $scene=$Context.reader.ReadScene()
  if(-not $remaining -and $scene.SceneState -ceq 'Wait_Action'){$stable++}else{$stable=0}
  if($stable -ge 2){
   if($Expected.warId -eq 9206 -and $Expected.eventId -eq 80632 -and $Mission.Id -eq 80632008){Complete-FgoKingMissionTerminalReceipt $Context $Expected $Mission $Owner $closeJournal.pending $resultClass $CheckLimit $Record;return}
   if($Expected.warId -eq 9206 -and $Expected.eventId -eq 80632 -and $Mission.Id -eq 80632006){
    # No.6 returns to the event terminal after its result closes. Do not
    # start another mission/filter pass from the departing reward scene.
    Complete-FgoEventMissionTerminalReceipt $Context $Expected $Mission $Owner $closeJournal.pending $resultClass $CheckLimit $Record;return
   }
   & $Record 'mission-input-confirmed' @{missionId=$Mission.Id;proof='received-user-data-and-owned-result-closed';userStatus=5};return
  }
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Mission result close did not confirm; no retry'
}
function Confirm-FgoEventMissionPending {
 param($Context,$Expected,$Pending,[ulong]$Owner,[scriptblock]$CheckLimit={},[scriptblock]$Record)
 Assert-FgoEventMapRuntime $Context
 if($Pending.kind -ceq 'mission-entrance' -and $Pending.eventId -eq $Expected.eventId){
  if($Pending.tab){Complete-FgoMissionTabPending $Context $Expected $Pending.tab $CheckLimit $Record}
  else{Ensure-FgoEventMissionTab $Context $Expected $CheckLimit $Record}
  for($i=0;$i -lt 2;$i++){& $CheckLimit;$rows=@(Read-FgoEventMissionRowsReady $Context $Expected $CheckLimit);if(-not $rows.Count -or @($rows|Where-Object EventId -ne $Expected.eventId).Count){throw 'Mission entrance did not confirm its owned list'};Start-Sleep -Milliseconds 500}
  & $Record 'mission-input-confirmed' @{kind='mission-entrance';proof='owned-event-mission-list-twice';inputSent=0};return
 }
 $savedMission=$Pending.mission
 if($Pending.kind -cne 'mission-claim' -or -not $Owner -or $savedMission.EventId -ne $Expected.eventId -or $savedMission.Status -ne 3 -or $savedMission.Id -le 0){throw 'Saved mission input cannot be reconciled; no retry'}
 $received=Read-FgoEventMissionProgressReady $Context $Expected $savedMission.Id $CheckLimit
 if($savedMission.Id -eq 80632096 -and ($Pending.substitution -or $received.Status -eq 4)){
  if($Pending.resultClose -or $Pending.rewardEffect){throw 'Substitution notice overlaps another pending reward input'}
  if(-not (Invoke-FgoMission96Substitution $Context $Expected $savedMission $Owner $Pending.substitution $CheckLimit $Record)){throw 'No96 claim is unreceived without its owned substitution notice; preserve pending, no retry'}
  $received=Read-FgoEventMissionProgressReady $Context $Expected $savedMission.Id $CheckLimit
 }
 if($received.Status -eq 5){Complete-FgoEventMissionReceipt $Context $Expected $savedMission $Owner $Pending.resultClose $CheckLimit $Record $Pending.rewardEffect;return}
 $firstProof=$null
 for($read=0;$read -lt 2;$read++){
  & $CheckLimit;$proof=Read-FgoEventMissionProgressReady $Context $Expected $savedMission.Id $CheckLimit
  if($proof.Owner -ne $Owner -or $proof.Id -ne $savedMission.Id -or $proof.EventId -ne $Expected.eventId -or $proof.Status -ne 4 -or -not $proof.Entity){throw 'Saved mission receipt is not confirmed for this user; no retry'}
  $liveRows=@(Read-FgoEventMissionRowsReady $Context $Expected $CheckLimit|Where-Object Id -eq $savedMission.Id)
  if($liveRows.Count -ne 1 -or $liveRows[0].Status -ne 3 -or -not $liveRows[0].Button -or $liveRows[0].Progress -lt $liveRows[0].Target){throw 'Mission receipt needs an owned claimable row; no retry'}
  Assert-FgoMissionIdle $Context $liveRows[0].Root
  if($firstProof){foreach($key in @('Owner','Id','EventId','Status','Entity')){if($proof.$key -ne $firstProof.$key){throw 'Mission receipt changed during reconciliation'}}}
  $firstProof=$proof;Start-Sleep -Milliseconds 500
 }
 & $Record 'mission-input-rejected' @{missionId=$savedMission.Id;proof='fresh-user-data-and-owned-row-confirm-still-unclaimed-twice';progress=$proof;inputSent=0}
}
function Assert-FgoEventMissionSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Mission disappeared before input'}
 foreach($key in @('Root','Manager','Row','Entity','EventId','Id','Number','Status','Target','Progress','Message','View')){if($Before.$key -cne $After.$key){throw "Mission changed before input: $key"}}
 if($After.Status -ne 3 -or $After.Target -le 0 -or $After.Progress -lt $After.Target -or -not $After.Button){throw 'Mission is not claimable'}
 foreach($key in @('Address','Panel','Text')){if($Before.Button.$key -cne $After.Button.$key){throw 'Mission control changed before input'}}
}
function Invoke-FgoEventMissionClaim {
 param($Context,$Expected,$Mission,[scriptblock]$CheckLimit={},[scriptblock]$Record)
 Assert-FgoEventMapRuntime $Context
 $missionOwner=$Mission
 Assert-FgoEventMissionSame $missionOwner $missionOwner
 if($missionOwner.EventId -ne $Expected.eventId){throw 'Mission belongs to another event'}
 Assert-FgoMissionIdle $Context $missionOwner.Root
 $claimUser=Read-FgoEventMissionProgressReady $Context $Expected $missionOwner.Id $CheckLimit
 if(-not $claimUser.Owner -or $claimUser.Status -ne 4 -or -not $claimUser.Entity){throw 'Mission user data is not unclaimed; no claim input'}
 $claimSubmission=@{attempted=$false}
 try{$receipt=Invoke-FgoMemoryButton $Context $missionOwner.Button.Text -OwnedAddress $missionOwner.Button.Address -OwnedPanel $missionOwner.Button.Panel -SnapshotValidator {
  param($v)& $CheckLimit
  $matches=@($Context.reader.ReadEventMissions([int]$Expected.warId,[int]$Expected.eventId)|Where-Object Id -eq $missionOwner.Id)
  if($matches.Count -ne 1){throw 'Mission identity is ambiguous'}
  Assert-FgoEventMissionSame $missionOwner $matches[0]
  Assert-FgoMissionIdle $Context $missionOwner.Root
  $userNow=$Context.reader.ReadEventMissionProgress([int]$Expected.eventId,[int]$missionOwner.Id)
  if($userNow.Owner -ne $claimUser.Owner -or $userNow.Id -ne $missionOwner.Id -or $userNow.EventId -ne $Expected.eventId -or $userNow.Status -ne 4 -or $userNow.Entity -ne $claimUser.Entity){throw 'Mission receipt changed before claim input'}
  return $v.SceneRoot -eq $missionOwner.Root -and (Get-FgoMemoryButton $v $missionOwner.Button.Text -OwnedAddress $missionOwner.Button.Address -OwnedPanel $missionOwner.Button.Panel).Address -eq $missionOwner.Button.Address
 } -BeforeSend {$claimSubmission.attempted=$true;& $CheckLimit;& $Record 'mission-input-attempt' @{mission=$missionOwner;kind='mission-claim'}}}catch{
  if(-not $claimSubmission.attempted -and $_.Exception.GetBaseException().Message -ceq 'Mission changed before input: View'){
   & $Record 'mission-claim-deferred' @{missionId=$missionOwner.Id;proof='same-mission-source-with-rebuilt-view-before-send-callback';inputSent=0}
   return @{status='not-sent';reason='mission-view-rebuilt';inputSent=0}
  }
  throw
 }
 & $Record 'mission-input-sent' @{missionId=$missionOwner.Id;receipt=$receipt}
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30)
 do{
  & $CheckLimit;Start-Sleep -Milliseconds 300;$screen=Read-FgoFlowSnapshot $Context
  if(@($screen.Widgets|Where-Object {$_.CenterVisible -and $_.Text -and $_.Text.Contains('データが更新されました。')}).Count){throw 'Game data update interrupted mission receipt; completion is unconfirmed. No retry.'}
  $after=Read-FgoEventMissionProgressReady $Context $Expected $missionOwner.Id $CheckLimit
  if($after.Owner -ne $claimUser.Owner){throw 'Mission user changed after input'}
  if($missionOwner.Id -eq 80632096 -and $after.Status -eq 4){
   if(Invoke-FgoMission96Substitution $Context $Expected $missionOwner $claimUser.Owner $null $CheckLimit $Record){$after=Read-FgoEventMissionProgressReady $Context $Expected $missionOwner.Id $CheckLimit}
  }
  if($after.Status -eq 5){Complete-FgoEventMissionReceipt $Context $Expected $missionOwner $claimUser.Owner $null $CheckLimit $Record;return $receipt}
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Mission receipt did not confirm; no retry'
}
function Invoke-FgoEventMapMissions {
 param($Context,$Expected,[scriptblock]$CheckLimit={},[scriptblock]$Record)
 Assert-FgoEventMapRuntime $Context
 $screen=Read-FgoFlowSnapshot $Context
 if($screen.Scene -ceq 'TerminalSceneComponent'){
  $missionEntrance=$Context.reader.ReadEventMissionEntrance([int]$Expected.warId,[int]$Expected.eventId)
  $null=Invoke-FgoMemoryButton $Context $missionEntrance.Text -Type UISprite -SnapshotValidator {
   param($v)& $CheckLimit;$owned=$Context.reader.ReadEventMissionEntrance([int]$Expected.warId,[int]$Expected.eventId)
   return $owned.Address -eq $missionEntrance.Address -and $owned.Panel -eq $missionEntrance.Panel
  } -BeforeSend {& $CheckLimit;& $Record 'mission-input-attempt' @{kind='mission-entrance';eventId=$Expected.eventId}}
  $null=Wait-FgoFlow $Context {param($v)& $CheckLimit;return $v.Scene -ceq 'EventRewardRootComponent' -and -not $v.SceneChanging -and $v.SceneState -ceq 'Wait_Action'} 60
  Ensure-FgoEventMissionTab $Context $Expected $CheckLimit $Record
  $null=Read-FgoEventMissionRowsReady $Context $Expected $CheckLimit
  & $Record 'mission-input-confirmed' @{kind='mission-entrance';eventId=$Expected.eventId}
 }
 $seen=[Collections.Generic.HashSet[int]]::new();$deferred=@{};$count=0
 while($count -lt 100){
  & $CheckLimit;$displayRows=@(Read-FgoEventMissionRowsReady $Context $Expected $CheckLimit)
  $rows=@(Get-FgoEventUnclaimedMissionRows $Context $Expected $displayRows $CheckLimit)
  $available=@($rows|Where-Object {$_.Status -eq 3 -and $_.Button}|Sort-Object Number)
  if(-not $available.Count){
   $offscreen=@($rows|Where-Object {$_.Status -eq 3 -and $_.Target -gt 0 -and $_.Progress -ge $_.Target}|Sort-Object Number)
   if(-not $offscreen.Count){return $count}
   Set-FgoEventMissionClearFilter $Context $Expected $offscreen[0].Id $null $CheckLimit $Record
   $filtered=@(Read-FgoEventMissionRowsReady $Context $Expected $CheckLimit|Where-Object Id -eq $offscreen[0].Id)
   if($filtered.Count -ne 1){throw 'Claimable mission is missing in CLEAR filter'}
   if(-not $filtered[0].Button){Show-FgoClearEventMission $Context $Expected $offscreen[0].Id $CheckLimit $Record}
   continue
  }
  $missionId=[int]$available[0].Id
  if($seen.Contains($missionId)){throw 'Claimed mission returned; no retry'}
  $claim=Invoke-FgoEventMissionClaim $Context $Expected $available[0] $CheckLimit $Record
  if($claim.status -ceq 'not-sent' -and $claim.reason -ceq 'mission-view-rebuilt' -and $claim.inputSent -eq 0){
   $deferred[$missionId]=[int]$deferred[$missionId]+1
   if($deferred[$missionId] -gt 3){throw 'Mission view did not stabilize before input; no claim sent'}
   Start-Sleep -Milliseconds 250;continue
  }
  $null=$seen.Add($missionId);$count++
  if($Context.reader.ReadScene().Scene -ceq 'TerminalSceneComponent'){return $count}
 }
 throw 'Mission claim limit reached'
}

