# Acknowledge the owned material display after the first Suidobashi territory clear. The grant has no
# native quest origin; the saved first clear is context, not an origin claim.
function Assert-FgoTerminalTerritoryIceBaseline($Before){
 if($Before.QuestId -ne 94162602 -or -not $Before.Owner -or $Before.Phase -ne 0 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 0 -or $Before.Status -ne 0){throw 'Territory ice has no saved unstarted baseline'}
}
function Read-FgoTerminalTerritoryIceContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={}){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;Assert-FgoTerminalTerritoryIceBaseline $Before
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632){throw 'Territory ice belongs to another event'}
 Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9206,80632)) $Expected
 $p=$Flow.reader.ReadEventProgress(94162602)
 if($p.Owner -ne $Before.Owner -or -not $p.Entity -or $p.QuestId -ne 94162602 -or $p.Phase -ne 1 -or $p.ClearCount -ne 1 -or $p.ChallengeCount -ne 1 -or $p.Status -ne 0){throw 'Territory ice needs a distinct owned first clear'}
 $previous=$Flow.reader.ReadEventProgress(94162309);$todoroki=$Flow.reader.ReadEventProgress(94162603)
 if($previous.Owner -ne $Before.Owner -or -not $previous.Entity -or $previous.QuestId -ne 94162309 -or $previous.Phase -ne 3 -or $previous.ClearCount -ne 1 -or $previous.ChallengeCount -ne 3 -or $previous.Status -ne 0 -or $todoroki.Owner -ne $Before.Owner -or -not $todoroki.Entity -or $todoroki.QuestId -ne 94162603 -or $todoroki.Phase -ne 1 -or $todoroki.ClearCount -ne 1 -or $todoroki.ChallengeCount -ne 1 -or $todoroki.Status -ne 0){throw 'Territory ice preceding clears changed'}
 $inventory=$Flow.reader.ReadSilverApInventory();$ice=$Flow.reader.ReadTerminalTerritoryIceInventory()
 if($inventory.Owner -ne $Before.Owner -or $ice.Owner -ne $Before.Owner -or -not $ice.Entity -or $ice.Count -lt 3){throw 'Territory ice inventory owner changed'}
 return @{progress=$p;previous=$previous;todoroki=$todoroki;ice=$ice;inventory=$inventory}
}
function Assert-FgoTerminalTerritoryIceContextSame($Before,$After){
 foreach($section in @('progress','previous','todoroki')){foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.$section.$key -ne $After.$section.$key){throw 'Territory ice progress changed'}}}
 foreach($key in @('Owner','Entity','Count')){if($Before.ice.$key -ne $After.ice.$key){throw 'Territory ice balance changed'}}
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone','MaxAp','CarryAp','RecoverAt')){if($Before.inventory.$key -ne $After.inventory.$key){throw 'Territory ice protected resources changed'}}
}
function Assert-FgoTerminalTerritoryIceIntent($Saved){
 Assert-FgoTerminalTerritoryIceBaseline $Saved.before;$o=$Saved.owner;$c=$Saved.context
 if($Saved.kind -cne 'terminal-territory-ice' -or $o.Owner -ne $Saved.before.Owner -or $o.RewardType -ne 2 -or $o.ItemId -ne 6535 -or $o.Count -ne 3 -or $o.UserServantId -ne 0 -or -not $o.Entity -or $o.OwnedCount -lt 3 -or $o.Message -cne '永遠結氷×3 GET!'){throw 'Invalid territory ice intent'}
 foreach($key in @('Root','ListRoot','Map','Fsm','Action','Manager','Machine','Callback','Touch','Overlay','Panel','Label','Occurrence','OuterChain','RewardChain')){if(-not $o.$key){throw 'Territory ice source incomplete'}}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if(-not $Saved.target.$key){throw 'Territory ice session incomplete'}}
 if($Saved.target.versionCode -ne 503 -or $c.progress.Owner -ne $o.Owner -or -not $c.progress.Entity -or $c.progress.QuestId -ne 94162602 -or $c.progress.Phase -ne 1 -or $c.progress.ClearCount -ne 1 -or $c.progress.ChallengeCount -ne 1 -or $c.progress.Status -ne 0 -or $c.inventory.Owner -ne $o.Owner -or $c.ice.Owner -ne $o.Owner -or $c.ice.Entity -ne $o.Entity -or $c.ice.Count -ne $o.OwnedCount){throw 'Territory ice saved context disagrees'}
 if($c.previous.QuestId -ne 94162309 -or $c.previous.Owner -ne $o.Owner -or -not $c.previous.Entity -or $c.previous.Phase -ne 3 -or $c.previous.ClearCount -ne 1 -or $c.previous.ChallengeCount -ne 3 -or $c.previous.Status -ne 0 -or $c.todoroki.QuestId -ne 94162603 -or $c.todoroki.Owner -ne $o.Owner -or -not $c.todoroki.Entity -or $c.todoroki.Phase -ne 1 -or $c.todoroki.ClearCount -ne 1 -or $c.todoroki.ChallengeCount -ne 1 -or $c.todoroki.Status -ne 0){throw 'Territory ice saved preceding clears disagree'}
 Assert-FgoTerminalItemRewardSame $o $o
}
function Complete-FgoTerminalTerritoryIce($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90){
 Assert-FgoTerminalTerritoryIceIntent $Saved;$o=$Saved.owner
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Territory ice display belongs to another session; no retry'}}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$last=$null;$stable=0
 do{
  & $CheckLimit;$c=Read-FgoTerminalTerritoryIceContext $Flow $Expected $Saved.before $CheckLimit;Assert-FgoTerminalTerritoryIceContextSame $Saved.context $c
  $inventory=$Flow.reader.ReadTerminalTerritoryIceInventory()
  if($inventory.Owner -ne $o.Owner -or $inventory.Entity -ne $o.Entity -or $inventory.Count -ne $o.OwnedCount){throw 'Granted ice inventory changed; no retry'}
  $closed=$Flow.reader.ReadTerminalItemRewardClosed([ulong]$o.Root,[ulong]$o.ListRoot,[ulong]$o.Map,[ulong]$o.Action,[ulong]$o.Label,[ulong]$o.Manager,[ulong]$o.Machine,[ulong]$o.Callback,[ulong]$o.Touch,[ulong]$o.Overlay,[ulong]$o.Occurrence,[ulong]$o.OuterChain,[ulong]$o.RewardChain)
  $destination=$null
  if($closed){
   $ui=Read-FgoEventSnapshot $Flow $CheckLimit;$t=Read-FgoEventMapTerminal $Flow $CheckLimit
   if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $o.Root -or $t.Terminal.Root -ne $o.Root){throw 'Territory ice display returned to another terminal'}
   if($t.WarId -eq $Expected.warId -and $t.EventId -eq $Expected.eventId){$map=Read-FgoTerminalGrantReturnMap $Flow $Expected $o $CheckLimit;if($map.Root -eq $o.Root -and ($map.InputEnabled -or $map.ListInputEnabled)){$destination='expected-event-map'}}
   elseif($t.WarId -le 0 -and (Test-FgoTerminalHome $ui $t.Terminal)){$target=$Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId);Assert-FgoEventTarget $target $Expected;$null=Get-FgoEventEntrance $ui $target;$destination='owned-home-with-uncovered-expected-event-entrance'}
   elseif($t.WarId -gt 0){throw 'Territory ice display returned to another event'}
  }
  if($destination -and $destination -ceq $last){$stable++}elseif($destination){$stable=1}else{$stable=0};$last=$destination
  if($stable -ge 2){& $Record 'terminal-territory-ice-confirmed' @{questId=94162602;objectId=6535;count=3;root=$o.Root;owner=$o.Owner;destination=$destination;proof='owned-territory-ice-closed-unchanged-inventory-and-event-return-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Territory ice display closure/return is unconfirmed; no retry'
}
function Invoke-FgoTerminalTerritoryIce($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if($Before.QuestId -ne 94162602){return $false}
 $o=$Flow.reader.ReadTerminalTerritoryIceReward();if(-not $o){return $false};$c=Read-FgoTerminalTerritoryIceContext $Flow $Expected $Before $CheckLimit
 # Final context/source/UI reads are raw; a stale read never retries input.
 $current=Read-FgoTerminalTerritoryIceContext $Flow $Expected $Before $CheckLimit;Assert-FgoTerminalTerritoryIceContextSame $c $current
 $fresh=$Flow.reader.ReadTerminalTerritoryIceReward();Assert-FgoTerminalItemRewardSame $o $fresh
 if($fresh.Entity -ne $current.ice.Entity -or $fresh.OwnedCount -ne $current.ice.Count -or $fresh.Owner -ne $Before.Owner -or $fresh.OwnedCount -ne $o.OwnedCount){throw 'Territory ice owner or quantity changed'}
 $ui=$Flow.reader.Read()
 if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $fresh.Root -or $fresh.Point.Address -ne $fresh.Overlay -or $fresh.Point.Panel -ne $fresh.Panel){throw 'Territory ice input surface changed'}
 Assert-FgoWidgetUncovered $ui $fresh.Point;Assert-FgoFlowInputTarget $Flow;$point=Get-FgoButtonTouchPoint $fresh.Point
 $target=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$key]=$Flow.target.$key}
 $saved=@{kind='terminal-territory-ice';before=$Before;context=$current;owner=$fresh;target=$target};Assert-FgoTerminalTerritoryIceIntent $saved
 if($Preview){return @{status='preview';saved=$saved;x=$point.X;y=$point.Y;inputSent=0}}
 & $CheckLimit;& $Record 'terminal-territory-ice-input-attempt' $saved;Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoTerminalTerritoryIce $Flow $Expected $saved $CheckLimit $Record;return $true
}
function Assert-FgoTerminalTerritoryIceJournal($State,$Settings,[string]$Name,$Data){
 if($Settings.navigationType -cne 'map' -or $Settings.expectedEvent.warId -ne 9206 -or $Settings.expectedEvent.eventId -ne 80632 -or $State.activeQuest -or $State.pending){throw 'Territory ice journal conflicts with quest input'}
 $held=if($Name -ceq 'terminal-territory-ice-input-attempt'){$Data}else{$State.terminalTerritoryIcePending};Assert-FgoTerminalTerritoryIceIntent $held
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($held.before.$key -ne $State.before.$key){throw 'Territory ice journal baseline changed'}}
 $allowed=if($Name -ceq 'terminal-territory-ice-confirmed'){'terminalTerritoryIcePending'}else{''}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $key -cne $allowed -and $null -ne $State[$key]){throw 'Another pending action prevents territory ice journal'}}
 if($Name -ceq 'terminal-territory-ice-confirmed'){
  if($Data.questId -ne 94162602 -or $Data.objectId -ne 6535 -or $Data.count -ne 3 -or $Data.owner -ne $held.owner.Owner -or $Data.root -ne $held.owner.Root -or $Data.destination -cnotin @('expected-event-map','owned-home-with-uncovered-expected-event-entrance') -or $Data.proof -cne 'owned-territory-ice-closed-unchanged-inventory-and-event-return-twice' -or $Data.inputSent -ne 0){throw 'Territory ice confirmation has no matching input'}
 }elseif($Name -cne 'terminal-territory-ice-input-attempt'){throw 'Unknown territory ice journal action'}
}
