# Acknowledge an already-granted stone display. Its native origin is gone;
# only the verified 307 completion and current owned grant are asserted.
function Read-FgoTerminalSeventhStoneContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={}){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Before.QuestId -ne 94162307 -or -not $Before.Owner -or $Before.Phase -ne 1 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 1 -or $Before.Status -ne 0){throw 'SeventhStone display has no verified 307 first-clear context'}
 $p=Read-FgoEventProgress $Flow 94162307 $CheckLimit;$m=Read-FgoEventMissionProgressReady $Flow $Expected 80632006 $CheckLimit
 if($p.Owner -ne $Before.Owner -or $p.QuestId -ne 94162307 -or $p.Phase -ne 2 -or $p.ClearCount -ne 1 -or $p.ChallengeCount -ne 2 -or $p.Status -ne 0 -or $m.Owner -ne $Before.Owner -or $m.Id -ne 80632006 -or $m.EventId -ne 80632 -or $m.Status -ne 5 -or -not $m.Entity){throw 'SeventhStone display completion or received mission changed'}
 $inventory=$Flow.reader.ReadSilverApInventory();if($inventory.Owner -ne $Before.Owner -or $inventory.Stone -lt 1){throw 'Stone display has no owned granted balance'}
 return @{progress=$p;mission=$m;inventory=$inventory}
}
function Assert-FgoTerminalSeventhStoneContextSame($Before,$After){
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status','Entity')){if($Before.progress.$key -ne $After.progress.$key){throw 'SeventhStone display quest context changed'}}
 foreach($key in @('Id','EventId','Owner','Entity','Status')){if($Before.mission.$key -ne $After.mission.$key){throw 'SeventhStone display mission context changed'}}
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone')){if($Before.inventory.$key -ne $After.inventory.$key){throw 'Stone display protected inventory changed'}}
}
function Assert-FgoTerminalSeventhStoneIntent($Saved){
 $o=$Saved.owner
 if($Saved.kind -cne 'terminal-seventh-stone' -or $Saved.target.versionCode -ne 503 -or $Saved.before.QuestId -ne 94162307 -or -not $Saved.before.Owner -or $Saved.before.Phase -ne 1 -or $Saved.before.ClearCount -ne 0 -or $Saved.before.ChallengeCount -ne 1 -or $Saved.before.Status -ne 0 -or $o.RewardType -ne 2 -or $o.ItemId -ne 2 -or $o.Count -ne 1 -or $o.UserServantId -ne 0 -or -not $o.Entity -or $o.Owner -ne $Saved.before.Owner -or $o.OwnedCount -lt 1 -or $o.Message -cne '聖晶石×1 GET!' -or -not $o.Action){throw 'Invalid saved seventh-act stone display'}
 foreach($key in @('Root','ListRoot','Map','Fsm','Action','Manager','Machine','Callback','Touch','Overlay','Panel','Label','Occurrence','OuterChain','RewardChain')){if(-not $o.$key){throw 'Missing saved stone display owner'}}
 Assert-FgoTerminalItemRewardSame $o $o
 if($Saved.context.inventory.Owner -ne $o.Owner -or $Saved.context.inventory.Stone -ne $o.OwnedCount){throw 'Saved stone balance disagrees'}
 if($Saved.context.progress.Owner -ne $o.Owner -or $Saved.context.progress.QuestId -ne 94162307 -or $Saved.context.progress.Phase -ne 2 -or $Saved.context.progress.ClearCount -ne 1 -or $Saved.context.progress.ChallengeCount -ne 2 -or $Saved.context.progress.Status -ne 0 -or $Saved.context.mission.Owner -ne $o.Owner -or $Saved.context.mission.Id -ne 80632006 -or $Saved.context.mission.EventId -ne 80632 -or $Saved.context.mission.Status -ne 5){throw 'Saved stone display context disagrees'}
}
function Complete-FgoTerminalSeventhStone($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90){
 Assert-FgoTerminalSeventhStoneIntent $Saved;$o=$Saved.owner
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'SeventhStone display belongs to another session; no retry'}}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$last=$null;$stable=0
 do{
  & $CheckLimit;$c=Read-FgoTerminalSeventhStoneContext $Flow $Expected $Saved.before $CheckLimit;Assert-FgoTerminalSeventhStoneContextSame $Saved.context $c
  $inventory=$Flow.reader.ReadSilverApInventory()
  if($inventory.Owner -ne $o.Owner -or $inventory.Stone -ne $o.OwnedCount){throw 'Granted stone inventory changed; no retry'}
  $closed=$Flow.reader.ReadTerminalItemRewardClosed([ulong]$o.Root,[ulong]$o.ListRoot,[ulong]$o.Map,[ulong]$o.Action,[ulong]$o.Label,[ulong]$o.Manager,[ulong]$o.Machine,[ulong]$o.Callback,[ulong]$o.Touch,[ulong]$o.Overlay,[ulong]$o.Occurrence,[ulong]$o.OuterChain,[ulong]$o.RewardChain)
  $destination=$null
  if($closed){
   $ui=Read-FgoEventSnapshot $Flow $CheckLimit;$t=Read-FgoEventMapTerminal $Flow $CheckLimit
   if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $o.Root -or $t.Terminal.Root -ne $o.Root){throw 'SeventhStone display returned to another terminal'}
   if($t.WarId -eq $Expected.warId -and $t.EventId -eq $Expected.eventId){$map=Read-FgoTerminalGrantReturnMap $Flow $Expected $o $CheckLimit;if($map.Root -eq $o.Root -and ($map.InputEnabled -or $map.ListInputEnabled)){$destination='expected-event-map'}}
   elseif($t.WarId -le 0 -and (Test-FgoTerminalHome $ui $t.Terminal)){$target=$Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId);Assert-FgoEventTarget $target $Expected;$null=Get-FgoEventEntrance $ui $target;$destination='owned-home-with-uncovered-expected-event-entrance'}
   elseif($t.WarId -gt 0){throw 'SeventhStone display returned to another event'}
  }
  if($destination -and $destination -ceq $last){$stable++}elseif($destination){$stable=1}else{$stable=0};$last=$destination
  if($stable -ge 2){& $Record 'terminal-seventh-stone-confirmed' @{objectId=2;count=1;owner=$o.Owner;destination=$destination;proof='owned-stone-display-closed-unchanged-inventory-and-completed-seventh-act-return-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'SeventhStone display closure/return is unconfirmed; no retry'
}
function Invoke-FgoTerminalSeventhStone($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if($Before.QuestId -ne 94162307){return $false}
 & $CheckLimit;$o=$Flow.reader.ReadTerminalSeventhStoneReward();if(-not $o){return $false}
 $c=Read-FgoTerminalSeventhStoneContext $Flow $Expected $Before $CheckLimit
 if($o.Owner -ne $Before.Owner){throw 'SeventhStone display belongs to another user'}
 $ui=Read-FgoEventSnapshot $Flow $CheckLimit
 if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $o.Root -or $o.Point.Address -ne $o.Overlay -or $o.Point.Panel -ne $o.Panel){throw 'SeventhStone display has no owned input surface'}
 Assert-FgoWidgetUncovered $ui $o.Point;Assert-FgoFlowInputTarget $Flow
 $fresh=$Flow.reader.ReadTerminalSeventhStoneReward();Assert-FgoTerminalItemRewardSame $o $fresh
 if($o.OwnedCount -ne $fresh.OwnedCount){throw 'SeventhStone inventory changed before input'}
 $current=Read-FgoTerminalSeventhStoneContext $Flow $Expected $Before $CheckLimit;Assert-FgoTerminalSeventhStoneContextSame $c $current
 $ui2=Read-FgoEventSnapshot $Flow $CheckLimit
 if($ui2.Status -cne 'matched' -or $ui2.SceneChanging -or $ui2.Scene -cne 'TerminalSceneComponent' -or $ui2.SceneState -cne 'Idle' -or $ui2.SceneRoot -ne $fresh.Root){throw 'SeventhStone display UI changed before input'}
 Assert-FgoWidgetUncovered $ui2 $fresh.Point;$point=Get-FgoButtonTouchPoint $fresh.Point
 $target=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$key]=$Flow.target.$key}
 $saved=@{kind='terminal-seventh-stone';before=$Before;context=$current;owner=$fresh;target=$target};Assert-FgoTerminalSeventhStoneIntent $saved
 if($Preview){return @{status='preview';saved=$saved;x=$point.X;y=$point.Y;inputSent=0}}
 & $CheckLimit;Assert-FgoFlowInputTarget $Flow;& $CheckLimit;& $Record 'terminal-seventh-stone-input-attempt' $saved
 Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoTerminalSeventhStone $Flow $Expected $saved $CheckLimit $Record;return $true
}


