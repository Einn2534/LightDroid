# Acknowledge the owned material display after the first Akasaka territory clear. The grant has no
# native quest origin; the saved first clear is context, not an origin claim.
function Assert-FgoTerminalTerritoryBellBaseline($Before){
 if($Before.QuestId -ne 94162600 -or -not $Before.Owner -or $Before.Phase -ne 0 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 0 -or $Before.Status -ne 0){throw 'Territory bell has no saved unstarted baseline'}
}
function Read-FgoTerminalTerritoryBellContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={}){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;Assert-FgoTerminalTerritoryBellBaseline $Before
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632){throw 'Territory bell belongs to another event'}
 Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9206,80632)) $Expected
 $p=$Flow.reader.ReadEventProgress(94162600)
 if($p.Owner -ne $Before.Owner -or -not $p.Entity -or $p.QuestId -ne 94162600 -or $p.Phase -ne 1 -or $p.ClearCount -ne 1 -or $p.ChallengeCount -ne 1 -or $p.Status -ne 0){throw 'Territory bell needs a distinct owned first clear'}
 $previous=$Flow.reader.ReadEventProgress(94162309);$todoroki=$Flow.reader.ReadEventProgress(94162603)
 if($previous.Owner -ne $Before.Owner -or -not $previous.Entity -or $previous.QuestId -ne 94162309 -or $previous.Phase -ne 3 -or $previous.ClearCount -ne 1 -or $previous.ChallengeCount -ne 3 -or $previous.Status -ne 0 -or $todoroki.Owner -ne $Before.Owner -or -not $todoroki.Entity -or $todoroki.QuestId -ne 94162603 -or $todoroki.Phase -ne 1 -or $todoroki.ClearCount -ne 1 -or $todoroki.ChallengeCount -ne 1 -or $todoroki.Status -ne 0){throw 'Territory bell preceding clears changed'}
 $inventory=$Flow.reader.ReadSilverApInventory();$bell=$Flow.reader.ReadTerminalTerritoryBellInventory()
 if($inventory.Owner -ne $Before.Owner -or $bell.Owner -ne $Before.Owner -or -not $bell.Entity -or $bell.Count -lt 3){throw 'Territory bell inventory owner changed'}
 return @{progress=$p;previous=$previous;todoroki=$todoroki;bell=$bell;inventory=$inventory}
}
function Assert-FgoTerminalTerritoryBellContextSame($Before,$After){
 foreach($section in @('progress','previous','todoroki')){foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.$section.$key -ne $After.$section.$key){throw 'Territory bell progress changed'}}}
 foreach($key in @('Owner','Entity','Count')){if($Before.bell.$key -ne $After.bell.$key){throw 'Territory bell balance changed'}}
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone','MaxAp','CarryAp','RecoverAt')){if($Before.inventory.$key -ne $After.inventory.$key){throw 'Territory bell protected resources changed'}}
}
function Assert-FgoTerminalTerritoryBellIntent($Saved){
 Assert-FgoTerminalTerritoryBellBaseline $Saved.before;$o=$Saved.owner;$c=$Saved.context
 if($Saved.kind -cne 'terminal-territory-bell' -or $o.Owner -ne $Saved.before.Owner -or $o.RewardType -ne 2 -or $o.ItemId -ne 6538 -or $o.Count -ne 3 -or $o.UserServantId -ne 0 -or -not $o.Entity -or $o.OwnedCount -lt 3 -or $o.Message -cne '閑古鈴×3 GET!'){throw 'Invalid territory bell intent'}
 foreach($key in @('Root','ListRoot','Map','Fsm','Action','Manager','Machine','Callback','Touch','Overlay','Panel','Label','Occurrence','OuterChain','RewardChain')){if(-not $o.$key){throw 'Territory bell source incomplete'}}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if(-not $Saved.target.$key){throw 'Territory bell session incomplete'}}
 if($Saved.target.versionCode -ne 503 -or $c.progress.Owner -ne $o.Owner -or -not $c.progress.Entity -or $c.progress.QuestId -ne 94162600 -or $c.progress.Phase -ne 1 -or $c.progress.ClearCount -ne 1 -or $c.progress.ChallengeCount -ne 1 -or $c.progress.Status -ne 0 -or $c.inventory.Owner -ne $o.Owner -or $c.bell.Owner -ne $o.Owner -or $c.bell.Entity -ne $o.Entity -or $c.bell.Count -ne $o.OwnedCount){throw 'Territory bell saved context disagrees'}
 if($c.previous.QuestId -ne 94162309 -or $c.previous.Owner -ne $o.Owner -or -not $c.previous.Entity -or $c.previous.Phase -ne 3 -or $c.previous.ClearCount -ne 1 -or $c.previous.ChallengeCount -ne 3 -or $c.previous.Status -ne 0 -or $c.todoroki.QuestId -ne 94162603 -or $c.todoroki.Owner -ne $o.Owner -or -not $c.todoroki.Entity -or $c.todoroki.Phase -ne 1 -or $c.todoroki.ClearCount -ne 1 -or $c.todoroki.ChallengeCount -ne 1 -or $c.todoroki.Status -ne 0){throw 'Territory bell saved preceding clears disagree'}
 Assert-FgoTerminalItemRewardSame $o $o
}
function Confirm-FgoTerminalTerritoryBellResultPending($Flow,$Expected,$Quest,$Before,$Pending,[scriptblock]$CheckLimit={}){
 Assert-FgoTerminalTerritoryBellBaseline $Before
 if($Quest.QuestId -ne 94162600 -or $Quest.WarId -ne 9206 -or $Quest.Name -cne '霊地争奪戦 赤坂' -or $Quest.Type -ne 1 -or $Quest.AfterClear -ne 1 -or $Quest.Phase -ne 0 -or $Quest.PhaseCount -ne 1 -or $Quest.Cost -ne 5 -or $Quest.ConsumeType -ne 1 -or $Quest.Flags -ne 0 -or $Pending.action -cne 'battle-input-attempt' -or $Pending.data.action -cne 'result-Next' -or $Pending.data.questId -ne 94162600 -or $Pending.data.phase -ne 1 -or [string]::IsNullOrWhiteSpace($Pending.data.environment)){throw 'Bell display has no saved canonical Akasaka result Next'}
 $last=$null;$previous=$null
 for($pass=0;$pass -lt 2;$pass++){
  $c=Read-FgoTerminalTerritoryBellContext $Flow $Expected $Before $CheckLimit;$o=$Flow.reader.ReadTerminalTerritoryBellReward();if(-not $o){return $null};$ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if($o.Owner -ne $Before.Owner -or $o.Entity -ne $c.bell.Entity -or $o.OwnedCount -ne $c.bell.Count -or $ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $o.Root){throw 'Saved Akasaka result has no owned bell display'}
  if($previous){Assert-FgoTerminalTerritoryBellContextSame $last $c;Assert-FgoTerminalItemRewardSame $previous $o;if($o.OwnedCount -ne $previous.OwnedCount){throw 'Bell quantity changed during saved result proof'}}
  $previous=$o;$last=$c;if($pass -eq 0){Start-Sleep -Milliseconds 250}
 }
 return @{after=$c.progress;questId=94162600;phase=1;root=$o.Root;proof='saved-result-next-and-akasaka-first-clear-and-owned-bell-display-twice';inputSent=0}
}
function Complete-FgoTerminalTerritoryBell($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90){
 Assert-FgoTerminalTerritoryBellIntent $Saved;$o=$Saved.owner
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Territory bell display belongs to another session; no retry'}}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$last=$null;$stable=0
 do{
  & $CheckLimit;$c=Read-FgoTerminalTerritoryBellContext $Flow $Expected $Saved.before $CheckLimit;Assert-FgoTerminalTerritoryBellContextSame $Saved.context $c
  $inventory=$Flow.reader.ReadTerminalTerritoryBellInventory()
  if($inventory.Owner -ne $o.Owner -or $inventory.Entity -ne $o.Entity -or $inventory.Count -ne $o.OwnedCount){throw 'Granted territory bell inventory changed; no retry'}
  $closed=$Flow.reader.ReadTerminalItemRewardClosed([ulong]$o.Root,[ulong]$o.ListRoot,[ulong]$o.Map,[ulong]$o.Action,[ulong]$o.Label,[ulong]$o.Manager,[ulong]$o.Machine,[ulong]$o.Callback,[ulong]$o.Touch,[ulong]$o.Overlay,[ulong]$o.Occurrence,[ulong]$o.OuterChain,[ulong]$o.RewardChain)
  $destination=$null
  if($closed){
   $ui=Read-FgoEventSnapshot $Flow $CheckLimit;$t=Read-FgoEventMapTerminal $Flow $CheckLimit
   if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $o.Root -or $t.Terminal.Root -ne $o.Root){throw 'Territory bell display returned to another terminal'}
   if($t.WarId -eq $Expected.warId -and $t.EventId -eq $Expected.eventId){$map=Read-FgoTerminalGrantReturnMap $Flow $Expected $o $CheckLimit;if($map.Root -eq $o.Root -and ($map.InputEnabled -or $map.ListInputEnabled)){$destination='expected-event-map'}}
   elseif($t.WarId -le 0 -and (Test-FgoTerminalHome $ui $t.Terminal)){$target=$Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId);Assert-FgoEventTarget $target $Expected;$null=Get-FgoEventEntrance $ui $target;$destination='owned-home-with-uncovered-expected-event-entrance'}
   elseif($t.WarId -gt 0){throw 'Territory bell display returned to another event'}
  }
  if($destination -and $destination -ceq $last){$stable++}elseif($destination){$stable=1}else{$stable=0};$last=$destination
  if($stable -ge 2){& $Record 'terminal-territory-bell-confirmed' @{questId=94162600;objectId=6538;count=3;root=$o.Root;owner=$o.Owner;destination=$destination;proof='owned-territory-bell-closed-unchanged-inventory-and-event-return-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Territory bell display closure/return is unconfirmed; no retry'
}
function Invoke-FgoTerminalTerritoryBell($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if($Before.QuestId -ne 94162600){return $false}
 $o=$Flow.reader.ReadTerminalTerritoryBellReward();if(-not $o){return $false};$c=Read-FgoTerminalTerritoryBellContext $Flow $Expected $Before $CheckLimit
 # Final context/source/UI reads are raw; a stale read never retries input.
 $current=Read-FgoTerminalTerritoryBellContext $Flow $Expected $Before $CheckLimit;Assert-FgoTerminalTerritoryBellContextSame $c $current
 $fresh=$Flow.reader.ReadTerminalTerritoryBellReward();Assert-FgoTerminalItemRewardSame $o $fresh
 if($fresh.Entity -ne $current.bell.Entity -or $fresh.OwnedCount -ne $current.bell.Count -or $fresh.Owner -ne $Before.Owner -or $fresh.OwnedCount -ne $o.OwnedCount){throw 'Territory bell owner or quantity changed'}
 $ui=$Flow.reader.Read()
 if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $fresh.Root -or $fresh.Point.Address -ne $fresh.Overlay -or $fresh.Point.Panel -ne $fresh.Panel){throw 'Territory bell input surface changed'}
 Assert-FgoWidgetUncovered $ui $fresh.Point;Assert-FgoFlowInputTarget $Flow;$point=Get-FgoButtonTouchPoint $fresh.Point
 $target=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$key]=$Flow.target.$key}
 $saved=@{kind='terminal-territory-bell';before=$Before;context=$current;owner=$fresh;target=$target};Assert-FgoTerminalTerritoryBellIntent $saved
 if($Preview){return @{status='preview';saved=$saved;x=$point.X;y=$point.Y;inputSent=0}}
 & $CheckLimit;& $Record 'terminal-territory-bell-input-attempt' $saved;Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoTerminalTerritoryBell $Flow $Expected $saved $CheckLimit $Record;return $true
}
function Assert-FgoTerminalTerritoryBellJournal($State,$Settings,[string]$Name,$Data){
 if($Settings.navigationType -cne 'map' -or $Settings.expectedEvent.warId -ne 9206 -or $Settings.expectedEvent.eventId -ne 80632 -or $State.activeQuest -or $State.pending){throw 'Territory bell journal conflicts with quest input'}
 $held=if($Name -ceq 'terminal-territory-bell-input-attempt'){$Data}else{$State.terminalTerritoryBellPending};Assert-FgoTerminalTerritoryBellIntent $held
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($held.before.$key -ne $State.before.$key){throw 'Territory bell journal baseline changed'}}
 $allowed=if($Name -ceq 'terminal-territory-bell-confirmed'){'terminalTerritoryBellPending'}else{''}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $key -cne $allowed -and $null -ne $State[$key]){throw 'Another pending action prevents territory bell journal'}}
 if($Name -ceq 'terminal-territory-bell-confirmed'){
  if($Data.questId -ne 94162600 -or $Data.objectId -ne 6538 -or $Data.count -ne 3 -or $Data.owner -ne $held.owner.Owner -or $Data.root -ne $held.owner.Root -or $Data.destination -cnotin @('expected-event-map','owned-home-with-uncovered-expected-event-entrance') -or $Data.proof -cne 'owned-territory-bell-closed-unchanged-inventory-and-event-return-twice' -or $Data.inputSent -ne 0){throw 'Territory bell confirmation has no matching input'}
 }elseif($Name -cne 'terminal-territory-bell-input-attempt'){throw 'Unknown territory bell journal action'}
}
