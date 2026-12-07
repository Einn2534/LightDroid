function Get-FgoMaleMissionQuestSelection($Terminal,$Expected,$Objective,[scriptblock]$ReadProgress,$Gate=$null){
 if(-not $Objective -or $Objective.WarId -ne $Expected.warId -or $Objective.EventId -ne $Expected.eventId -or $Objective.Count -lt 0 -or $Objective.Count -ge $Objective.Target){return $null}
 if($Objective.MissionId -ne 80632006){throw 'Unsupported male mission identity'}
 $male=$true
 if($male){if($Objective.QuestId -ne 94162804 -or $Objective.Target -ne 4 -or $Objective.GateQuestId -ne 94162307 -or -not $Objective.EnemySourceSignature){throw 'Unsupported male mission quest profile'}}
 if(-not $Terminal.Terminal.InputEnabled -or $Terminal.WarId -ne $Expected.warId -or $Terminal.EventId -ne $Expected.eventId){throw 'Required mission quest list is not owned'}
 if(Get-FgoEventNextQuest $Terminal $Expected.warId){throw 'Main quest is already playable; no required mission sortie'}
 if($male){
  if(-not $Gate){$Gate=@($Terminal.Quests|Where-Object {$_.QuestId -eq 94162307 -and $_.TouchType -eq 0 -and $_.DisplayType -eq 2 -and $_.UnlockMessage -cmatch '^ミッションNo\.6達成(?:\r?\n|$)'})}
  if(@($Gate).Count -ne 1 -or $Gate.QuestId -ne 94162307 -or $Gate.Phase -ne 0 -or $Gate.Row.Entity -ne $Objective.GateEntity -or $Gate.TouchType -ne 0 -or $Gate.DisplayType -ne 2 -or ($Gate.RequiredMissionId -ne 80632006 -and $Gate.UnlockMessage -cnotmatch '^ミッションNo\.6達成(?:\r?\n|$)') -or ($Gate.RequiredMissionId -and $Gate.RequiredMissionId -ne 80632006)){throw 'Male mission has no exact seventh-act unlock gate'}
  $gp=& $ReadProgress 94162307;$release=& $ReadProgress 94163004
  if($gp.Owner -ne $Objective.Owner -or $gp.QuestId -ne 94162307 -or $gp.Phase -ne 0 -or $gp.ClearCount -ne 0 -or $gp.ChallengeCount -ne 0 -or $release.Owner -ne $Objective.Owner -or $release.QuestId -ne 94163004 -or $release.Phase -ne 1 -or $release.ClearCount -ne 1 -or $release.ChallengeCount -ne 1){throw 'Male mission release or main progress changed'}
 }
 $rows=@($Terminal.Quests|Where-Object QuestId -eq $Objective.QuestId)
 if($rows.Count -ne 1){throw 'Required mission target quest is absent or ambiguous'}
 $row=$rows[0]
 if($row.Type -ne 5 -or $row.AfterClear -ne 3 -or $row.Phase -notin @(0,1) -or $row.PhaseCount -ne 1 -or $row.TouchType -ne 1 -or $row.DisplayType -ne 1 -or ($row.Flags -band 16396) -ne 0 -or $row.ConsumeType -ne 1 -or $row.Cost -ne $(if($male){40}else{30}) -or $row.Row.Entity -ne $Objective.QuestEntity){throw 'Required mission quest source changed'}
 $before=& $ReadProgress $row.QuestId
 if($before.Owner -ne $Objective.Owner -or $before.QuestId -ne $row.QuestId -or $before.ClearCount -lt 0 -or $before.ChallengeCount -ne $before.ClearCount -or $before.Status -ne 0 -or $before.Phase -ne $(if($before.ClearCount){1}else{0})){throw 'Required mission quest has an incomplete or foreign sortie'}
 $copy=@{};foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost','Row','UnlockMessage')){$copy[$key]=$row.$key}
 $copy.Phase=0
 if($before.ClearCount -gt 0){$copy.RepeatProgress=$before;Assert-FgoEventRepeatProgress $copy $before $before}else{Assert-FgoEventUnclearedProgress $row $before $Objective.Owner}
 return @{kind='mission-required';quest=$copy;listQuest=$row;before=$before;objective=$Objective;pointGate=$null;gate=$Gate}
}
function Confirm-FgoMaleMissionQuestPending($Flow,$Expected,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 $old=$Pending.objective;$before=$Pending.before
 if($Pending.kind -cne 'mission-required' -or $old.MissionId -ne 80632006 -or $old.QuestId -ne 94162804 -or $old.GateQuestId -ne 94162307 -or $old.Target -ne 4 -or $old.Count -lt 0 -or $old.Count -ge 4 -or -not $old.Owner -or $before.Owner -ne $old.Owner -or $before.QuestId -ne 94162804 -or $before.ClearCount -lt 0 -or $before.ClearCount -ne $before.ChallengeCount -or $before.Status -ne 0 -or $before.Phase -ne $(if($before.ClearCount){1}else{0})){throw 'Male mission completion has no supported saved sortie'}
 $last=$null;$lastQuest=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoEventMapRuntime $Flow
  $current=Read-FgoEventMissionObjectiveSource $Flow $Expected 80632006;Assert-FgoEventMissionObjectiveSame $old $current
  $quest=Read-FgoEventProgress $Flow 94162804 $CheckLimit
  if(-not $current.CounterPresent -or $current.Count -ne ($old.Count+1) -or $quest.Owner -ne $old.Owner -or $quest.QuestId -ne 94162804 -or $quest.Phase -ne 1 -or $quest.ClearCount -ne ($before.ClearCount+1) -or $quest.ChallengeCount -ne ($before.ChallengeCount+1) -or $quest.Status -ne 0){throw 'Male mission lacks its single eligible servant and single-clear increment'}
  if($last){Assert-FgoEventMissionObjectiveSame $last $current;if($last.Count -ne $current.Count -or $last.UserCounter -ne $current.UserCounter){throw 'Male mission current counter changed'};foreach($k in @('Owner','QuestId','Entity','Phase','ClearCount','ChallengeCount','Status')){if($lastQuest.$k -ne $quest.$k){throw 'Male mission current quest changed'}}}
  $last=$current;$lastQuest=$quest;Start-Sleep -Milliseconds 250
 }
 & $Record 'mission-quest-progress-confirmed' @{missionId=80632006;count=$current.Count;target=4;questId=94162804;proof='same-owned-male-servant-counter-and-single-quest-clear-increment-twice';inputSent=0}
}


