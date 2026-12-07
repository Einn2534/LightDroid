# Separate profile for an already-granted QP display after the
# second territory battle. This does not claim that the display retained a quest origin.
function Read-FgoTerminalLandQpMapReady($Flow,$Expected,[scriptblock]$CheckLimit={},[ValidateRange(1,30)][int]$Seconds=30){
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)
 do{& $CheckLimit;try{return $Flow.reader.ReadEventMap([int]$Expected.warId)}catch{if($_.Exception.GetBaseException().Message -notin @('Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $until){throw};Start-Sleep -Milliseconds 250}}while($true)
}
function Read-FgoTerminalLandQpContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={}){
 & $CheckLimit;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 if($Flow.target.versionCode -ne 503 -or $Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Before.QuestId -ne 94163001 -or -not $Before.Owner -or $Before.Phase -ne 0 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 0 -or $Before.Status -ne 0){throw 'QP display has no verified territory-battle context'}
 $progress=Read-FgoEventProgress $Flow 94163001 $CheckLimit
 if($progress.Owner -ne $Before.Owner -or $progress.QuestId -ne 94163001 -or $progress.Phase -ne 1 -or $progress.ClearCount -ne 1 -or $progress.ChallengeCount -ne 1 -or $progress.Status -ne 0){throw 'Territory battle completion changed during QP display'}
 return $progress
}
function Confirm-FgoTerminalLandQpResultPending($Flow,$Expected,$Quest,$Before,$Pending,[scriptblock]$CheckLimit={}){
 if($Quest.QuestId -ne 94163001 -or $Quest.Phase -ne 0 -or $Quest.WarId -ne $Expected.warId -or $Pending.action -cne 'battle-input-attempt' -or $Pending.data.action -cne 'result-Next' -or $Pending.data.questId -ne 94163001 -or $Pending.data.phase -ne 1 -or [string]::IsNullOrWhiteSpace($Pending.data.environment)){throw 'Saved territory result input has no matching battle context'}
 $previous=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;$owner=$Flow.reader.ReadTerminalLandQpReward()
  if(-not $owner){return $null}
  $after=Read-FgoTerminalLandQpContext $Flow $Expected $Before $CheckLimit
  $ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if($owner.Owner -ne $Before.Owner -or $ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $owner.Root){throw 'Saved result did not reach an owned terminal grant'}
  if($previous){Assert-FgoTerminalItemRewardSame $previous $owner};$previous=$owner
  if($pass -eq 0){Start-Sleep -Milliseconds 250}
 }
 return @{after=$after;questId=94163001;phase=1;root=$owner.Root;proof='completed-territory-quest-and-new-owned-terminal-grant-twice';inputSent=0}
}
function Complete-FgoTerminalLandQp {
 param($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90)
 $owner=$Saved.owner
 if($Saved.kind -cne 'terminal-land-qp' -or $owner.RewardType -ne 2 -or $owner.ItemId -ne 1 -or $owner.Count -ne 1000000 -or $owner.UserServantId -ne 0 -or -not $owner.Entity -or $owner.Owner -ne $Saved.before.Owner -or -not $owner.Action -or $owner.QpBalance -lt 1000000){throw 'Saved territory QP display is invalid'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'QP display belongs to another game session; no retry'}}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0;$last=$null
 do{
  & $CheckLimit;$progress=Read-FgoTerminalLandQpContext $Flow $Expected $Saved.before $CheckLimit
  $inventory=$Flow.reader.ReadTerminalQpInventory();if($inventory.Owner -ne $owner.Owner -or $inventory.Balance -ne $owner.QpBalance){throw 'QP display owned balance changed; no retry'}
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($progress.$key -ne $Saved.progress.$key){throw 'QP display quest context changed'}}
  $closed=$Flow.reader.ReadTerminalItemRewardClosed([ulong]$owner.Root,[ulong]$owner.ListRoot,[ulong]$owner.Map,[ulong]$owner.Action,[ulong]$owner.Label,[ulong]$owner.Manager,[ulong]$owner.Machine,[ulong]$owner.Callback,[ulong]$owner.Touch,[ulong]$owner.Overlay,[ulong]$owner.Occurrence,[ulong]$owner.OuterChain,[ulong]$owner.RewardChain)
  $destination=$null
  if($closed){
   $ui=Read-FgoEventSnapshot $Flow $CheckLimit;$terminal=Read-FgoEventMapTerminal $Flow $CheckLimit
   if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.SceneRoot -ne $owner.Root -or $terminal.Terminal.Root -ne $owner.Root){throw 'QP display returned to another terminal owner'}
   if($terminal.WarId -eq $Expected.warId -and $terminal.EventId -eq $Expected.eventId){
    $map=Read-FgoTerminalLandQpMapReady $Flow $Expected $CheckLimit
    if($map.Root -eq $owner.Root -and ($map.InputEnabled -or $map.ListInputEnabled)){$destination='expected-event-map'}
   }elseif($terminal.WarId -le 0 -and (Test-FgoTerminalHome $ui $terminal.Terminal)){
    $target=$Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId);Assert-FgoEventTarget $target $Expected;$null=Get-FgoEventEntrance $ui $target
    $destination='owned-home-with-uncovered-expected-event-entrance'
   }elseif($terminal.WarId -gt 0){throw 'QP display returned to another event'}
  }
  if($destination -and $destination -ceq $last){$stable++}elseif($destination){$stable=1}else{$stable=0};$last=$destination
  if($stable -ge 2){& $Record 'terminal-land-qp-confirmed' @{objectId=1;count=1000000;destination=$destination;proof='owned-QP-display-closed-and-completed-territory-context-and-owned-return-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'QP display closure/return is unconfirmed; no retry'
}
function Invoke-FgoTerminalLandQp {
 param($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview)
 if($Before.QuestId -ne 94163001){return $false}
 & $CheckLimit;$owner=$Flow.reader.ReadTerminalLandQpReward();if(-not $owner){return $false}
 $progress=Read-FgoTerminalLandQpContext $Flow $Expected $Before $CheckLimit
 if($owner.Owner -ne $Before.Owner){throw 'QP belongs to another user'}
 $ui=Read-FgoEventSnapshot $Flow $CheckLimit
 if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $owner.Root -or $owner.Point.Address -ne $owner.Overlay -or $owner.Point.Panel -ne $owner.Panel){throw 'QP display has no owned stable input surface'}
 Assert-FgoWidgetUncovered $ui $owner.Point;Assert-FgoFlowInputTarget $Flow
 $fresh=$Flow.reader.ReadTerminalLandQpReward();Assert-FgoTerminalItemRewardSame $owner $fresh
 if($fresh.QpBalance -ne $owner.QpBalance){throw 'QP balance changed before display input'}
 $current=Read-FgoTerminalLandQpContext $Flow $Expected $Before $CheckLimit
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($progress.$key -ne $current.$key){throw 'QP display quest context changed before input'}}
 $ui2=Read-FgoEventSnapshot $Flow $CheckLimit
 if($ui2.Status -cne 'matched' -or $ui2.SceneChanging -or $ui2.Scene -cne 'TerminalSceneComponent' -or $ui2.SceneState -cne 'Idle' -or $ui2.SceneRoot -ne $owner.Root){throw 'QP display UI changed before input'}
 Assert-FgoWidgetUncovered $ui2 $fresh.Point;$point=Get-FgoButtonTouchPoint $fresh.Point
 if($Preview){return @{status='preview';owner=$fresh;progress=$current;x=$point.X;y=$point.Y;inputSent=0}}
 $identity=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$identity[$key]=$Flow.target.$key}
 $saved=@{kind='terminal-land-qp';before=$Before;progress=$current;owner=$fresh;target=$identity}
 & $CheckLimit;& $Record 'terminal-land-qp-input-attempt' $saved
 Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoTerminalLandQp $Flow $Expected $saved $CheckLimit $Record
 return $true
}

