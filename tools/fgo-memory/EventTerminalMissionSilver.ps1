# Close the already-granted first-clear silver display. This never recovers AP.
function Read-FgoTerminalMissionSilverMapReady($Flow,$Expected,[scriptblock]$CheckLimit={},[ValidateRange(1,30)][int]$Seconds=30){
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)
 do{
  & $CheckLimit
  try{return $Flow.reader.ReadEventMap([int]$Expected.warId)}catch{
   if($_.Exception.GetBaseException().Message -notin @('Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 250
  }
 }while($true)
}
function Read-FgoTerminalMissionSilverContext($Flow,$Expected,$Before,$Objective,[scriptblock]$CheckLimit={}){
 & $CheckLimit;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 if($Flow.target.versionCode -ne 503 -or $Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Before.QuestId -ne 94162803 -or -not $Before.Owner -or $Before.Phase -ne 0 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 0 -or $Before.Status -ne 0 -or $Objective.MissionId -ne 80632004 -or $Objective.QuestId -ne 94162803 -or $Objective.Count -lt 0 -or $Objective.Count -ge $Objective.Target){throw 'Silver display has no supported first-clear mission context'}
 $progress=Read-FgoEventProgress $Flow 94162803 $CheckLimit
 if($progress.Owner -ne $Before.Owner -or $progress.QuestId -ne 94162803 -or $progress.Phase -ne 1 -or $progress.ClearCount -ne 1 -or $progress.ChallengeCount -ne 1 -or $progress.Status -ne 0){throw 'First-clear mission quest completion changed'}
 $current=Read-FgoEventMissionObjectiveSource $Flow $Expected 80632004;Assert-FgoEventMissionObjectiveSame $Objective $current
 if($current.Owner -ne $Before.Owner -or -not $current.CounterPresent -or $current.Count -lt $current.Target -or $current.Count -le $Objective.Count){throw 'Female mission target has no completed owned counter'}
 $inventory=$Flow.reader.ReadSilverApInventory();if($inventory.Owner -ne $Before.Owner -or $inventory.Silver -lt 1){throw 'Silver display has no owned granted inventory'}
 return @{progress=$progress;objective=$current;inventory=$inventory}
}
function Assert-FgoTerminalMissionSilverContextSame($Before,$After){
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Before.progress.$key -ne $After.progress.$key){throw 'Silver display quest completion changed'}}
 Assert-FgoEventMissionObjectiveSame $Before.objective $After.objective
 if($Before.objective.Count -ne $After.objective.Count){throw 'Silver display mission counter changed'}
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone')){if($Before.inventory.$key -ne $After.inventory.$key){throw 'Silver display resource inventory changed'}}
}
function Confirm-FgoTerminalMissionSilverResultPending($Flow,$Expected,$Quest,$Before,$Objective,$Pending,[scriptblock]$CheckLimit={}){
 if($Quest.QuestId -ne 94162803 -or $Quest.Phase -ne 0 -or $Quest.WarId -ne $Expected.warId -or $Pending.action -cne 'battle-input-attempt' -or $Pending.data.action -cne 'result-Next' -or $Pending.data.questId -ne 94162803 -or $Pending.data.phase -ne 1 -or [string]::IsNullOrWhiteSpace($Pending.data.environment)){throw 'Saved silver result has no matching first-clear battle context'}
 $previous=$null;$lastContext=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;$owner=$Flow.reader.ReadTerminalMissionSilverReward();if(-not $owner){return $null}
  $context=Read-FgoTerminalMissionSilverContext $Flow $Expected $Before $Objective $CheckLimit
  $ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if($owner.Owner -ne $Before.Owner -or $ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $owner.Root){throw 'Saved result has no owned silver grant display'}
  if($previous){Assert-FgoTerminalItemRewardSame $previous $owner;Assert-FgoTerminalMissionSilverContextSame $lastContext $context};$previous=$owner;$lastContext=$context
  if($pass -eq 0){Start-Sleep -Milliseconds 250}
 }
 return @{after=$context.progress;questId=94162803;phase=1;root=$owner.Root;proof='completed-first-clear-and-female-mission-counter-and-new-owned-silver-display-twice';inputSent=0}
}
function Complete-FgoTerminalMissionSilver {
 param($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90)
 $owner=$Saved.owner
 if($Saved.kind -cne 'terminal-mission-silver' -or $owner.RewardType -ne 2 -or $owner.ItemId -ne 101 -or $owner.Count -ne 1 -or $owner.UserServantId -ne 0 -or -not $owner.Entity -or $owner.Owner -ne $Saved.before.Owner -or -not $owner.Action){throw 'Saved silver grant display is invalid'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Silver display belongs to another game session; no retry'}}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0;$last=$null
 do{
  & $CheckLimit;$context=Read-FgoTerminalMissionSilverContext $Flow $Expected $Saved.before $Saved.objective $CheckLimit;Assert-FgoTerminalMissionSilverContextSame $Saved.context $context
  $closed=$Flow.reader.ReadTerminalItemRewardClosed([ulong]$owner.Root,[ulong]$owner.ListRoot,[ulong]$owner.Map,[ulong]$owner.Action,[ulong]$owner.Label,[ulong]$owner.Manager,[ulong]$owner.Machine,[ulong]$owner.Callback,[ulong]$owner.Touch,[ulong]$owner.Overlay,[ulong]$owner.Occurrence,[ulong]$owner.OuterChain,[ulong]$owner.RewardChain)
  $destination=$null
  if($closed){
   $ui=Read-FgoEventSnapshot $Flow $CheckLimit;$terminal=Read-FgoEventMapTerminal $Flow $CheckLimit
   if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.SceneRoot -ne $owner.Root -or $terminal.Terminal.Root -ne $owner.Root){throw 'Silver display returned to another terminal owner'}
   if($terminal.WarId -eq $Expected.warId -and $terminal.EventId -eq $Expected.eventId){$map=Read-FgoTerminalMissionSilverMapReady $Flow $Expected $CheckLimit;if($map.Root -eq $owner.Root -and ($map.InputEnabled -or $map.ListInputEnabled)){$destination='expected-event-map'}}
   elseif($terminal.WarId -le 0 -and (Test-FgoTerminalHome $ui $terminal.Terminal)){$target=$Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId);Assert-FgoEventTarget $target $Expected;$null=Get-FgoEventEntrance $ui $target;$destination='owned-home-with-uncovered-expected-event-entrance'}
   elseif($terminal.WarId -gt 0){throw 'Silver display returned to another event'}
  }
  if($destination -and $destination -ceq $last){$stable++}elseif($destination){$stable=1}else{$stable=0};$last=$destination
  if($stable -ge 2){& $Record 'terminal-mission-silver-confirmed' @{objectId=101;count=1;destination=$destination;proof='owned-silver-display-detached-and-completed-first-clear-and-counter-and-unchanged-resources-and-owned-return-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Silver display closure/return is unconfirmed; no retry'
}
function Invoke-FgoTerminalMissionSilver {
 param($Flow,$Expected,$Before,$Objective,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview)
 if($Before.QuestId -ne 94162803 -or $Objective.MissionId -ne 80632004){return $false}
 & $CheckLimit;$owner=$Flow.reader.ReadTerminalMissionSilverReward();if(-not $owner){return $false}
 $context=Read-FgoTerminalMissionSilverContext $Flow $Expected $Before $Objective $CheckLimit
 if($owner.Owner -ne $Before.Owner){throw 'Silver display belongs to another user'}
 $ui=Read-FgoEventSnapshot $Flow $CheckLimit
 if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $owner.Root -or $owner.Point.Address -ne $owner.Overlay -or $owner.Point.Panel -ne $owner.Panel){throw 'Silver display has no owned stable input surface'}
 Assert-FgoWidgetUncovered $ui $owner.Point;Assert-FgoFlowInputTarget $Flow
 $fresh=$Flow.reader.ReadTerminalMissionSilverReward();Assert-FgoTerminalItemRewardSame $owner $fresh
 $current=Read-FgoTerminalMissionSilverContext $Flow $Expected $Before $Objective $CheckLimit;Assert-FgoTerminalMissionSilverContextSame $context $current
 $ui2=Read-FgoEventSnapshot $Flow $CheckLimit
 if($ui2.Status -cne 'matched' -or $ui2.SceneChanging -or $ui2.Scene -cne 'TerminalSceneComponent' -or $ui2.SceneState -cne 'Idle' -or $ui2.SceneRoot -ne $owner.Root){throw 'Silver display UI changed before input'}
 Assert-FgoWidgetUncovered $ui2 $fresh.Point;$point=Get-FgoButtonTouchPoint $fresh.Point
 if($Preview){return @{status='preview';owner=$fresh;context=$current;x=$point.X;y=$point.Y;inputSent=0}}
 $identity=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$identity[$key]=$Flow.target.$key}
 $saved=@{kind='terminal-mission-silver';before=$Before;objective=$Objective;context=$current;owner=$fresh;target=$identity}
 & $CheckLimit;& $Record 'terminal-mission-silver-input-attempt' $saved
 Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoTerminalMissionSilver $Flow $Expected $saved $CheckLimit $Record
 return $true
}
