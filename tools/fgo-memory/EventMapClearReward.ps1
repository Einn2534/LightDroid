# Map quest-clear item popup, owned by ScrTerminalListTop rather than battle results.
. (Join-Path $PSScriptRoot 'EventMapJoinNotice.ps1')
. (Join-Path $PSScriptRoot 'EventMapServantDetail.ps1')
function Assert-FgoEventMapClearRewardSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Map clear reward disappeared before input'}
 foreach($key in @('Root','ListRoot','Map','Fsm','Action','Manager','Machine','State','Callback','CallbackTarget','Touch','Overlay','Prompt','Panel','WarId','EventId','QuestId','Kind','ServantId','TouchParent')){if($Before.$key -cne $After.$key){throw "Map clear reward changed: $key"}}
 foreach($key in @('Labels','Messages')){if(($Before.$key -join "`n") -cne ($After.$key -join "`n")){throw 'Map clear reward item labels changed'}}
}
function Assert-FgoEventMapClearRewardProgress($Before,$After){
 if(-not $Before.Owner -or -not (Test-FgoEventProgressAdvanced $Before $After)){throw 'Map clear reward needs confirmed quest progress'}
}
function Complete-FgoEventMapClearReward {
 param($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,30)][int]$Seconds=30)
 Assert-FgoEventMapRuntime $Flow;$owner=$Saved.owner;$progress=$Saved.progress
 if($Saved.kind -cne 'map-clear-reward' -or $owner.Kind -cnotin @('items','servant') -or $owner.WarId -ne $Expected.warId -or $owner.EventId -ne $Expected.eventId -or -not $owner.Action -or -not $progress.Owner -or $owner.QuestId -ne $progress.QuestId -or $progress.QuestId -ne $Saved.before.QuestId){throw 'Saved map clear reward has no original owner'}
 Assert-FgoEventMapClearRewardProgress $Saved.before $progress
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0;$scriptClass=0;$commonClass=0
 do{
  & $CheckLimit
  Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $fresh=Read-FgoEventProgress $Flow ([int]$progress.QuestId) $CheckLimit
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($fresh.$key -ne $progress.$key){throw 'Map clear reward quest progress changed during confirmation'}}
  try{
   if($owner.Kind -ceq 'servant'){
    $closed=$Flow.reader.ReadEventMapServantRewardClosed([int]$Expected.warId,[int]$Expected.eventId,[ulong]$owner.Root,[ulong]$owner.ListRoot,[ulong]$owner.Map,[ulong]$owner.Action)
    if(-not $closed -and $Saved.detailClose){
     if(-not $commonClass){$commonClass=Resolve-FgoFlowCommonUiClass $Flow}
     $closed=Test-FgoEventMapServantRewardEnd $Flow $Expected $Saved $commonClass
    }
    if(-not $closed){
     if(-not $scriptClass){$scriptClass=Get-FgoEventStoryClass $Flow}
     if(Invoke-FgoEventMapTemporaryJoinNotice $Flow $Expected $Saved $scriptClass $CheckLimit $Record){$until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)}
     else{
      if(-not $commonClass){$commonClass=Resolve-FgoFlowCommonUiClass $Flow}
      if(Invoke-FgoEventMapServantDetailReturn $Flow $Expected $Saved $commonClass $CheckLimit $Record){$until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)}
     }
    }
   }
   else{$closed=$Flow.reader.ReadEventMapClearRewardEnd([int]$Expected.warId,[int]$Expected.eventId,[ulong]$owner.Root,[ulong]$owner.ListRoot,[ulong]$owner.Map,[ulong]$owner.Action,[ulong]$owner.Manager,[ulong]$owner.Machine,[ulong]$owner.Callback,[ulong]$owner.CallbackTarget,[ulong]$owner.Touch,[ulong]$owner.Overlay,[ulong]$owner.Prompt,[ulong[]]$owner.Labels)}
  }catch{
   if($_.Exception.GetBaseException().Message -notin @('Event map quest list is not ready','Temporary join notice is not ready','Scene is changing','Flow state changed during read','Flow changed before snapshot validation')){throw}
   $closed=$false
  }
  if($closed){$stable++}else{$stable=0}
  if($stable -ge 2){& $Record 'map-clear-reward-confirmed' @{questId=$progress.QuestId;phase=$progress.Phase;rewardKind=$owner.Kind;servantId=$owner.ServantId;proof='same-owned-reward-action-closed-and-progress-stable-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Map clear reward touch did not confirm closure; no retry'
}
function Get-FgoEventMapClearRewardPlan($Flow,$Expected,$Before,$Ui,[scriptblock]$CheckLimit={}){
 if($Ui.Scene -cne 'TerminalSceneComponent' -or -not $Before.QuestId){return $null}
 $action=Get-FgoEventRewardAction $Ui
 if($action -and $action.kind -cne 'event-reward-touch'){return $null}
 $terminal=Read-FgoEventMapTerminal $Flow $CheckLimit
 if($terminal.WarId -le 0){return $null}
 if($terminal.WarId -ne $Expected.warId -or $terminal.EventId -ne $Expected.eventId){throw 'Map reward returned to another event'}
 $owner=$Flow.reader.ReadEventMapClearReward([int]$Expected.warId,[int]$Expected.eventId,[int]$Before.QuestId)
 if($owner){
  if(-not $action -or $action.kind -cne 'event-reward-touch' -or $owner.Kind -cne 'items' -or $owner.Root -ne $Ui.SceneRoot -or $owner.Panel -ne $action.button.Panel -or -not $owner.Prompt -or $owner.Prompt -ne $action.button.Address){throw 'Reward touch has no owned map item action'}
 }else{
  $owner=$Flow.reader.ReadEventMapServantReward([int]$Expected.warId,[int]$Expected.eventId,[int]$Before.QuestId)
  if(-not $owner){return $null}
  if($owner.Kind -cne 'servant' -or $owner.Root -ne $Ui.SceneRoot -or -not $owner.TouchPoint -or $owner.TouchPoint.Address -ne $owner.Overlay -or $owner.TouchPoint.Panel -ne $owner.Panel){throw 'Map servant reward has no owned touch surface'}
  $point=Get-FgoButtonTouchPoint $owner.TouchPoint
  $action=@{kind='map-servant-reward-touch';button=$owner.TouchPoint;x=$point.X;y=$point.Y}
 }
 return @{owner=$owner;action=$action}
}
function Invoke-FgoEventMapClearReward {
 param($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record)
 Assert-FgoEventMapRuntime $Flow;& $CheckLimit
 $read=Read-FgoEventMapClearRewardPlan $Flow $Expected $Before $CheckLimit;$ui=$read.ui;$plan=$read.plan
 if(-not $plan){return $false};$action=$plan.action;$owner=$plan.owner
 $progress=Read-FgoEventProgress $Flow ([int]$Before.QuestId) $CheckLimit;Assert-FgoEventMapClearRewardProgress $Before $progress
 Assert-FgoFlowInputTarget $Flow
 $read=Read-FgoEventMapClearRewardPlan $Flow $Expected $Before $CheckLimit;$freshUi=$read.ui;$freshPlan=$read.plan;$freshAction=$freshPlan.action
 if(-not $freshAction -or $freshAction.kind -cne $action.kind -or $freshAction.button.Address -ne $action.button.Address -or $freshUi.SceneRoot -ne $owner.Root -or $freshAction.button.Panel -ne $owner.Panel){throw 'Map clear reward surface changed'}
 Assert-FgoEventMapClearRewardSame $owner $freshPlan.owner
 if($freshAction.x -ne $action.x -or $freshAction.y -ne $action.y){throw 'Map clear reward touch point moved'}
 $freshProgress=Read-FgoEventProgress $Flow ([int]$Before.QuestId) $CheckLimit
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($progress.$key -ne $freshProgress.$key){throw 'Map clear reward progress changed before input'}}
 if(@($freshUi.Widgets|Where-Object {$_.PanelDepth -gt $freshAction.button.PanelDepth -and $_.Left -lt $freshAction.x -and $_.Right -gt $freshAction.x -and $_.Top -lt $freshAction.y -and $_.Bottom -gt $freshAction.y}).Count){throw 'An overlay covers the map clear reward touch surface'}
 Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 $saved=@{kind='map-clear-reward';before=$Before;progress=$progress;owner=$owner;action=$freshAction}
 & $CheckLimit;& $Record 'map-clear-reward-input-attempt' $saved
 Send-FgoFlowTap $Flow $freshAction.x $freshAction.y
 Complete-FgoEventMapClearReward $Flow $Expected $saved $CheckLimit $Record
 return $true
}
function Read-FgoEventMapClearRewardPlan($Flow,$Expected,$Before,[scriptblock]$CheckLimit={}){
 # Only read-only planning can retry. Durable intent, transport and closure
 # remain outside this catch, including unknown delivery outcomes.
 for($attempt=0;$attempt -lt 20;$attempt++){
  & $CheckLimit
  try{$ui=Read-FgoEventSnapshot $Flow $CheckLimit;$plan=Get-FgoEventMapClearRewardPlan $Flow $Expected $Before $ui $CheckLimit;return @{ui=$ui;plan=$plan}}
  catch{if($_.Exception.GetBaseException().Message -notin @('Scene is changing','Flow state changed during read','Flow changed before snapshot validation') -or $attempt -eq 19){throw};Start-Sleep -Milliseconds 250}
 }
}
