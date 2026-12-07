# Recovery of the already-cleared optional Zojoji defense. The grant has no
# native quest origin; the saved first clear is context, not an origin claim.
function Assert-FgoExtraDefenseFluidBaseline($Before){
 if($Before.QuestId -ne 94162503 -or -not $Before.Owner -or $Before.Phase -ne 0 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 0 -or $Before.Status -ne 0){throw 'Extra defense fluid has no saved unstarted baseline'}
}
function Read-FgoExtraDefenseFluidContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={}){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;Assert-FgoExtraDefenseFluidBaseline $Before
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632){throw 'Extra defense fluid belongs to another event'}
 Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9206,80632)) $Expected
 $p=$Flow.reader.ReadEventProgress(94162503)
 if($p.Owner -ne $Before.Owner -or $p.QuestId -ne 94162503 -or $p.Phase -ne 1 -or $p.ClearCount -ne 1 -or $p.ChallengeCount -ne 1 -or $p.Status -ne 0){throw 'Extra defense fluid needs a distinct owned first clear'}
 $o=$Flow.reader.ReadEventHumanoidMissionObjective(9206,80632)
 if($o.Owner -ne $Before.Owner -or -not $o.CounterPresent -or $o.Count -ne 9 -or $o.Target -ne 10){throw 'Extra defense fluid mission context changed'}
 $free=$Flow.reader.ReadEventProgress(94162804);$previous=$Flow.reader.ReadEventProgress(94162308);$gate=$Flow.reader.ReadEventProgress(94162309)
 if($free.Owner -ne $Before.Owner -or $free.Phase -ne 1 -or $free.ClearCount -ne 3 -or $free.ChallengeCount -ne 3 -or $free.Status -ne 0 -or $previous.Owner -ne $Before.Owner -or $previous.Phase -ne 4 -or $previous.ClearCount -ne 1 -or $previous.ChallengeCount -ne 4 -or $previous.Status -ne 0 -or $gate.Owner -ne $Before.Owner -or $gate.Phase -ne 0 -or $gate.ClearCount -ne 0 -or $gate.ChallengeCount -ne 0 -or $gate.Status -ne 0){throw 'Extra defense fluid progression context changed'}
 $inventory=$Flow.reader.ReadSilverApInventory();if($inventory.Owner -ne $Before.Owner){throw 'Extra defense fluid inventory belongs to another user'}
 return @{progress=$p;objective=$o;free=$free;previous=$previous;gate=$gate;inventory=$inventory}
}
function Assert-FgoExtraDefenseFluidContextSame($Before,$After){
 foreach($section in @('progress','free','previous','gate')){foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.$section.$key -ne $After.$section.$key){throw 'Extra defense fluid progress changed'}}}
 Assert-FgoEventMissionObjectiveSame $Before.objective $After.objective
 if($Before.objective.Count -ne $After.objective.Count){throw 'Extra defense fluid counter changed'}
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone','MaxAp','CarryAp','RecoverAt')){if($Before.inventory.$key -ne $After.inventory.$key){throw 'Extra defense fluid protected resources changed'}}
}
function Assert-FgoExtraDefenseFluidIntent($Saved){
 Assert-FgoExtraDefenseFluidBaseline $Saved.before;$o=$Saved.owner
 if($Saved.kind -cne 'terminal-extra-defense-fluid' -or $o.Owner -ne $Saved.before.Owner -or $o.RewardType -ne 2 -or $o.ItemId -ne 6530 -or $o.Count -ne 3 -or $o.UserServantId -ne 0 -or -not $o.Entity -or $o.OwnedCount -lt 3 -or $o.Message -cne '魔術髄液×3 GET!'){throw 'Invalid extra defense fluid intent'}
 foreach($key in @('Root','ListRoot','Map','Fsm','Action','Manager','Machine','Callback','Touch','Overlay','Panel','Label','Occurrence','OuterChain','RewardChain')){if(-not $o.$key){throw 'Extra defense fluid owner is incomplete'}}
 if($Saved.context.progress.Owner -ne $o.Owner -or $Saved.context.progress.QuestId -ne 94162503 -or $Saved.context.progress.Phase -ne 1 -or $Saved.context.progress.ClearCount -ne 1 -or $Saved.context.progress.ChallengeCount -ne 1 -or $Saved.context.progress.Status -ne 0 -or $Saved.context.objective.Owner -ne $o.Owner -or $Saved.context.objective.Count -ne 9 -or $Saved.context.inventory.Owner -ne $o.Owner -or $Saved.target.versionCode -ne 503){throw 'Extra defense fluid saved context disagrees'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if(-not $Saved.target.$key){throw 'Extra defense fluid session is incomplete'}}
 Assert-FgoTerminalItemRewardSame $o $o
}
function Confirm-FgoExtraDefenseFluidResultPending($Flow,$Expected,$Quest,$Before,$Pending,[scriptblock]$CheckLimit={}){
 Assert-FgoExtraDefenseFluidBaseline $Before
 if($Quest.QuestId -ne 94162503 -or $Quest.WarId -ne 9206 -or $Quest.Phase -ne 0 -or $Quest.PhaseCount -ne 1 -or $Quest.Type -ne 5 -or $Quest.AfterClear -ne 1 -or $Quest.Cost -ne 5 -or $Quest.ConsumeType -ne 1 -or $Pending.action -cne 'battle-input-attempt' -or $Pending.data.action -cne 'result-Next' -or $Pending.data.questId -ne 94162503 -or $Pending.data.phase -ne 1 -or -not $Pending.data.environment){throw 'Extra defense fluid has no saved result Next'}
 $last=$null;$previous=$null
 for($i=0;$i -lt 2;$i++){
  $c=Read-FgoExtraDefenseFluidContext $Flow $Expected $Before $CheckLimit;$o=$Flow.reader.ReadTerminalLaterDefenseFluidReward();if(-not $o){return $null};$ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if($o.Owner -ne $Before.Owner -or $ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $o.Root){throw 'Extra defense fluid result has another owner'}
  if($last){Assert-FgoExtraDefenseFluidContextSame $last $c;Assert-FgoTerminalItemRewardSame $previous $o;if($previous.OwnedCount -ne $o.OwnedCount){throw 'Extra defense fluid count changed'}};$last=$c;$previous=$o
  if($i -eq 0){Start-Sleep -Milliseconds 250}
 }
 return @{after=$c.progress;questId=94162503;phase=1;root=$o.Root;proof='saved-result-next-and-extra-defense-first-clear-and-owned-fluid-display-twice';inputSent=0}
}
function Complete-FgoExtraDefenseFluid($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90){
 Assert-FgoExtraDefenseFluidIntent $Saved;$o=$Saved.owner
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Extra defense fluid session changed; no retry'}}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0
 do{
  $c=Read-FgoExtraDefenseFluidContext $Flow $Expected $Saved.before $CheckLimit;Assert-FgoExtraDefenseFluidContextSame $Saved.context $c
  $inv=$Flow.reader.ReadTerminalLaterDefenseFluidInventory();if($inv.Owner -ne $o.Owner -or $inv.Entity -ne $o.Entity -or $inv.Count -ne $o.OwnedCount){throw 'Extra defense fluid inventory changed'}
  $closed=$Flow.reader.ReadTerminalItemRewardClosed([ulong]$o.Root,[ulong]$o.ListRoot,[ulong]$o.Map,[ulong]$o.Action,[ulong]$o.Label,[ulong]$o.Manager,[ulong]$o.Machine,[ulong]$o.Callback,[ulong]$o.Touch,[ulong]$o.Overlay,[ulong]$o.Occurrence,[ulong]$o.OuterChain,[ulong]$o.RewardChain)
  if($closed){$ui=Read-FgoEventSnapshot $Flow $CheckLimit;$map=Read-FgoTerminalGrantReturnMap $Flow $Expected $o $CheckLimit;if($ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneChanging -or $ui.SceneRoot -ne $o.Root -or $map.Root -ne $o.Root -or $map.WarId -ne 9206 -or $map.EventId -ne 80632 -or (-not $map.InputEnabled -and -not $map.ListInputEnabled)){throw 'Extra defense fluid returned to another map'};$stable++}else{$stable=0}
  if($stable -ge 2){& $Record 'terminal-extra-defense-fluid-confirmed' @{questId=94162503;objectId=6530;count=3;owner=$o.Owner;root=$o.Root;proof='owned-extra-defense-fluid-closed-unchanged-inventory-and-event-return-twice';inputSent=0};return};Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Extra defense fluid close is unconfirmed; no retry'
}
function Invoke-FgoExtraDefenseFluid($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if($Before.QuestId -ne 94162503){return $false}
 $o=$Flow.reader.ReadTerminalLaterDefenseFluidReward();if(-not $o){return $false};$c=Read-FgoExtraDefenseFluidContext $Flow $Expected $Before $CheckLimit
 # Final context/source/UI reads are raw; a stale read never retries input.
 $current=Read-FgoExtraDefenseFluidContext $Flow $Expected $Before $CheckLimit;Assert-FgoExtraDefenseFluidContextSame $c $current
 $fresh=$Flow.reader.ReadTerminalLaterDefenseFluidReward();Assert-FgoTerminalItemRewardSame $o $fresh
 if($fresh.Owner -ne $Before.Owner -or $fresh.OwnedCount -ne $o.OwnedCount){throw 'Extra defense fluid owner or quantity changed'}
 $ui=Read-FgoFlowSnapshot $Flow
 if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $fresh.Root -or $fresh.Point.Address -ne $fresh.Overlay -or $fresh.Point.Panel -ne $fresh.Panel){throw 'Extra defense fluid input surface changed'}
 Assert-FgoWidgetUncovered $ui $fresh.Point;Assert-FgoFlowInputTarget $Flow;$point=Get-FgoButtonTouchPoint $fresh.Point
 $target=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$key]=$Flow.target.$key}
 $saved=@{kind='terminal-extra-defense-fluid';before=$Before;context=$current;owner=$fresh;target=$target};Assert-FgoExtraDefenseFluidIntent $saved
 if($Preview){return @{status='preview';saved=$saved;x=$point.X;y=$point.Y;inputSent=0}}
 & $CheckLimit;& $Record 'terminal-extra-defense-fluid-input-attempt' $saved;Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoExtraDefenseFluid $Flow $Expected $saved $CheckLimit $Record;return $true
}
function Assert-FgoExtraDefenseFluidJournal($State,$Settings,[string]$Name,$Data){
 if($Settings.navigationType -cne 'map' -or $Settings.expectedEvent.warId -ne 9206 -or $Settings.expectedEvent.eventId -ne 80632 -or $State.activeQuest -or $State.pending){throw 'Extra defense fluid journal conflicts with quest input'}
 $held=if($Name -ceq 'terminal-extra-defense-fluid-input-attempt'){$Data}else{$State.terminalExtraDefenseFluidPending};Assert-FgoExtraDefenseFluidIntent $held
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($held.before.$key -ne $State.before.$key){throw 'Extra defense fluid journal baseline changed'}}
 $allowed=if($Name -ceq 'terminal-extra-defense-fluid-confirmed'){'terminalExtraDefenseFluidPending'}else{''}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $key -cne $allowed -and $null -ne $State[$key]){throw 'Another pending action prevents extra defense fluid journal'}}
 if($Name -ceq 'terminal-extra-defense-fluid-confirmed'){
  if($Data.questId -ne 94162503 -or $Data.objectId -ne 6530 -or $Data.count -ne 3 -or $Data.owner -ne $held.owner.Owner -or $Data.root -ne $held.owner.Root -or $Data.proof -cne 'owned-extra-defense-fluid-closed-unchanged-inventory-and-event-return-twice' -or $Data.inputSent -ne 0){throw 'Extra defense fluid confirmation has no matching input'}
 }elseif($Name -cne 'terminal-extra-defense-fluid-input-attempt'){throw 'Unknown extra defense fluid journal action'}
}
