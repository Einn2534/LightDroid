# A received mission can show its own servant-material acquisition effect.
function Assert-FgoMissionServantRewardSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Mission servant effect disappeared before input'}
 foreach($key in @('Root','Manager','Mission','Action','Fsm','Machine','State','Callback','Closure','Continuation','ContinuationOwner','GiftArray','Gift','Grant','GrantId','Owner','Touch','Overlay','Panel','TouchParent','EventId','MissionId','ServantId')){if($Before.$key -ne $After.$key){throw "Mission servant effect changed: $key"}}
 if([Math]::Abs($Before.Point.X-$After.Point.X) -gt 0.5 -or [Math]::Abs($Before.Point.Y-$After.Point.Y) -gt 0.5){throw 'Mission servant effect touch moved'}
}
function Invoke-FgoMissionServantReward {
 param($Context,$Expected,$Mission,[ulong]$Owner,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview,[ValidateRange(1,60)][int]$Seconds=30)
 Assert-FgoEventMapRuntime $Context
 if($Context.target.versionCode -ne 503 -or $Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Mission.Id -ne 80632091){throw 'Unsupported mission servant effect profile'}
 $common=Resolve-FgoFlowCommonUiClass $Context
 if($Pending){
  if($Pending.kind -cne 'mission-servant-effect' -or $Pending.owner.MissionId -ne $Mission.Id -or $Pending.owner.EventId -ne $Expected.eventId -or $Pending.owner.Owner -ne $Owner -or $Pending.owner.Root -ne $Mission.Root -or $Pending.owner.Manager -ne $Mission.Manager -or -not $Pending.owner.Action){throw 'Saved mission effect has no matching claim'}
  foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Pending.target.$key -cne [string]$Context.target.$key){throw 'Mission effect belongs to another game session; no retry'}}
  $saved=$Pending
 }else{
  & $CheckLimit;$effect=$Context.reader.ReadEventMissionServantReward([int]$Expected.warId,[int]$Expected.eventId,[int]$Mission.Id,$common)
  if(-not $effect -or $effect.Owner -ne $Owner -or $effect.Root -ne $Mission.Root -or $effect.Manager -ne $Mission.Manager){throw 'Mission effect has no matching saved claim'}
  $ui=Read-FgoFlowSnapshot $Context
  if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'EventRewardRootComponent' -or $ui.SceneState -cne 'ShowEffect' -or $ui.SceneRoot -ne $effect.Root){throw 'Mission effect scene changed'}
  Assert-FgoWidgetUncovered $ui $effect.Point;Assert-FgoFlowInputTarget $Context
  $fresh=$Context.reader.ReadEventMissionServantReward([int]$Expected.warId,[int]$Expected.eventId,[int]$Mission.Id,$common);Assert-FgoMissionServantRewardSame $effect $fresh
  $ui2=Read-FgoFlowSnapshot $Context
  if($ui2.Status -cne 'matched' -or $ui2.SceneChanging -or $ui2.Scene -cne 'EventRewardRootComponent' -or $ui2.SceneState -cne 'ShowEffect' -or $ui2.SceneRoot -ne $effect.Root){throw 'Mission effect scene changed before input'}
  Assert-FgoWidgetUncovered $ui2 $fresh.Point;$point=Get-FgoButtonTouchPoint $fresh.Point
  if($Preview){return @{status='preview';owner=$fresh;x=$point.X;y=$point.Y;inputSent=0}}
  $identity=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$identity[$key]=$Context.target.$key}
  $saved=@{kind='mission-servant-effect';owner=$fresh;target=$identity}
  & $CheckLimit;& $Record 'mission-effect-input-attempt' $saved
  Send-FgoFlowTap $Context $point.X $point.Y
 }
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0
 do{
  & $CheckLimit;Assert-FgoMissionReceived (Read-FgoEventMissionProgressReady $Context $Expected $Mission.Id $CheckLimit) $Expected $Mission.Id $Owner
  $o=$saved.owner
  if($Context.reader.ReadEventMissionServantRewardClosed([int]$Expected.warId,[int]$Expected.eventId,[int]$Mission.Id,[ulong]$o.Root,[ulong]$o.Manager,[ulong]$o.Action,$common)){$stable++}else{$stable=0}
  if($stable -ge 2){& $Record 'mission-effect-closed' @{missionId=$Mission.Id;proof='received-user-and-owned-mission-effect-detached-and-idle-list-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Mission effect closure is unconfirmed; no retry'
}
