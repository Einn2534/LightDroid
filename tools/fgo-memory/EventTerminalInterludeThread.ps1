# Acknowledge an already-granted material display. Its native origin is gone;
# only the verified 403 completion and current owned grant are asserted.
function Read-FgoTerminalThreadContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={}){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Before.QuestId -ne 94162403 -or -not $Before.Owner -or $Before.Phase -ne 0 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 0 -or $Before.Status -ne 0){throw 'Thread display has no verified 403 first-clear context'}
 $p=Read-FgoEventProgress $Flow 94162403 $CheckLimit;$m=Read-FgoEventMissionProgressReady $Flow $Expected 80632005 $CheckLimit
 if($p.Owner -ne $Before.Owner -or $p.QuestId -ne 94162403 -or $p.Phase -ne 1 -or $p.ClearCount -ne 1 -or $p.ChallengeCount -ne 1 -or $p.Status -ne 0 -or $m.Owner -ne $Before.Owner -or $m.Id -ne 80632005 -or $m.EventId -ne 80632 -or $m.Status -ne 5 -or -not $m.Entity){throw 'Thread display completion or received mission changed'}
 return @{progress=$p;mission=$m}
}
function Assert-FgoTerminalThreadContextSame($Before,$After){
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status','Entity')){if($Before.progress.$key -ne $After.progress.$key){throw 'Thread display quest context changed'}}
 foreach($key in @('Id','EventId','Owner','Entity','Status')){if($Before.mission.$key -ne $After.mission.$key){throw 'Thread display mission context changed'}}
}
function Assert-FgoTerminalThreadIntent($Saved){
 $o=$Saved.owner
 if($Saved.kind -cne 'terminal-interlude-thread' -or $Saved.target.versionCode -ne 503 -or $Saved.before.QuestId -ne 94162403 -or -not $Saved.before.Owner -or $Saved.before.Phase -ne 0 -or $Saved.before.ClearCount -ne 0 -or $Saved.before.ChallengeCount -ne 0 -or $Saved.before.Status -ne 0 -or $o.RewardType -ne 2 -or $o.ItemId -ne 6547 -or $o.Count -ne 2 -or $o.UserServantId -ne 0 -or -not $o.Entity -or $o.Owner -ne $Saved.before.Owner -or $o.OwnedCount -lt 2 -or $o.Message -cne '虹の糸玉×2 GET!' -or -not $o.Action){throw 'Invalid saved interlude thread display'}
 foreach($key in @('Root','ListRoot','Map','Fsm','Action','Manager','Machine','Callback','Touch','Overlay','Panel','Label','Occurrence','OuterChain','RewardChain')){if(-not $o.$key){throw 'Missing saved thread display owner'}}
 Assert-FgoTerminalItemRewardSame $o $o
 if($Saved.context.progress.Owner -ne $o.Owner -or $Saved.context.progress.QuestId -ne 94162403 -or $Saved.context.progress.Phase -ne 1 -or $Saved.context.progress.ClearCount -ne 1 -or $Saved.context.progress.ChallengeCount -ne 1 -or $Saved.context.progress.Status -ne 0 -or $Saved.context.mission.Owner -ne $o.Owner -or $Saved.context.mission.Id -ne 80632005 -or $Saved.context.mission.EventId -ne 80632 -or $Saved.context.mission.Status -ne 5){throw 'Saved thread display context disagrees'}
}
function Complete-FgoTerminalInterludeThread($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90){
 Assert-FgoTerminalThreadIntent $Saved;$o=$Saved.owner
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Thread display belongs to another session; no retry'}}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$last=$null;$stable=0
 do{
  & $CheckLimit;$c=Read-FgoTerminalThreadContext $Flow $Expected $Saved.before $CheckLimit;Assert-FgoTerminalThreadContextSame $Saved.context $c
  $inventory=$Flow.reader.ReadTerminalInterludeThreadInventory()
  if($inventory.Owner -ne $o.Owner -or $inventory.Entity -ne $o.Entity -or $inventory.Count -ne $o.OwnedCount){throw 'Granted thread inventory changed; no retry'}
  $closed=$Flow.reader.ReadTerminalItemRewardClosed([ulong]$o.Root,[ulong]$o.ListRoot,[ulong]$o.Map,[ulong]$o.Action,[ulong]$o.Label,[ulong]$o.Manager,[ulong]$o.Machine,[ulong]$o.Callback,[ulong]$o.Touch,[ulong]$o.Overlay,[ulong]$o.Occurrence,[ulong]$o.OuterChain,[ulong]$o.RewardChain)
  $destination=$null
  if($closed){
   $ui=Read-FgoEventSnapshot $Flow $CheckLimit;$t=Read-FgoEventMapTerminal $Flow $CheckLimit
   if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $o.Root -or $t.Terminal.Root -ne $o.Root){throw 'Thread display returned to another terminal'}
   if($t.WarId -eq $Expected.warId -and $t.EventId -eq $Expected.eventId){$map=Read-FgoTerminalGrantReturnMap $Flow $Expected $o $CheckLimit;if($map.Root -eq $o.Root -and ($map.InputEnabled -or $map.ListInputEnabled)){$destination='expected-event-map'}}
   elseif($t.WarId -le 0 -and (Test-FgoTerminalHome $ui $t.Terminal)){$target=$Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId);Assert-FgoEventTarget $target $Expected;$null=Get-FgoEventEntrance $ui $target;$destination='owned-home-with-uncovered-expected-event-entrance'}
   elseif($t.WarId -gt 0){throw 'Thread display returned to another event'}
  }
  if($destination -and $destination -ceq $last){$stable++}elseif($destination){$stable=1}else{$stable=0};$last=$destination
  if($stable -ge 2){& $Record 'terminal-interlude-thread-confirmed' @{objectId=6547;count=2;owner=$o.Owner;destination=$destination;proof='owned-thread-display-closed-unchanged-inventory-and-completed-interlude-return-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Thread display closure/return is unconfirmed; no retry'
}
function Invoke-FgoTerminalInterludeThread($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if($Before.QuestId -ne 94162403){return $false}
 & $CheckLimit;$o=$Flow.reader.ReadTerminalInterludeThreadReward();if(-not $o){return $false}
 $c=Read-FgoTerminalThreadContext $Flow $Expected $Before $CheckLimit
 if($o.Owner -ne $Before.Owner){throw 'Thread display belongs to another user'}
 $ui=Read-FgoEventSnapshot $Flow $CheckLimit
 if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $o.Root -or $o.Point.Address -ne $o.Overlay -or $o.Point.Panel -ne $o.Panel){throw 'Thread display has no owned input surface'}
 Assert-FgoWidgetUncovered $ui $o.Point;Assert-FgoFlowInputTarget $Flow
 $fresh=$Flow.reader.ReadTerminalInterludeThreadReward();Assert-FgoTerminalItemRewardSame $o $fresh
 if($o.OwnedCount -ne $fresh.OwnedCount){throw 'Thread inventory changed before input'}
 $current=Read-FgoTerminalThreadContext $Flow $Expected $Before $CheckLimit;Assert-FgoTerminalThreadContextSame $c $current
 $ui2=Read-FgoEventSnapshot $Flow $CheckLimit
 if($ui2.Status -cne 'matched' -or $ui2.SceneChanging -or $ui2.Scene -cne 'TerminalSceneComponent' -or $ui2.SceneState -cne 'Idle' -or $ui2.SceneRoot -ne $fresh.Root){throw 'Thread display UI changed before input'}
 Assert-FgoWidgetUncovered $ui2 $fresh.Point;$point=Get-FgoButtonTouchPoint $fresh.Point
 $target=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$key]=$Flow.target.$key}
 $saved=@{kind='terminal-interlude-thread';before=$Before;context=$current;owner=$fresh;target=$target};Assert-FgoTerminalThreadIntent $saved
 if($Preview){return @{status='preview';saved=$saved;x=$point.X;y=$point.Y;inputSent=0}}
 & $CheckLimit;& $Record 'terminal-interlude-thread-input-attempt' $saved
 Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoTerminalInterludeThread $Flow $Expected $saved $CheckLimit $Record;return $true
}

