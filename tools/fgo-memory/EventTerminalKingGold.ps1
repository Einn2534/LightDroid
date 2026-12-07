# Acknowledge an already-granted gold apple; the native origin is absent.
# Bind the current owned display to the saved first-clear progress/counter context.
function Read-FgoTerminalKingGoldContext($Flow,$Expected,$Before,$Objective,[scriptblock]$CheckLimit={},[switch]$SingleRead){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 if($Flow.target.versionCode -ne 503 -or $Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Before.QuestId -ne 94162806 -or -not $Before.Owner -or $Before.Phase -ne 0 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 0 -or $Before.Status -ne 0 -or $Objective.MissionId -ne 80632008 -or $Objective.QuestId -ne 94162806 -or $Objective.Target -ne 5 -or $Objective.Count -ne 0){throw 'Gold display has no supported first-clear mission context'}
 $progress=if($SingleRead){$Flow.reader.ReadEventProgress(94162806)}else{Read-FgoEventProgress $Flow 94162806 $CheckLimit}
 if($progress.Owner -ne $Before.Owner -or $progress.QuestId -ne 94162806 -or $progress.Phase -ne 1 -or $progress.ClearCount -ne 1 -or $progress.ChallengeCount -ne 1 -or $progress.Status -ne 0){throw 'First-clear mission quest completion changed'}
 $current=$Flow.reader.ReadEventKingMissionObjective(9206,80632,94162806);Assert-FgoEventMissionObjectiveSame $Objective $current
 if($current.Owner -ne $Before.Owner -or -not $current.CounterPresent -or -not $current.UserCounter -or $current.Count -ne 1){throw 'King mission target has no completed owned counter'}
 $inventory=$Flow.reader.ReadSilverApInventory();if($inventory.Owner -ne $Before.Owner -or $inventory.Gold -lt 1){throw 'Gold display has no owned granted inventory'}
 return @{progress=$progress;objective=$current;inventory=$inventory}
}
function Assert-FgoTerminalKingGoldContextSame($Before,$After){
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.progress.$key -ne $After.progress.$key){throw 'Gold display quest completion changed'}}
 Assert-FgoEventMissionObjectiveSame $Before.objective $After.objective
 if($Before.objective.Count -ne $After.objective.Count -or $Before.objective.UserCounter -ne $After.objective.UserCounter){throw 'Gold display mission counter changed'}
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone')){if($Before.inventory.$key -ne $After.inventory.$key){throw 'Gold display resource inventory changed'}}
}
function Assert-FgoTerminalKingGoldIntent($Saved){
 $o=$Saved.owner;$b=$Saved.before;$old=$Saved.objective;$now=$Saved.context.objective;$p=$Saved.context.progress
 if($Saved.kind -cne 'terminal-king-gold' -or $Saved.target.versionCode -ne 503 -or $b.QuestId -ne 94162806 -or $b.Phase -ne 0 -or $b.ClearCount -ne 0 -or $b.ChallengeCount -ne 0 -or $b.Status -ne 0 -or -not $b.Owner -or $old.Owner -ne $b.Owner -or $old.MissionId -ne 80632008 -or $old.QuestId -ne 94162806 -or $old.Target -ne 5 -or $old.Count -ne 0 -or $o.RewardType -ne 2 -or $o.ItemId -ne 100 -or $o.Count -ne 1 -or $o.UserServantId -ne 0 -or $o.Owner -ne $b.Owner -or -not $o.Entity -or $o.OwnedCount -lt 1 -or $o.Message -cne '黄金の果実×1 GET!' -or $Saved.context.inventory.Gold -ne $o.OwnedCount -or $Saved.context.inventory.Owner -ne $b.Owner){throw 'Invalid owned king gold display intent'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if(-not $Saved.target.$key){throw 'Missing gold display session'}}
 foreach($key in @('Root','ListRoot','Map','Fsm','Action','Manager','Machine','Callback','Touch','Overlay','Panel','Label','Occurrence','OuterChain','RewardChain')){if(-not $o.$key){throw 'Missing gold display owner'}}
 Assert-FgoTerminalItemRewardSame $o $o;Assert-FgoEventMissionObjectiveSame $old $now
 if(-not $now.CounterPresent -or -not $now.UserCounter -or $now.Count -ne 1 -or $p.Owner -ne $b.Owner -or $p.QuestId -ne 94162806 -or $p.Phase -ne 1 -or $p.ClearCount -ne 1 -or $p.ChallengeCount -ne 1 -or $p.Status -ne 0 -or -not $p.Entity){throw 'King gold display has no first-clear and counter proof'}
}
function Confirm-FgoTerminalKingGoldResultPending($Flow,$Expected,$Quest,$Before,$Objective,$Pending,[scriptblock]$CheckLimit={},$SavedMission=$null){
 Assert-FgoKingMissionPending $SavedMission;Assert-FgoKingMissionSession $Flow $SavedMission;Assert-FgoEventMissionObjectiveSame $SavedMission.objective $Objective
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($SavedMission.before.$key -ne $Before.$key){throw 'Saved gold result changed its sortie baseline'}}
 if($Quest.QuestId -ne 94162806 -or $Quest.Phase -ne 0 -or $Quest.WarId -ne $Expected.warId -or $Pending.action -cne 'battle-input-attempt' -or $Pending.data.action -cne 'result-Next' -or $Pending.data.questId -ne 94162806 -or $Pending.data.phase -ne 1 -or [string]::IsNullOrWhiteSpace($Pending.data.environment)){throw 'Saved gold result has no matching first-clear battle context'}
 $previous=$null;$lastContext=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;$owner=$Flow.reader.ReadTerminalKingGoldReward();if(-not $owner){return $null}
  $context=Read-FgoTerminalKingGoldContext $Flow $Expected $Before $Objective $CheckLimit
  $ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if($owner.Owner -ne $Before.Owner -or $ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $owner.Root){throw 'Saved result has no owned gold grant display'}
  if($previous){Assert-FgoTerminalItemRewardSame $previous $owner;Assert-FgoTerminalKingGoldContextSame $lastContext $context};$previous=$owner;$lastContext=$context
  if($pass -eq 0){Start-Sleep -Milliseconds 250}
 }
 return @{after=$context.progress;questId=94162806;phase=1;root=$owner.Root;proof='completed-first-clear-and-king-mission-counter-and-current-owned-gold-display-twice';inputSent=0}
}
function Assert-FgoTerminalKingGoldJournal($State,$Settings,$Name,$Data){
 if($Settings.navigationType -cne 'map' -or $Settings.expectedEvent.warId -ne 9206 -or $Settings.expectedEvent.eventId -ne 80632 -or $State.activeQuest -or $State.pending -or $State.missionQuestPending.objective.MissionId -ne 80632008){throw 'Gold display has no unique completed king sortie context'}
 $held=if($Name -ceq 'terminal-king-gold-input-attempt'){$Data}else{$State.terminalKingGoldPending}
 Assert-FgoTerminalKingGoldIntent $held;Assert-FgoKingMissionPending $State.missionQuestPending
 Assert-FgoEventMissionObjectiveSame $held.objective $State.missionQuestPending.objective
 if($held.objective.Count -ne $State.missionQuestPending.objective.Count){throw 'Gold display changed the planned king counter'}
 Assert-FgoKingMissionSession @{target=$State.missionQuestPending.target} $held
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($held.before.$key -ne $State.before.$key -or $held.before.$key -ne $State.missionQuestPending.before.$key){throw 'Gold display changed the saved first-clear baseline'}}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $key -cne 'missionQuestPending' -and ($Name -ceq 'terminal-king-gold-input-attempt' -or $key -cne 'terminalKingGoldPending') -and $null -ne $State[$key]){throw 'Another pending action prevents king gold display handling'}}
 if($Name -ceq 'terminal-king-gold-confirmed'){
  if($Data.objectId -ne 100 -or $Data.count -ne 1 -or $Data.owner -ne $held.owner.Owner -or $Data.inputSent -ne 0 -or $Data.proof -cne 'owned-gold-display-detached-and-completed-first-clear-and-counter-and-unchanged-resources-and-owned-return-twice'){throw 'King gold confirmation has no matching saved input'}
 }elseif($Name -cne 'terminal-king-gold-input-attempt'){throw 'Unknown king gold journal event'}
}
function Complete-FgoTerminalKingGold {
 param($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90)
 $owner=$Saved.owner
 Assert-FgoTerminalKingGoldIntent $Saved
 if($Saved.kind -cne 'terminal-king-gold' -or $owner.RewardType -ne 2 -or $owner.ItemId -ne 100 -or $owner.Count -ne 1 -or $owner.UserServantId -ne 0 -or -not $owner.Entity -or $owner.Owner -ne $Saved.before.Owner -or -not $owner.Action){throw 'Saved gold grant display is invalid'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Gold display belongs to another game session; no retry'}}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0;$last=$null
 do{
  & $CheckLimit;$context=Read-FgoTerminalKingGoldContext $Flow $Expected $Saved.before $Saved.objective $CheckLimit;Assert-FgoTerminalKingGoldContextSame $Saved.context $context
  $closed=$Flow.reader.ReadTerminalItemRewardClosed([ulong]$owner.Root,[ulong]$owner.ListRoot,[ulong]$owner.Map,[ulong]$owner.Action,[ulong]$owner.Label,[ulong]$owner.Manager,[ulong]$owner.Machine,[ulong]$owner.Callback,[ulong]$owner.Touch,[ulong]$owner.Overlay,[ulong]$owner.Occurrence,[ulong]$owner.OuterChain,[ulong]$owner.RewardChain)
  $destination=$null
  if($closed){
   $ui=Read-FgoEventSnapshot $Flow $CheckLimit;$terminal=Read-FgoEventMapTerminal $Flow $CheckLimit
   if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.SceneRoot -ne $owner.Root -or $terminal.Terminal.Root -ne $owner.Root){throw 'Gold display returned to another terminal owner'}
   if($terminal.WarId -eq $Expected.warId -and $terminal.EventId -eq $Expected.eventId){$map=Read-FgoTerminalGrantReturnMap $Flow $Expected $owner $CheckLimit;if($map.Root -eq $owner.Root -and ($map.InputEnabled -or $map.ListInputEnabled)){$destination='expected-event-map'}}
   elseif($terminal.WarId -le 0 -and (Test-FgoTerminalHome $ui $terminal.Terminal)){$target=$Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId);Assert-FgoEventTarget $target $Expected;$null=Get-FgoEventEntrance $ui $target;$destination='owned-home-with-uncovered-expected-event-entrance'}
   elseif($terminal.WarId -gt 0){throw 'Gold display returned to another event'}
  }
  if($destination -and $destination -ceq $last){$stable++}elseif($destination){$stable=1}else{$stable=0};$last=$destination
  if($stable -ge 2){& $Record 'terminal-king-gold-confirmed' @{objectId=100;count=1;owner=$owner.Owner;destination=$destination;proof='owned-gold-display-detached-and-completed-first-clear-and-counter-and-unchanged-resources-and-owned-return-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Gold display closure/return is unconfirmed; no retry'
}
function Invoke-FgoTerminalKingGold {
 param($Flow,$Expected,$Before,$Objective,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview)
 if($Before.QuestId -ne 94162806 -or $Before.Phase -ne 0 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 0 -or $Objective.MissionId -ne 80632008){return $false}
 & $CheckLimit;$owner=$Flow.reader.ReadTerminalKingGoldReward();if(-not $owner){return $false}
 $context=Read-FgoTerminalKingGoldContext $Flow $Expected $Before $Objective $CheckLimit
 if($owner.Owner -ne $Before.Owner){throw 'Gold display belongs to another user'}
 $ui=Read-FgoEventSnapshot $Flow $CheckLimit
 if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $owner.Root -or $owner.Point.Address -ne $owner.Overlay -or $owner.Point.Panel -ne $owner.Panel){throw 'Gold display has no owned stable input surface'}
 Assert-FgoWidgetUncovered $ui $owner.Point;Assert-FgoFlowInputTarget $Flow
 $current=Read-FgoTerminalKingGoldContext $Flow $Expected $Before $Objective $CheckLimit -SingleRead;Assert-FgoTerminalKingGoldContextSame $context $current
 $fresh=$Flow.reader.ReadTerminalKingGoldReward();Assert-FgoTerminalItemRewardSame $owner $fresh
 if($fresh.OwnedCount -ne $current.inventory.Gold -or $fresh.OwnedCount -ne $owner.OwnedCount){throw 'Gold display granted balance changed before input'}
 $ui2=$Flow.reader.Read()
 if($ui2.Status -cne 'matched' -or $ui2.SceneChanging -or $ui2.Scene -cne 'TerminalSceneComponent' -or $ui2.SceneState -cne 'Idle' -or $ui2.SceneRoot -ne $owner.Root){throw 'Gold display UI changed before input'}
 Assert-FgoWidgetUncovered $ui2 $fresh.Point;$point=Get-FgoButtonTouchPoint $fresh.Point
 $identity=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$identity[$key]=$Flow.target.$key}
 $saved=@{kind='terminal-king-gold';before=$Before;objective=$Objective;context=$current;owner=$fresh;target=$identity}
 Assert-FgoTerminalKingGoldIntent $saved
 if($Preview){return @{status='preview';saved=$saved;owner=$fresh;context=$current;x=$point.X;y=$point.Y;inputSent=0}}
 & $CheckLimit;Assert-FgoFlowInputTarget $Flow;& $CheckLimit;& $Record 'terminal-king-gold-input-attempt' $saved
 Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoTerminalKingGold $Flow $Expected $saved $CheckLimit $Record
 return $true
}

