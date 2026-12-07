function Get-FgoMachineMissionQuestSelection($Terminal,$Expected,$Objective,[scriptblock]$ReadProgress,$Gate=$null){
 if(-not $Objective -or $Objective.WarId -ne $Expected.warId -or $Objective.EventId -ne $Expected.eventId -or $Objective.Count -lt 0 -or $Objective.Count -ge $Objective.Target){return $null}
 if($Objective.MissionId -ne 80632005){throw 'Unsupported machine mission identity'}
 $machine=$true
 if($machine){if($Objective.QuestId -ne 94162803 -or $Objective.Target -ne 30 -or $Objective.GateQuestId -ne 94162402 -or -not $Objective.EnemySourceSignature){throw 'Unsupported machine mission quest profile'}}
 if(-not $Terminal.Terminal.InputEnabled -or $Terminal.WarId -ne $Expected.warId -or $Terminal.EventId -ne $Expected.eventId){throw 'Required mission quest list is not owned'}
 if(Get-FgoEventNextQuest $Terminal $Expected.warId){throw 'Main quest is already playable; no required mission sortie'}
 if($machine){
  if(-not $Gate){$Gate=@($Terminal.Quests|Where-Object {$_.QuestId -eq 94162402 -and $_.TouchType -eq 0 -and $_.DisplayType -eq 2 -and $_.UnlockMessage -cmatch '^ミッションNo\.5達成で開放$'})}
  if(@($Gate).Count -ne 1 -or $Gate.QuestId -ne 94162402 -or $Gate.Phase -ne 0 -or $Gate.Row.Entity -ne $Objective.GateEntity -or $Gate.TouchType -ne 0 -or $Gate.DisplayType -ne 2 -or ($Gate.RequiredMissionId -ne 80632005 -and $Gate.UnlockMessage -cnotmatch '^ミッションNo\.5達成で開放$') -or ($Gate.RequiredMissionId -and $Gate.RequiredMissionId -ne 80632005)){throw 'Machine mission has no exact interlude unlock gate'}
  $gp=& $ReadProgress 94162402;$release=& $ReadProgress 94163001
  if($gp.Owner -ne $Objective.Owner -or $gp.QuestId -ne 94162402 -or $gp.Phase -ne 0 -or $gp.ClearCount -ne 0 -or $gp.ChallengeCount -ne 0 -or $release.Owner -ne $Objective.Owner -or $release.QuestId -ne 94163001 -or $release.Phase -ne 1 -or $release.ClearCount -ne 1 -or $release.ChallengeCount -ne 1){throw 'Machine mission release or main progress changed'}
 }
 $rows=@($Terminal.Quests|Where-Object QuestId -eq $Objective.QuestId)
 if($rows.Count -ne 1){throw 'Required mission target quest is absent or ambiguous'}
 $row=$rows[0]
 if($row.Type -ne 5 -or $row.AfterClear -ne 3 -or $row.Phase -notin @(0,1) -or $row.PhaseCount -ne 1 -or $row.TouchType -ne 1 -or $row.DisplayType -ne 1 -or ($row.Flags -band 16396) -ne 0 -or $row.ConsumeType -ne 1 -or $row.Cost -ne $(if($machine){40}else{30}) -or $row.Row.Entity -ne $Objective.QuestEntity){throw 'Required mission quest source changed'}
 $before=& $ReadProgress $row.QuestId
 if($before.Owner -ne $Objective.Owner -or $before.QuestId -ne $row.QuestId -or $before.ClearCount -lt 0 -or $before.ChallengeCount -ne $before.ClearCount){throw 'Required mission quest has an incomplete or foreign sortie'}
 $copy=@{};foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost','Row','UnlockMessage')){$copy[$key]=$row.$key}
 $copy.Phase=0
 if($before.ClearCount -gt 0){$copy.RepeatProgress=$before;Assert-FgoEventRepeatProgress $copy $before $before}else{Assert-FgoEventUnclearedProgress $row $before $Objective.Owner}
 return @{kind='mission-required';quest=$copy;listQuest=$row;before=$before;objective=$Objective;pointGate=$null;gate=$Gate}
}

# A data download replaces master objects. Completion may compare a saved
# source to its freshly validated canonical profile by semantics. Sending
# and routing still require the exact current object identities.
function Confirm-FgoMachineMissionQuestPending($Flow,$Expected,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 $old=$Pending.objective;$before=$Pending.before
 if($Flow.target.versionCode -ne 503 -or $Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Pending.kind -cne 'mission-required' -or $old.MissionId -ne 80632005 -or $old.QuestId -ne 94162803 -or $old.Target -ne 30 -or $old.Count -lt 0 -or $old.Count -ge 30 -or -not $old.Owner -or $before.Owner -ne $old.Owner -or $before.QuestId -ne 94162803 -or $before.ClearCount -lt 0 -or $before.ClearCount -ne $before.ChallengeCount -or $before.Status -ne 0 -or $before.Phase -ne $(if($before.ClearCount){1}else{0})){throw 'Machine mission completion has no supported saved sortie'}
 $last=$null;$lastQuest=$null;$rebound=$false
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;$current=Read-FgoEventMissionObjectiveSource $Flow $Expected 80632005
  foreach($k in @('Owner','WarId','EventId','MissionId','ConditionId','DetailId','QuestId','SpotId','Target','GateQuestId','EnemySourceSignature')){if($old.$k -cne $current.$k){throw "Machine mission canonical source changed: $k"}}
  foreach($k in @('Condition','Detail','QuestEntity','SpotEntity','GateEntity')){if(-not $old.$k -or -not $current.$k){throw 'Missing machine mission master identity'};if($old.$k -ne $current.$k){$rebound=$true}}
  $quest=Read-FgoEventProgress $Flow 94162803 $CheckLimit
  if(-not $current.CounterPresent -or $current.Count -le $old.Count -or $quest.Owner -ne $old.Owner -or $quest.QuestId -ne 94162803 -or $quest.Phase -ne 1 -or $quest.ClearCount -ne ($before.ClearCount+1) -or $quest.ChallengeCount -ne ($before.ChallengeCount+1) -or $quest.Status -ne 0){throw 'Machine mission lacks its counter and single-clear increment; no further sortie'}
  if($last){Assert-FgoEventMissionObjectiveSame $last $current;if($last.Count -ne $current.Count -or $last.UserCounter -ne $current.UserCounter){throw 'Machine mission current counter changed'};foreach($k in @('Owner','QuestId','Entity','Phase','ClearCount','ChallengeCount','Status')){if($lastQuest.$k -ne $quest.$k){throw 'Machine mission current quest changed'}}}
  $last=$current;$lastQuest=$quest;Start-Sleep -Milliseconds 250
 }
 & $Record 'mission-quest-progress-confirmed' @{missionId=80632005;count=$current.Count;target=30;questId=94162803;sourceRebound=$rebound;proof='same-canonical-machine-profile-and-single-clear-increment-twice';inputSent=0}
}

function Initialize-FgoMachineMissionContinuation($Flow,$Expected,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 # Save the next owned route atomically with completion of the prior sortie.
 # There is no input between source validation and the completion journal.
 $o=Read-FgoEventMissionObjectiveSource $Flow $Expected 80632005
 $route=$null
 if($o.Count -lt $o.Target){
  $gate=$Flow.reader.ReadEventMachineMissionMapGate()
  if($gate.RequiredMissionId -ne 80632005 -or $gate.Row.Entity -ne $o.GateEntity){throw 'Machine continuation has no owned canonical gate'}
  $target=@{};foreach($k in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$k]=$Flow.target.$k}
  $route=@{objective=$o;gate=$gate;target=$target}
  $null=Assert-FgoMachineMissionRouteContext $Flow $Expected $route $CheckLimit
 }
 $machineContinuationJournal=$Record;$machineContinuationRoute=$route;$machineContinuationCount=$o.Count
 Confirm-FgoMachineMissionQuestPending $Flow $Expected $Pending $CheckLimit {
  param($n,$d)if($d.count -ne $machineContinuationCount){throw 'Machine counter changed after continuation validation'}
  $d.continuation=$machineContinuationRoute;& $machineContinuationJournal $n $d
 }
}


