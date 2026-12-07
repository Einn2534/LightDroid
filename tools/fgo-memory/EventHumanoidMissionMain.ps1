function Assert-FgoHumanoidMissionJournal($State,$Settings,[string]$Name,$Data){
 if($Settings.navigationType -cne 'map' -or $Settings.expectedEvent.warId -ne 9206 -or $Settings.expectedEvent.eventId -ne 80632){throw 'Humanoid mission journal belongs to another event'}
 if($Name -ceq 'mission-quest-planned'){
  Assert-FgoHumanoidMissionPending $Data;$route=$State.missionRouteContext
  if($State.missionQuestPending -or $State.pending -or $State.activeQuestKind -cne 'mission-required' -or $State.activeQuest.QuestId -ne 94162804 -or $route.objective.MissionId -ne 80632007 -or $route.gate.QuestId -ne 94162309){throw 'Humanoid mission has no unique route and active quest'}
  foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $null -ne $State[$key]){throw 'Another pending action prevents humanoid sortie planning'}}
  Assert-FgoEventMissionObjectiveSame $route.objective $Data.objective
  if($route.objective.Count -ne $Data.objective.Count){throw 'Humanoid mission route counter changed'}
  Assert-FgoHumanoidMissionSession @{target=$route.target} $Data
  foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $State.before.$key){throw 'Humanoid mission planned baseline changed'}}
 }elseif($Name -ceq 'mission-quest-progress-confirmed'){
  $held=$State.missionQuestPending;Assert-FgoHumanoidMissionPending $held
  if($State.activeQuest -or $State.pending -or $Data.missionId -ne 80632007 -or $Data.questId -ne 94162804 -or $Data.target -ne 10 -or $Data.count -ne $held.objective.Count+1 -or $Data.count -gt 10 -or $Data.proof -cne 'same-owned-humanoid-servant-counter-and-single-quest-clear-increment-twice' -or $Data.inputSent -ne 0){throw 'Humanoid mission progress has no completed saved sortie'}
  foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $key -cne 'missionQuestPending' -and $null -ne $State[$key]){throw 'Another pending action prevents humanoid completion'}}
  Assert-FgoEventMissionObjectiveSame $held.objective $Data.objective
  $p=$Data.after
  if($Data.objective.Count -ne $Data.count -or -not $Data.objective.CounterPresent -or $p.Owner -ne $held.objective.Owner -or $p.QuestId -ne 94162804 -or $p.Phase -ne 1 -or $p.ClearCount -ne $held.before.ClearCount+1 -or $p.ChallengeCount -ne $held.before.ChallengeCount+1 -or $p.Status -ne 0){throw 'Humanoid mission journal lacks a single eligible increment'}
 }else{throw 'Unknown humanoid mission journal action'}
}
