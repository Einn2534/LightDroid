# Replan an interrupted main only after proving that no attempt started.
function Assert-FgoPointMapUnstartedState($State,$Settings){
 $q=$State.activeQuest;$b=$State.before
 if(-not $Settings.pointMapNavigation -or $Settings.navigationType -cne 'list' -or $Settings.expectedEvent.warId -ne 9208 -or $Settings.expectedEvent.eventId -ne 80639 -or $State.warId -ne 9208 -or $State.activeQuestKind -cne 'main' -or
  $State.pending -or $State.battleCompleted -or $State.battleEnded -or $q.WarId -ne 9208 -or $q.Type -ne 1 -or $q.AfterClear -ne 1 -or $q.TouchType -ne 1 -or $q.DisplayType -ne 1 -or ($q.Flags -band 16396) -ne 0 -or
  $q.Phase -lt 0 -or $q.Phase -ge $q.PhaseCount -or $q.Cost -lt 0 -or $q.Cost -gt 5 -or $q.ConsumeType -notin @(0,1) -or $q.RepeatProgress -or
  -not $b.Owner -or $b.QuestId -ne $q.QuestId -or $b.Phase -ne $q.Phase -or $b.Status -ne 0 -or $b.ClearCount -ne 0 -or $b.ChallengeCount -ne $q.Phase){throw 'No unstarted point-map main to reconcile'}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $null -ne $State[$key]){throw 'Another pending action prevents point-map replanning'}}
}
function Assert-FgoPointMapUnstartedProof($State,$Settings,$Proof,$Target){
 Assert-FgoPointMapUnstartedState $State $Settings
 if($Target.versionCode -ne 505 -or $Proof.proof -cne 'owned-point-map-playable-main-and-unchanged-unstarted-progress-twice' -or $Proof.inputSent -ne 0 -or $Proof.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Target) -or -not $Proof.root -or -not $Proof.map -or -not $Proof.listRoot){throw 'Invalid unstarted point-map proof'}
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Proof.progress.$key -ne $State.before.$key){throw 'Point-map main may have started; no replanning'}}
 foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost')){if($State.activeQuest.$key -cne $Proof.quest.$key){throw "Unstarted point-map quest changed: $key"}}
 if(-not $Proof.quest.Row.Info -or -not $Proof.quest.Row.Entity){throw 'Missing point-map quest source'}
}
function Confirm-FgoPointMapUnstartedMain($Flow,$Settings,$State,[ulong]$ScriptClass,[scriptblock]$CheckLimit={}){
 Assert-FgoPointMapUnstartedState $State $Settings;$last=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoPointMapRuntime $Flow $Settings
  $map=Read-FgoPointMap $Flow $Settings $CheckLimit
  if(-not $map.InputEnabled -or $map.ListInputEnabled){throw 'Unstarted point-map main has no ready owned map'}
  $selection=Get-FgoPointMapSelection $map
  if(-not $selection -or $selection.locked){throw 'Unstarted point-map main is no longer playable'}
  $ui=Read-FgoEventSnapshot $Flow $CheckLimit;$story=Read-FgoEventStory $Flow $ScriptClass $CheckLimit
  if($ui.Status -cne 'matched' -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneChanging -or $ui.SceneRoot -ne $map.Root -or $story.Active -or -not $story.Manager -or $story.SceneRoot -ne $map.Root -or
   @($ui.Widgets|Where-Object {$_.CenterVisible -and $_.PanelDepth -gt 32}).Count -or (Test-FgoEventRecoveryDecision $ui)){throw 'Unstarted point-map main is covered or its story is active'}
  $progress=Read-FgoEventProgress $Flow $selection.quest.QuestId $CheckLimit
  $proof=@{proof='owned-point-map-playable-main-and-unchanged-unstarted-progress-twice';inputSent=0;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target);root=$map.Root;listRoot=$map.ListRoot;map=$map.Map;quest=$selection.quest;progress=$progress}
  Assert-FgoPointMapUnstartedProof $State $Settings $proof $Flow.target
  if($last){Assert-FgoEventMapSelectionSame $map $selection $last.map $last.selection;if($story.Manager -ne $last.manager -or $progress.Entity -ne $last.progress.Entity){throw 'Point-map main source changed during confirmation'}}
  $last=@{map=$map;selection=$selection;manager=$story.Manager;progress=$progress}
  if($pass -eq 0){Start-Sleep -Milliseconds 250}
 }
 return $proof
}
