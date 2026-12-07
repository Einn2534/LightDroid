# An update may return an unstarted main quest to its map instead of its list.
# Confirm the same playable main and unchanged user progress before replanning.
function Assert-FgoMapUnstartedMainState($State,$Expected){
 $q=$State.activeQuest;$b=$State.before
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $State.warId -ne 9206 -or $State.pending -or $State.missionRouteContext -or $State.battleCompleted -or $State.battleEnded -or
  $q.WarId -ne 9206 -or $q.Type -ne 1 -or $q.AfterClear -ne 1 -or $q.TouchType -ne 1 -or $q.DisplayType -ne 1 -or ($q.Flags -band 16396) -ne 0 -or $q.Phase -lt 0 -or $q.Phase -ge $q.PhaseCount -or $q.Cost -lt 0 -or $q.ConsumeType -notin @(0,1) -or $q.RepeatProgress -or
  -not $b.Owner -or $b.QuestId -ne $q.QuestId -or $b.Phase -ne $q.Phase -or $b.Status -ne 0 -or $b.ClearCount -ne 0 -or $b.ChallengeCount -ne $q.Phase){throw 'No unstarted map main quest to reconcile'}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $null -ne $State[$key]){throw 'Another pending action prevents map main reconciliation'}}
}
function Assert-FgoMapUnstartedMainProgress($Before,$After){
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Before.$key -ne $After.$key){throw 'Map main may have started; no replanning'}}
}
function Assert-FgoMapUnstartedMainProof($State,$Expected,$Proof){
 Assert-FgoMapUnstartedMainState $State $Expected
 if($Proof.proof -cne 'owned-map-same-playable-main-and-unchanged-unstarted-progress-twice' -or $Proof.inputSent -ne 0 -or $Proof.target.versionCode -ne 503 -or $Proof.questId -ne $State.activeQuest.QuestId -or $Proof.phase -ne $State.activeQuest.Phase -or -not $Proof.root -or -not $Proof.map -or -not $Proof.listRoot){throw 'Invalid unstarted map main proof'}
 Assert-FgoMapUnstartedMainProgress $State.before $Proof.progress
 foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost')){if($State.activeQuest.$key -cne $Proof.quest.$key){throw "Unstarted map main changed: $key"}}
 if(-not $Proof.quest.Row.Info -or -not $Proof.quest.Row.Entity){throw 'Missing current main quest source'}
}
function Confirm-FgoMapUnstartedMain($Context,$Expected,$State,[ulong]$ScriptClass,[scriptblock]$CheckLimit={}){
 Assert-FgoEventMapRuntime $Context;Assert-FgoMapUnstartedMainState $State $Expected;$last=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoEventTarget ($Context.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $map=Read-FgoEventMap $Context $Expected.warId $CheckLimit
  if($map.WarId -ne $Expected.warId -or $map.EventId -ne $Expected.eventId -or -not $map.InputEnabled -or $map.ListInputEnabled){throw 'Unstarted main is not on its owned map'}
  $selection=Get-FgoEventMapSelection $map
  if(-not $selection -or $selection.locked){throw 'Unstarted main has no playable map selection'}
  foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost')){if($State.activeQuest.$key -cne $selection.quest.$key){throw "Unstarted map selection changed: $key"}}
  $ui=Read-FgoEventSnapshot $Context $CheckLimit;$story=Read-FgoEventStory $Context $ScriptClass $CheckLimit
  if($ui.Status -cne 'matched' -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneChanging -or $ui.SceneRoot -ne $map.Root -or $story.Active -or -not $story.Manager -or $story.SceneRoot -ne $map.Root -or
   @($ui.Widgets|Where-Object {$_.CenterVisible -and $_.PanelDepth -gt 32}).Count -or (Test-FgoEventRecoveryDecision $ui)){throw 'Unstarted map main is covered or its story is active'}
  $progress=Read-FgoEventProgress $Context $selection.quest.QuestId $CheckLimit;Assert-FgoMapUnstartedMainProgress $State.before $progress
  if($last){
   Assert-FgoEventMapSelectionSame $map $selection $last.map $last.selection
   if($last.storyManager -ne $story.Manager -or $last.progress.Entity -ne $progress.Entity){throw 'Unstarted map main changed during confirmation'}
  }
  $last=@{map=$map;selection=$selection;storyManager=$story.Manager;progress=$progress};Start-Sleep -Milliseconds 250
 }
 $target=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$key]=$Context.target.$key}
 $proof=@{proof='owned-map-same-playable-main-and-unchanged-unstarted-progress-twice';inputSent=0;target=$target;questId=$selection.quest.QuestId;phase=$selection.quest.Phase;root=$map.Root;listRoot=$map.ListRoot;map=$map.Map;quest=$selection.quest;progress=$progress}
 Assert-FgoMapUnstartedMainProof $State $Expected $proof;return $proof
}
