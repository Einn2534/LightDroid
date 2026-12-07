. (Join-Path $PSScriptRoot 'EventDefenseInterludeContext.ps1')
# The native grant origin is zero. The completed interlude is context only.
function Read-FgoTerminalFeatherContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[switch]$SingleRead){return Read-FgoCompletedDefenseInterludeContext $Flow $Expected $Before $CheckLimit -SingleRead:$SingleRead}
function Assert-FgoTerminalFeatherCompletion($Context,$Owner){Assert-FgoCompletedDefenseInterludeProgress $Context $Owner}
function Assert-FgoTerminalFeatherContextSame($Before,$After){Assert-FgoCompletedDefenseInterludeContextSame $Before $After}
function Assert-FgoTerminalFeatherIntent($Saved){
 $o=$Saved.owner;$b=$Saved.before
 if($Saved.kind -cne 'terminal-interlude-feather' -or $Saved.target.versionCode -ne 503 -or $b.QuestId -ne 94162404 -or -not $b.Owner -or $b.Phase -ne 1 -or $b.ClearCount -ne 0 -or $b.ChallengeCount -ne 1 -or $b.Status -ne 0 -or $o.Owner -ne $b.Owner -or $o.RewardType -ne 2 -or $o.ItemId -ne 6501 -or $o.Count -ne 2 -or $o.UserServantId -ne 0 -or -not $o.Entity -or $o.OwnedCount -lt 2 -or $o.Message -cne '鳳凰の羽根×2 GET!'){throw 'Invalid saved feather display'}
 foreach($key in @('Root','ListRoot','Map','Fsm','Action','Manager','Machine','Callback','Touch','Overlay','Panel','Label','Occurrence','OuterChain','RewardChain')){if(-not $o.$key){throw 'Feather display owner is incomplete'}}
 Assert-FgoTerminalItemRewardSame $o $o;Assert-FgoTerminalFeatherCompletion $Saved.context $b.Owner
}
function Complete-FgoTerminalInterludeFeather($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90){
 Assert-FgoTerminalFeatherIntent $Saved;$o=$Saved.owner
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Feather display belongs to another session; no retry'}}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0;$last=$null
 do{
  & $CheckLimit;Assert-FgoTerminalFeatherContextSame $Saved.context (Read-FgoTerminalFeatherContext $Flow $Expected $Saved.before $CheckLimit)
  $inv=$Flow.reader.ReadTerminalInterludeFeatherInventory();if($inv.Owner -ne $o.Owner -or $inv.Entity -ne $o.Entity -or $inv.Count -ne $o.OwnedCount){throw 'Granted feather inventory changed; no retry'}
  $closed=$Flow.reader.ReadTerminalItemRewardClosed([ulong]$o.Root,[ulong]$o.ListRoot,[ulong]$o.Map,[ulong]$o.Action,[ulong]$o.Label,[ulong]$o.Manager,[ulong]$o.Machine,[ulong]$o.Callback,[ulong]$o.Touch,[ulong]$o.Overlay,[ulong]$o.Occurrence,[ulong]$o.OuterChain,[ulong]$o.RewardChain);$destination=$null
  if($closed){
   $ui=Read-FgoEventSnapshot $Flow $CheckLimit;$t=Read-FgoEventMapTerminal $Flow $CheckLimit
   if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $o.Root -or $t.Terminal.Root -ne $o.Root){throw 'Feather display returned to another terminal'}
   if($t.WarId -eq $Expected.warId -and $t.EventId -eq $Expected.eventId){$m=Read-FgoTerminalGrantReturnMap $Flow $Expected $o $CheckLimit;if($m.Root -eq $o.Root -and ($m.InputEnabled -or $m.ListInputEnabled)){$destination='expected-event-map'}}
   elseif($t.WarId -le 0 -and (Test-FgoTerminalHome $ui $t.Terminal)){$target=$Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId);Assert-FgoEventTarget $target $Expected;$null=Get-FgoEventEntrance $ui $target;$destination='owned-home-with-uncovered-expected-event-entrance'}
   elseif($t.WarId -gt 0){throw 'Feather display returned to another event'}
  }
  if($destination -and $destination -ceq $last){$stable++}elseif($destination){$stable=1}else{$stable=0};$last=$destination
  if($stable -ge 2){& $Record 'terminal-interlude-feather-confirmed' @{objectId=6501;count=2;owner=$o.Owner;destination=$destination;proof='owned-feather-display-closed-unchanged-inventory-and-completed-interlude-and-defense-return-twice';inputSent=0};return};Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Feather display closure is unconfirmed; no retry'
}
function Invoke-FgoTerminalInterludeFeather($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if($Before.QuestId -ne 94162404){return $false}
 & $CheckLimit;$o=$Flow.reader.ReadTerminalInterludeFeatherReward();if(-not $o){return $false};$c=Read-FgoTerminalFeatherContext $Flow $Expected $Before $CheckLimit
 $current=Read-FgoTerminalFeatherContext $Flow $Expected $Before $CheckLimit -SingleRead;Assert-FgoTerminalFeatherContextSame $c $current
 $fresh=$Flow.reader.ReadTerminalInterludeFeatherReward();Assert-FgoTerminalItemRewardSame $o $fresh
 if($fresh.Owner -ne $Before.Owner -or $fresh.OwnedCount -ne $o.OwnedCount){throw 'Feather inventory changed before input'}
 $ui=Read-FgoFlowSnapshot $Flow
 if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $fresh.Root -or $fresh.Point.Address -ne $fresh.Overlay -or $fresh.Point.Panel -ne $fresh.Panel){throw 'Feather display has no owned input surface'}
 Assert-FgoWidgetUncovered $ui $fresh.Point;Assert-FgoFlowInputTarget $Flow;$point=Get-FgoButtonTouchPoint $fresh.Point
 $target=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$key]=$Flow.target.$key}
 $saved=@{kind='terminal-interlude-feather';before=$Before;context=$current;owner=$fresh;target=$target};Assert-FgoTerminalFeatherIntent $saved
 if($Preview){return @{status='preview';saved=$saved;x=$point.X;y=$point.Y;inputSent=0}}
 & $CheckLimit;& $Record 'terminal-interlude-feather-input-attempt' $saved;Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoTerminalInterludeFeather $Flow $Expected $saved $CheckLimit $Record;return $true
}

