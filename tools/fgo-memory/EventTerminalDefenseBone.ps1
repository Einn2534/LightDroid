# Acknowledge the owned bone display after the saved first defense clear.
# Native origin fields are zero, so the quest is context, not a grant-origin claim.
function Assert-FgoTerminalDefenseBoneBaseline($Defense){
 $id=[int]$Defense.member.QuestId;$b=$Defense.before
 if($Defense.kind -cne 'required-defense' -or $id -notin @(94162500,94162501) -or $Defense.context.count -ne ($id-94162500) -or $b.QuestId -ne $id -or $b.Owner -ne $Defense.context.owner -or -not $b.Owner -or $b.Phase -ne 0 -or $b.ClearCount -ne 0 -or $b.ChallengeCount -ne 0 -or $b.Status -ne 0){throw 'Bone display has no saved canonical first-clear defense context'}
 $canonical=Get-FgoRequiredDefenseMember $Defense.context
 foreach($key in @('QuestId','SpotId','Name','QuestEntity','SpotEntity','GroupEntity','PhaseEntity','ReleaseQuest','ReleaseTime')){if($Defense.member.$key -cne $canonical.$key){throw 'Bone display has another canonical defense source'}}
 return $id
}
function Read-FgoTerminalDefenseBoneContext($Flow,$Expected,$Defense,[scriptblock]$CheckLimit={},[switch]$SingleRead){
 Assert-FgoRequiredDefenseSession $Flow $Defense;$b=$Defense.before;$id=Assert-FgoTerminalDefenseBoneBaseline $Defense
 $c=Read-FgoRequiredDefenseContext $Flow $Expected $CheckLimit -SingleRead:$SingleRead;Assert-FgoRequiredDefenseContextSame $Defense.context $c -ChangingQuestId $id
 $p=@($c.progress|Where-Object QuestId -eq $id)
 if($p.Count -ne 1 -or $p[0].Owner -ne $b.Owner -or $p[0].Phase -ne 1 -or $p[0].ClearCount -ne 1 -or $p[0].ChallengeCount -ne 1 -or $p[0].Status -ne 0 -or $c.count -ne ($Defense.context.count+1)){throw 'Bone display lacks its distinct first defense clear'}
 $inventory=$Flow.reader.ReadSilverApInventory();if($inventory.Owner -ne $b.Owner){throw 'Bone display protected inventory owner changed'}
 return @{defense=$c;inventory=$inventory}
}
function Assert-FgoTerminalDefenseBoneContextSame($Before,$After){
 Assert-FgoRequiredDefenseContextSame $Before.defense $After.defense
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone')){if($Before.inventory.$key -ne $After.inventory.$key){throw 'Bone display protected inventory changed'}}
}
function Assert-FgoTerminalDefenseBoneIntent($Saved){
 $o=$Saved.owner;$d=$Saved.defense;$id=Assert-FgoTerminalDefenseBoneBaseline $d
 if($Saved.kind -cne 'terminal-defense-bone' -or $o.Owner -ne $d.before.Owner -or -not $o.Owner -or $o.RewardType -ne 2 -or $o.ItemId -ne 6516 -or $o.Count -ne 3 -or $o.UserServantId -ne 0 -or -not $o.Entity -or $o.OwnedCount -lt 3 -or $o.Message -cne '凶骨×3 GET!'){throw 'Invalid saved defense bone display'}
 foreach($key in @('Root','ListRoot','Map','Fsm','Action','Manager','Machine','Callback','Touch','Overlay','Panel','Label','Occurrence','OuterChain','RewardChain')){if(-not $o.$key){throw 'Bone display owner is incomplete'}}
 Assert-FgoRequiredDefenseSession @{target=$Saved.target} $d;Assert-FgoTerminalItemRewardSame $o $o
 if($Saved.context.defense.owner -ne $o.Owner -or $Saved.context.defense.count -ne ($d.context.count+1) -or $Saved.context.inventory.Owner -ne $o.Owner){throw 'Saved bone context disagrees'}
 Assert-FgoRequiredDefenseContextSame $d.context $Saved.context.defense -ChangingQuestId $id
 $done=@($Saved.context.defense.progress|Where-Object QuestId -eq $id)
 if($done.Count -ne 1 -or $done[0].Owner -ne $o.Owner -or $done[0].Phase -ne 1 -or $done[0].ClearCount -ne 1 -or $done[0].ChallengeCount -ne 1 -or $done[0].Status -ne 0){throw 'Saved bone display lacks its completed defense'}
}
function Confirm-FgoTerminalDefenseBoneResultPending($Flow,$Expected,$Quest,$Before,$Defense,$Pending,[scriptblock]$CheckLimit={}){
 $id=Assert-FgoTerminalDefenseBoneBaseline $Defense
 if($Quest.QuestId -ne $id -or $Quest.Phase -ne 0 -or $Quest.Type -ne 5 -or $Quest.AfterClear -ne 1 -or $Quest.WarId -ne 9206 -or $Quest.Cost -ne 5 -or $Quest.ConsumeType -ne 1 -or $Pending.action -cne 'battle-input-attempt' -or $Pending.data.action -cne 'result-Next' -or $Pending.data.questId -ne $id -or $Pending.data.phase -ne 1 -or [string]::IsNullOrWhiteSpace($Pending.data.environment)){throw 'Saved result has no first defense identity'}
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.$key -ne $Defense.before.$key){throw 'Saved defense result baseline changed'}}
 $null=Get-FgoRequiredDefenseQuestSelection @{WarId=9206;EventId=80632;Terminal=@{InputEnabled=$true};Quests=@($Quest)} $Expected $Defense.context $Defense.member
 $previous=$null;$last=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;$c=Read-FgoTerminalDefenseBoneContext $Flow $Expected $Defense $CheckLimit;$o=$Flow.reader.ReadTerminalDefenseBoneReward();if(-not $o){return $null}
  $ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if($o.Owner -ne $Before.Owner -or $ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $o.Root){throw 'Saved result has no owned bone grant display'}
  if($previous){Assert-FgoTerminalItemRewardSame $previous $o;Assert-FgoTerminalDefenseBoneContextSame $last $c;if($previous.OwnedCount -ne $o.OwnedCount){throw 'Bone inventory changed during result proof'}};$previous=$o;$last=$c;Start-Sleep -Milliseconds 250
 }
 return @{after=@($c.defense.progress|Where-Object QuestId -eq $id)[0];questId=$id;phase=1;root=$o.Root;proof='saved-result-next-and-distinct-first-defense-clear-and-owned-bone-display-twice';inputSent=0}
}
function Complete-FgoTerminalDefenseBone($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90){
 Assert-FgoTerminalDefenseBoneIntent $Saved;Assert-FgoRequiredDefenseSession $Flow $Saved.defense;$o=$Saved.owner;$until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0;$last=$null
 do{
  & $CheckLimit;$c=Read-FgoTerminalDefenseBoneContext $Flow $Expected $Saved.defense $CheckLimit;Assert-FgoTerminalDefenseBoneContextSame $Saved.context $c
  $inv=$Flow.reader.ReadTerminalDefenseBoneInventory();if($inv.Owner -ne $o.Owner -or $inv.Entity -ne $o.Entity -or $inv.Count -ne $o.OwnedCount){throw 'Granted bone inventory changed; no retry'}
  $closed=$Flow.reader.ReadTerminalItemRewardClosed([ulong]$o.Root,[ulong]$o.ListRoot,[ulong]$o.Map,[ulong]$o.Action,[ulong]$o.Label,[ulong]$o.Manager,[ulong]$o.Machine,[ulong]$o.Callback,[ulong]$o.Touch,[ulong]$o.Overlay,[ulong]$o.Occurrence,[ulong]$o.OuterChain,[ulong]$o.RewardChain);$destination=$null
  if($closed){
   $ui=Read-FgoEventSnapshot $Flow $CheckLimit;$t=Read-FgoEventMapTerminal $Flow $CheckLimit
   if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $o.Root -or $t.Terminal.Root -ne $o.Root){throw 'Bone display returned to another terminal'}
   if($t.WarId -eq $Expected.warId -and $t.EventId -eq $Expected.eventId){$map=Read-FgoTerminalGrantReturnMap $Flow $Expected $o $CheckLimit;if($map.Root -eq $o.Root -and ($map.InputEnabled -or $map.ListInputEnabled)){$destination='expected-event-map'}}
   elseif($t.WarId -le 0 -and (Test-FgoTerminalHome $ui $t.Terminal)){$target=$Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId);Assert-FgoEventTarget $target $Expected;$null=Get-FgoEventEntrance $ui $target;$destination='owned-home-with-uncovered-expected-event-entrance'}
   elseif($t.WarId -gt 0){throw 'Bone display returned to another event'}
  }
  if($destination -and $destination -ceq $last){$stable++}elseif($destination){$stable=1}else{$stable=0};$last=$destination
  if($stable -ge 2){& $Record 'terminal-defense-bone-confirmed' @{objectId=6516;count=3;owner=$o.Owner;destination=$destination;proof='owned-bone-display-closed-unchanged-inventory-and-distinct-first-defense-return-twice';inputSent=0};return};Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Bone display closure is unconfirmed; no retry'
}
function Read-FgoTerminalDefenseBoneBattleCompletion($Flow,$Expected,$Quest,$Before,$Defense,$Pending,$ResultOwner,[scriptblock]$CheckLimit={}){
 if($Quest.QuestId -notin @(94162500,94162501) -or $Quest.QuestId -ne $Defense.member.QuestId -or $Pending.action -cne 'battle-input-attempt' -or $Pending.data.action -cne 'result-Next'){return $null}
 $ui=Read-FgoEventSnapshot $Flow $CheckLimit
 if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle'){return $null}
 $o=$Flow.reader.ReadTerminalDefenseBoneReward();if(-not $o){return $null}
 $proof=Confirm-FgoTerminalDefenseBoneResultPending $Flow $Expected $Quest $Before $Defense $Pending $CheckLimit
 if(-not $proof){return $null}
 return @{Status='completed';ScreenState='required-defense-bone-return-confirmed';BattleId=$(if($ResultOwner){$ResultOwner.BattleId}else{0});questId=$Quest.QuestId;phase=1;before=$Before;after=$proof.after;root=$proof.root;proof=$proof.proof}
}
function Invoke-FgoTerminalDefenseBone($Flow,$Expected,$Defense,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if($Defense.member.QuestId -notin @(94162500,94162501)){return $false}
 & $CheckLimit;$o=$Flow.reader.ReadTerminalDefenseBoneReward();if(-not $o){return $false};$c=Read-FgoTerminalDefenseBoneContext $Flow $Expected $Defense $CheckLimit
 # Read the context first; the final source/UI reads never retry stale input state.
 $current=Read-FgoTerminalDefenseBoneContext $Flow $Expected $Defense $CheckLimit -SingleRead;Assert-FgoTerminalDefenseBoneContextSame $c $current
 $fresh=$Flow.reader.ReadTerminalDefenseBoneReward();Assert-FgoTerminalItemRewardSame $o $fresh
 if($fresh.Owner -ne $Defense.before.Owner -or $fresh.OwnedCount -ne $o.OwnedCount){throw 'Bone inventory changed before input'}
 $ui=Read-FgoFlowSnapshot $Flow
 if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $fresh.Root -or $fresh.Point.Address -ne $fresh.Overlay -or $fresh.Point.Panel -ne $fresh.Panel){throw 'Bone display has no owned input surface'}
 Assert-FgoWidgetUncovered $ui $fresh.Point;Assert-FgoFlowInputTarget $Flow;$point=Get-FgoButtonTouchPoint $fresh.Point
 $target=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$key]=$Flow.target.$key}
 $saved=@{kind='terminal-defense-bone';defense=$Defense;context=$current;owner=$fresh;target=$target};Assert-FgoTerminalDefenseBoneIntent $saved
 if($Preview){return @{status='preview';saved=$saved;x=$point.X;y=$point.Y;inputSent=0}}
 & $CheckLimit;& $Record 'terminal-defense-bone-input-attempt' $saved;Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoTerminalDefenseBone $Flow $Expected $saved $CheckLimit $Record;return $true
}
