# A map event can return directly from a scripted battle to its owned story.
# This optional completion rule does not change list-event result handling.
function Test-FgoEventMapQuestStartProgress($Quest,$Before){
 if($Quest.RepeatProgress){try{Assert-FgoEventRepeatProgress $Quest $Before $Quest.RepeatProgress;return $true}catch{return $false}}
 return $Before.Phase -eq $Quest.Phase
}
function Test-FgoEventMapQuestCompletionProgress($Quest,$Before,$After){
 if(-not (Test-FgoEventMapQuestStartProgress $Quest $Before) -or -not (Test-FgoEventProgressAdvanced $Before $After) -or $After.Phase -ne ($Quest.Phase+1)){return $false}
 if($Quest.RepeatProgress -and ($After.ClearCount -ne ($Before.ClearCount+1) -or $After.ChallengeCount -lt $Before.ChallengeCount)){return $false}
 return $true
}
function Confirm-FgoEventMapResultPending {
 param($Flow,$Expected,$Quest,$Before,$Pending,[scriptblock]$CheckLimit={})
 Assert-FgoEventMapRuntime $Flow
 $intent=$Pending.data
 if($Pending.action -cne 'battle-input-attempt' -or $intent.action -cne 'result-Next' -or $intent.questId -ne $Quest.QuestId -or $intent.phase -ne ($Quest.Phase+1) -or
  [string]::IsNullOrWhiteSpace($intent.environment) -or $Quest.WarId -ne $Expected.warId -or $Before.QuestId -ne $Quest.QuestId -or -not (Test-FgoEventMapQuestStartProgress $Quest $Before) -or -not $Before.Owner){throw 'Pending map result does not match the saved quest'}
 $previous=$null;$root=0
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit
  Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or -not $ui.SceneRoot){throw 'Pending map result has not reached its stable terminal; no retry'}
  $terminal=Read-FgoEventMapTerminal $Flow $CheckLimit
  if($terminal.WarId -ne $Expected.warId -or $terminal.EventId -ne $Expected.eventId -or $terminal.Terminal.Root -ne $ui.SceneRoot){throw 'Pending result returned to a foreign event terminal'}
  $after=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
  if(-not (Test-FgoEventMapQuestCompletionProgress $Quest $Before $after) -or $after.ChallengeCount -le $Before.ChallengeCount){throw 'Pending map result has no exact completed phase proof'}
  if($previous){
   if($root -ne $ui.SceneRoot){throw 'Map return root changed during reconciliation'}
   foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($after.$key -ne $previous.$key){throw 'Map result progress changed during reconciliation'}}
  }
  $previous=$after;$root=$ui.SceneRoot
  if($pass -eq 0){Start-Sleep -Milliseconds 250}
 }
 return @{after=$after;questId=$Quest.QuestId;phase=($Quest.Phase+1);root=$root;proof='pending-result-next-and-owned-map-return-with-progress-twice';inputSent=0}
}
function Get-FgoEventMapBattleReturnProof($Quest,$Identity,$Before,$After,$Ui,$Story,$Terminal,$Reward,$ExpectedEvent){
 if(-not $Identity -or $Identity.QuestId -ne $Quest.QuestId -or $Identity.Phase -ne ($Quest.Phase+1) -or -not $Identity.Root -or -not $Identity.Setup -or
  $Quest.WarId -ne $ExpectedEvent.warId -or $Before.QuestId -ne $Quest.QuestId -or -not (Test-FgoEventMapQuestStartProgress $Quest $Before)){return $null}
 if($Ui.Status -cne 'matched' -or $Ui.SceneChanging -or -not $Ui.SceneRoot -or $Ui.Scene -ceq 'BattleRootComponent' -or
  -not (Test-FgoEventMapQuestCompletionProgress $Quest $Before $After) -or $After.ChallengeCount -lt $Before.ChallengeCount){return $null}
 if($Ui.Scene -ceq 'TerminalSceneComponent'){
  if($Ui.SceneState -cne 'Idle' -or -not $Terminal -or $Terminal.Terminal.Root -ne $Ui.SceneRoot -or $Terminal.WarId -ne $Quest.WarId -or $Terminal.EventId -ne $ExpectedEvent.eventId){return $null}
  return 'map-owned-terminal-and-quest-progress'
 }
 if($Ui.Scene -ceq 'EventRewardRootComponent'){
  if($Reward -and $Reward.Root -eq $Ui.SceneRoot -and $Reward.EventId -eq $ExpectedEvent.eventId){return 'map-owned-event-reward-and-quest-progress'}
  return $null
 }
 if($Story.Active -and $Story.Manager -and $Story.Callback -and $Story.SceneRoot -eq $Ui.SceneRoot -and $Story.QuestId -eq $Quest.QuestId -and $Story.Phase -eq ($Quest.Phase+1)){
  return 'map-owned-story-and-quest-progress'
 }
 return $null
}
function Read-FgoEventMapBattleCompletion {
 param($Flow,$Quest,$Identity,$Before,$BattleContext,$ResultOwner,$ExpectedEvent,[scriptblock]$CheckLimit)
 & $CheckLimit
 foreach($key in @('deviceId','hostPid','guestPid','guestStartTicks')){if($BattleContext.target.$key -ne $Flow.target.$key){throw 'Map battle completion belongs to another game process'}}
 Assert-FgoAutomationProcess $BattleContext
 $proof=$null;$previousRoot=$null;$previousProgress=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;$ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if($ui.SceneChanging -or $ui.Scene -ceq 'BattleRootComponent'){return $null}
  $after=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
  if(-not (Test-FgoEventProgressAdvanced $Before $after)){return $null}
  Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($ExpectedEvent.warId,$ExpectedEvent.eventId)) $ExpectedEvent
  $terminal=$null;$story=$null;$reward=$null
  if($ui.Scene -ceq 'TerminalSceneComponent'){$terminal=Read-FgoEventMapTerminal $Flow $CheckLimit}
  elseif($ui.Scene -ceq 'EventRewardRootComponent'){$reward=$Flow.reader.ReadEventRewardPanel([int]$Quest.WarId)}
  else{$story=Read-FgoEventStory $Flow (Get-FgoEventStoryClass $Flow) $CheckLimit}
  $current=Get-FgoEventMapBattleReturnProof $Quest $Identity $Before $after $ui $story $terminal $reward $ExpectedEvent
  if(-not $current){return $null}
  if($pass -eq 1){
   if($current -cne $proof -or $ui.SceneRoot -ne $previousRoot){return $null}
   foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($after.$key -ne $previousProgress.$key){return $null}}
  }
  $proof=$current;$previousRoot=$ui.SceneRoot;$previousProgress=$after
 }
 & $CheckLimit
 return @{Status='completed';ScreenState='map-quest-progress-confirmed';BattleId=$(if($ResultOwner){$ResultOwner.BattleId}else{0});questId=$Quest.QuestId;phase=($Quest.Phase+1);
  before=$Before;after=$after;scene=$ui.Scene;root=$ui.SceneRoot;battleRoot=$Identity.Root;battleData=$Identity.Setup;proof=$proof;resultWindowObserved=[bool]$ResultOwner}
}
