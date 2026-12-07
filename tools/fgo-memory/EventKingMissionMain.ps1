function Assert-FgoKingMissionRouteJournal($State,$Settings,$Name,$Data){
 if($Settings.navigationType -cne 'map' -or $Settings.expectedEvent.warId -ne 9206 -or $Settings.expectedEvent.eventId -ne 80632 -or $State.activeQuest -or $State.pending){throw 'King route has no unique navigation context'}
 $route=if($Name -ceq 'mission-route-planned'){$Data}else{$State.missionRouteContext}
 $o=$route.objective;$g=$route.gate
 if($o.MissionId -ne 80632008 -or $o.QuestId -ne 94162806 -or $o.Target -ne 5 -or $o.Count -lt 0 -or $o.Count -ge 5 -or $g.QuestId -ne 94162311 -or $g.Row.Entity -ne $o.GateEntity -or $g.Phase -ne 0 -or $g.TouchType -ne 0 -or $g.DisplayType -ne 2 -or $g.UnlockMessage -cnotmatch '^ミッションNo\.8達成(?:\r?\n|$)' -or $o.Owner -ne $State.before.Owner){throw 'King route journal lost its objective or unlock gate'}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and ($Name -ceq 'mission-route-planned' -or $key -cne 'missionRoutePending') -and $null -ne $State[$key]){throw 'Another pending action prevents king navigation'}}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if(-not $route.target.$key){throw 'King route lost its session'}}
 if($route.target.versionCode -ne 503){throw 'Unsupported king route session'}
 if(-not $o.CounterPresent){Assert-FgoKingMissionZeroBaseline $route.baseline;Assert-FgoKingMissionSession @{target=$route.target} $route.baseline;Assert-FgoEventMissionObjectiveSame $route.baseline.objectives['94162806'] $o;if($o.Count -ne 0 -or $o.CounterProof -cne 'owned-king-mission-row-zero-twice'){throw 'King route has no proven sparse zero'}}
 elseif($o.CounterProof -cne 'native-owned-counter'){throw 'King route has no native counter provenance'}
 if($Name -ceq 'mission-route-input-confirmed'){
  $proof=if($Data.kind -ceq 'mission-map-camera'){'same-owned-map-camera-and-target-directional-movement-twice'}else{'owned-requested-mission-route-destination-twice'}
  if($Data.proof -cne $proof -or $Data.inputSent -ne 0){throw 'King route confirmation lacks its destination proof'}
 }
}
function Assert-FgoKingMissionJournal($State,$Settings,[string]$Name,$Data){
 if($Settings.navigationType -cne 'map' -or $Settings.expectedEvent.warId -ne 9206 -or $Settings.expectedEvent.eventId -ne 80632){throw 'King mission journal belongs to another event'}
 if($Name -ceq 'mission-quest-planned'){
  Assert-FgoKingMissionPending $Data;$route=$State.missionRouteContext
  if($State.missionQuestPending -or $State.pending -or $State.activeQuestKind -cne 'mission-required' -or $State.activeQuest.QuestId -ne 94162806 -or $route.objective.MissionId -ne 80632008 -or $route.gate.QuestId -ne 94162311){throw 'King mission has no unique route and active quest'}
  foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $null -ne $State[$key]){throw 'Another pending action prevents king sortie planning'}}
  Assert-FgoEventMissionObjectiveSame $route.objective $Data.objective
  if($route.objective.Count -ne $Data.objective.Count){throw 'King mission route counter changed'}
  Assert-FgoKingMissionSession @{target=$route.target} $Data
  foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $State.before.$key){throw 'King mission planned baseline changed'}}
 }elseif($Name -ceq 'mission-quest-progress-confirmed'){
  $held=$State.missionQuestPending;Assert-FgoKingMissionPending $held
  if($State.activeQuest -or $State.pending -or $Data.missionId -ne 80632008 -or $Data.questId -ne 94162806 -or $Data.target -ne 5 -or $Data.count -ne $held.objective.Count+1 -or $Data.count -gt 5 -or $Data.proof -cne 'same-owned-king-enemy-counter-and-single-quest-clear-increment-twice' -or $Data.inputSent -ne 0){throw 'King mission progress has no completed saved sortie'}
  foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $key -cne 'missionQuestPending' -and $null -ne $State[$key]){throw 'Another pending action prevents king completion'}}
  Assert-FgoEventMissionObjectiveSame $held.objective $Data.objective
  $p=$Data.after
  if($Data.objective.Count -ne $Data.count -or -not $Data.objective.CounterPresent -or $p.Owner -ne $held.objective.Owner -or $p.QuestId -ne 94162806 -or $p.Phase -ne 1 -or $p.ClearCount -ne $held.before.ClearCount+1 -or $p.ChallengeCount -ne $held.before.ChallengeCount+1 -or $p.Status -ne 0){throw 'King mission journal lacks a single eligible increment'}
 }else{throw 'Unknown king mission journal action'}
}
