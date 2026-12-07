# Reconcile an AP-refused repeat selection after returning to the owned home.
# This never submits an input or treats an unstarted plan as a completed battle.
function Assert-FgoMachineUnstartedSavedState($State,$Expected){
 $p=$State.pending;$m=$State.missionQuestPending;$o=$m.objective;$q=$State.activeQuest;$b=$State.before
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $State.warId -ne 9206 -or
  $p.action -cne 'input-attempt' -or $p.data.kind -cne 'quest' -or $p.data.questId -ne 94162803 -or $p.data.phase -ne 0 -or $p.data.missionId -ne 80632005 -or $p.data.missionCount -ne $o.Count -or
  $m.kind -cne 'mission-required' -or $o.MissionId -ne 80632005 -or $o.QuestId -ne 94162803 -or $o.WarId -ne 9206 -or $o.EventId -ne 80632 -or $o.ConditionId -ne 80632012 -or $o.DetailId -ne 80632031 -or $o.SpotId -ne 920601 -or $o.GateQuestId -ne 94162402 -or $o.Target -ne 30 -or $o.Count -le 0 -or $o.Count -ge 30 -or -not $o.Owner -or -not $o.CounterPresent -or -not $o.EnemySourceSignature -or
  $q.QuestId -ne 94162803 -or $q.WarId -ne 9206 -or $q.Type -ne 5 -or $q.Phase -ne 0 -or $q.PhaseCount -ne 1 -or $q.AfterClear -ne 3 -or $q.Cost -ne 40 -or $q.ConsumeType -ne 1 -or $q.TouchType -ne 1 -or $q.DisplayType -ne 1 -or ($q.Flags -band 16396) -ne 0 -or $q.Row.Entity -ne $o.QuestEntity -or
  $b.Owner -ne $o.Owner -or $b.QuestId -ne 94162803 -or $b.Phase -ne 1 -or $b.Status -ne 0 -or $b.ClearCount -lt 1 -or $b.ChallengeCount -ne $b.ClearCount -or $State.battleCompleted -or $State.battleEnded -or $State.missionRouteContext){throw 'No unique unstarted machine mission selection'}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $key -cne 'missionQuestPending' -and $null -ne $State[$key]){throw 'Another pending action prevents machine selection reconciliation'}}
 foreach($key in @('Condition','Detail','QuestEntity','SpotEntity','GateEntity','UserCounter')){if(-not $o.$key){throw 'Missing saved machine source'}}
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status','Entity')){if($m.before.$key -ne $b.$key -or $q.RepeatProgress.$key -ne $b.$key){throw 'Machine selection baselines disagree'}}
}
function Assert-FgoMachineUnstartedObjective($Old,$Current){
 foreach($key in @('Owner','WarId','EventId','MissionId','ConditionId','DetailId','QuestId','SpotId','Target','GateQuestId','EnemySourceSignature','Count')){if($Old.$key -cne $Current.$key){throw "Unstarted machine source changed: $key"}}
 if(-not $Current.CounterPresent){throw 'Unstarted machine counter is missing'}
 foreach($key in @('Condition','Detail','QuestEntity','SpotEntity','GateEntity','UserCounter')){if(-not $Current.$key){throw 'Missing current machine source'}}
}
function Assert-FgoMachineUnstartedProof($State,$Expected,$Proof){
 Assert-FgoMachineUnstartedSavedState $State $Expected
 if($Proof.proof -cne 'owned-home-inactive-story-and-unchanged-machine-plan-twice' -or $Proof.inputSent -ne 0 -or $Proof.missionId -ne 80632005 -or $Proof.questId -ne 94162803 -or $Proof.phase -ne 0 -or -not $Proof.root -or $Proof.target.versionCode -ne 503){throw 'Invalid unstarted machine proof'}
 Assert-FgoMachineUnstartedObjective $State.missionQuestPending.objective $Proof.objective
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Proof.progress.$key -ne $State.before.$key){throw 'Unstarted machine quest progressed'}}
 if(-not $Proof.progress.Entity){throw 'Unstarted machine quest has no current entity'}
}
function Confirm-FgoMachineUnstartedQuest($Flow,$Expected,$State,[ulong]$ScriptClass,[scriptblock]$CheckLimit={}){
 Assert-FgoEventMapRuntime $Flow;Assert-FgoMachineUnstartedSavedState $State $Expected
 $old=$State.missionQuestPending.objective;$previous=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9206,80632)) $Expected
  $terminal=Read-FgoEventMapTerminal $Flow $CheckLimit;$ui=Read-FgoEventSnapshot $Flow $CheckLimit
  $story=Read-FgoEventStory $Flow $ScriptClass $CheckLimit
  if($terminal.WarId -gt 0 -or $terminal.EventId -ne 0 -or $terminal.Terminal.Root -ne $ui.SceneRoot -or -not (Test-FgoTerminalHome $ui $terminal.Terminal) -or $story.Active -or $story.SceneRoot -ne $ui.SceneRoot){throw 'Unstarted machine selection requires uncovered owned home and inactive story'}
  $objective=Read-FgoEventMissionObjectiveSource $Flow $Expected 80632005;Assert-FgoMachineUnstartedObjective $old $objective
  $progress=Read-FgoEventProgress $Flow 94162803 $CheckLimit
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($progress.$key -ne $State.before.$key){throw 'Machine selection may have started; no reconciliation'}}
  $gate=Read-FgoEventProgress $Flow 94162402 $CheckLimit;$release=Read-FgoEventProgress $Flow 94163001 $CheckLimit
  if($gate.Owner -ne $old.Owner -or $gate.QuestId -ne 94162402 -or $gate.Phase -ne 0 -or $gate.ClearCount -ne 0 -or $gate.ChallengeCount -ne 0 -or $gate.Status -ne 0 -or $release.Owner -ne $old.Owner -or $release.QuestId -ne 94163001 -or $release.Phase -ne 1 -or $release.ClearCount -ne 1 -or $release.ChallengeCount -ne 1 -or $release.Status -ne 0){throw 'Unstarted machine release or gate changed'}
  $identity="$($ui.SceneRoot)/$($terminal.Terminal.ListRoot)/$($terminal.Terminal.Manager)/$($story.Manager)/$($progress.Entity)/$($gate.Entity)/$($release.Entity)"
  if($previous){
   if($previous.identity -cne $identity){throw 'Unstarted machine home changed during confirmation'}
   Assert-FgoEventMissionObjectiveSame $previous.objective $objective
   if($previous.objective.UserCounter -ne $objective.UserCounter){throw 'Unstarted machine counter entity changed'}
  }
  $previous=@{identity=$identity;objective=$objective};Start-Sleep -Milliseconds 250
 }
 $target=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$key]=$Flow.target.$key}
 $proof=@{proof='owned-home-inactive-story-and-unchanged-machine-plan-twice';inputSent=0;missionId=80632005;questId=94162803;phase=0;root=$ui.SceneRoot;target=$target;objective=$objective;progress=$progress}
 Assert-FgoMachineUnstartedProof $State $Expected $proof
 return $proof
}
