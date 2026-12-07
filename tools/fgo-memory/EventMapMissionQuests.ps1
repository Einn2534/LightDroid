# Required mission sorties are separate from optional point farming.
function Get-FgoEventMissionApCost($Pending){
 if($Pending.kind -cne 'mission-required'){throw 'Required mission AP has no saved objective'}
 $o=$Pending.objective
 if($o.MissionId -eq 80632008 -and $o.QuestId -eq 94162806 -and $o.Target -eq 5){Assert-FgoKingMissionPending $Pending;return 40}
 if($o.MissionId -eq 80632003 -and $o.QuestId -eq 94162800 -and $o.Target -eq 3){return 30}
 if($o.MissionId -eq 80632004 -and $o.QuestId -eq 94162803 -and $o.Target -eq 20){return 40}
 if($o.MissionId -eq 80632005 -and $o.QuestId -eq 94162803 -and $o.Target -eq 30){return 40}
 if($o.MissionId -eq 80632006 -and $o.QuestId -eq 94162804 -and $o.Target -eq 4){return 40}
 if($o.MissionId -eq 80632007 -and $o.QuestId -eq 94162804 -and $o.Target -eq 10){return 40}
 throw 'Unsupported required mission AP profile'
}
function Read-FgoEventMissionObjectiveSource($Flow,$Expected,[int]$MissionId=80632003){
 if($MissionId -eq 80632003){return $Flow.reader.ReadEventRequiredMissionObjective([int]$Expected.warId,[int]$Expected.eventId)}
 if($MissionId -eq 80632004){return $Flow.reader.ReadEventFemaleMissionObjective([int]$Expected.warId,[int]$Expected.eventId)}
 if($MissionId -eq 80632005){return $Flow.reader.ReadEventMachineMissionObjective([int]$Expected.warId,[int]$Expected.eventId)}
 if($MissionId -eq 80632006){return $Flow.reader.ReadEventMaleMissionObjective([int]$Expected.warId,[int]$Expected.eventId)}
 if($MissionId -eq 80632007){return $Flow.reader.ReadEventHumanoidMissionObjective([int]$Expected.warId,[int]$Expected.eventId)}
 throw 'Unsupported required mission objective'
}
function Assert-FgoEventMissionObjectiveSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Required mission objective is unavailable'}
 foreach($key in @('Owner','WarId','EventId','MissionId','ConditionId','DetailId','QuestId','SpotId','Target','Condition','Detail','QuestEntity','SpotEntity','GateQuestId','GateEntity','EnemySourceSignature')){if($Before.$key -cne $After.$key){throw "Required mission objective changed: $key"}}
}
function Read-FgoEventMissionQuestObjective {
 param($Flow,$Expected,$Baseline,[scriptblock]$CheckLimit={},[int]$MissionId=80632003)
 & $CheckLimit
 $objective=Read-FgoEventMissionObjectiveSource $Flow $Expected $MissionId
 if(-not $objective){return $null}
 if($objective.CounterPresent){if($objective.Count -lt 0){throw 'Required mission counter is invalid'};return $objective}
 # Sparse zero is supported only for this captured, owned zero baseline.
 if(-not $Baseline -or $Baseline.source -cne 'owned-mission-row-zero-twice' -or $Baseline.row.Id -ne 80632003 -or $Baseline.row.EventId -ne $Expected.eventId -or $Baseline.row.Status -ne 2 -or $Baseline.row.Target -ne 3 -or $Baseline.row.Progress -ne 0){throw 'Missing mission counter requires a fresh owned zero baseline'}
 Assert-FgoEventMissionObjectiveSame $Baseline.objective $objective
 foreach($id in @(94162800,94162801,94162802)){
  $progress=Read-FgoEventProgress $Flow $id $CheckLimit
  if($progress.Owner -ne $objective.Owner -or $progress.QuestId -ne $id -or $progress.Phase -ne 0 -or $progress.ClearCount -ne 0 -or $progress.ChallengeCount -ne 0){throw 'Sparse zero mission baseline no longer matches unstarted target quests'}
 }
 $objective.Count=0;return $objective
}
function New-FgoEventMissionQuestBaseline {
 param($Flow,$Expected,[scriptblock]$CheckLimit={})
 $prior=$null;$row=$null;$objective=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;$objective=$Flow.reader.ReadEventRequiredMissionObjective([int]$Expected.warId,[int]$Expected.eventId)
  if(-not $objective){return $null}
  $rows=@($Flow.reader.ReadEventMissions([int]$Expected.warId,[int]$Expected.eventId)|Where-Object Id -eq $objective.MissionId)
  if($rows.Count -ne 1 -or $rows[0].Status -ne 2 -or $rows[0].Target -ne 3 -or $rows[0].Progress -ne 0 -or $objective.CounterPresent){throw 'Required mission has no supported owned zero baseline'}
  $row=$rows[0];Assert-FgoMissionIdle $Flow $row.Root
  if($prior){Assert-FgoEventMissionObjectiveSame $prior.objective $objective;foreach($key in @('Root','Manager','Row','Entity','EventId','Id','Number','Status','Target','Progress','Message')){if($prior.row.$key -cne $row.$key){throw 'Mission zero baseline changed'}}}
  $prior=@{objective=$objective;row=$row};Start-Sleep -Milliseconds 250
 }
 return @{source='owned-mission-row-zero-twice';objective=$objective;row=$row}
}
function Get-FgoEventMissionQuestSelection($Terminal,$Expected,$Objective,[scriptblock]$ReadProgress,$Gate=$null){
 if($Objective.MissionId -eq 80632008){return Get-FgoKingMissionQuestSelection $Terminal $Expected $Objective $ReadProgress $Gate}
 if($Objective.MissionId -eq 80632005){return Get-FgoMachineMissionQuestSelection $Terminal $Expected $Objective $ReadProgress $Gate}
 if($Objective.MissionId -eq 80632006){return Get-FgoMaleMissionQuestSelection $Terminal $Expected $Objective $ReadProgress $Gate}
 if($Objective.MissionId -eq 80632007){return Get-FgoHumanoidMissionQuestSelection $Terminal $Expected $Objective $ReadProgress $Gate}
 if(-not $Objective -or $Objective.WarId -ne $Expected.warId -or $Objective.EventId -ne $Expected.eventId -or $Objective.Count -lt 0 -or $Objective.Count -ge $Objective.Target){return $null}
 $female=$Objective.MissionId -eq 80632004
 if($female){if($Objective.QuestId -ne 94162803 -or $Objective.Target -ne 20 -or $Objective.GateQuestId -ne 94162305 -or -not $Objective.EnemySourceSignature){throw 'Unsupported female mission quest profile'}}
 elseif($Objective.MissionId -ne 80632003 -or $Objective.QuestId -ne 94162800 -or $Objective.Target -ne 3){return $null}
 if(-not $Terminal.Terminal.InputEnabled -or $Terminal.WarId -ne $Expected.warId -or $Terminal.EventId -ne $Expected.eventId){throw 'Required mission quest list is not owned'}
 if(Get-FgoEventNextQuest $Terminal $Expected.warId){throw 'Main quest is already playable; no required mission sortie'}
 if($female){
  if(-not $Gate){$Gate=@($Terminal.Quests|Where-Object {$_.QuestId -eq 94162305 -and $_.TouchType -eq 0 -and $_.DisplayType -eq 2 -and $_.UnlockMessage -cmatch '^ミッションNo\.4達成(?:\r?\n|$)'})}
  if(@($Gate).Count -ne 1 -or $Gate.QuestId -ne 94162305 -or $Gate.Phase -ne 0 -or $Gate.Row.Entity -ne $Objective.GateEntity -or $Gate.TouchType -ne 0 -or $Gate.DisplayType -ne 2 -or $Gate.UnlockMessage -cnotmatch '^ミッションNo\.4達成(?:\r?\n|$)'){throw 'Female mission has no exact fifth-act unlock gate'}
  $gp=& $ReadProgress 94162305;$release=& $ReadProgress 94163000
  if($gp.Owner -ne $Objective.Owner -or $gp.QuestId -ne 94162305 -or $gp.Phase -ne 0 -or $gp.ClearCount -ne 0 -or $gp.ChallengeCount -ne 0 -or $release.Owner -ne $Objective.Owner -or $release.QuestId -ne 94163000 -or $release.Phase -ne 1 -or $release.ClearCount -ne 1 -or $release.ChallengeCount -ne 1){throw 'Female mission release or main progress changed'}
 }else{
  $gate3=@($Terminal.Quests|Where-Object {$_.QuestId -eq 94162303 -and $_.TouchType -eq 0 -and $_.DisplayType -eq 2 -and $_.UnlockMessage -cmatch '^ミッションNo\.3達成(?:\r?\n|$)'})
  if($gate3.Count -ne 1){throw 'Required mission has no exact third-act unlock gate'}
 }
 $rows=@($Terminal.Quests|Where-Object QuestId -eq $Objective.QuestId)
 if($rows.Count -ne 1){throw 'Required mission target quest is absent or ambiguous'}
 $row=$rows[0]
 if($row.Type -ne 5 -or $row.AfterClear -ne 3 -or $row.Phase -notin @(0,1) -or $row.PhaseCount -ne 1 -or $row.TouchType -ne 1 -or $row.DisplayType -ne 1 -or ($row.Flags -band 16396) -ne 0 -or $row.ConsumeType -ne 1 -or $row.Cost -ne $(if($female){40}else{30}) -or $row.Row.Entity -ne $Objective.QuestEntity){throw 'Required mission quest source changed'}
 $before=& $ReadProgress $row.QuestId
 if($before.Owner -ne $Objective.Owner -or $before.QuestId -ne $row.QuestId -or $before.ClearCount -lt 0 -or $before.ChallengeCount -ne $before.ClearCount){throw 'Required mission quest has an incomplete or foreign sortie'}
 $copy=@{};foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost','Row','UnlockMessage')){$copy[$key]=$row.$key}
 $copy.Phase=0
 if($before.ClearCount -gt 0){$copy.RepeatProgress=$before;Assert-FgoEventRepeatProgress $copy $before $before}else{Assert-FgoEventUnclearedProgress $row $before $Objective.Owner}
 return @{kind='mission-required';quest=$copy;listQuest=$row;before=$before;objective=$Objective;pointGate=$null;gate=$Gate}
}
function Confirm-FgoEventMissionQuestPending {
 param($Flow,$Expected,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record)
 if($Pending.objective.MissionId -eq 80632008){Confirm-FgoKingMissionQuestPending $Flow $Expected $Pending $CheckLimit $Record;return}
 if($Pending.objective.MissionId -eq 80632005){Confirm-FgoMachineMissionQuestPending $Flow $Expected $Pending $CheckLimit $Record;return}
 if($Pending.objective.MissionId -eq 80632006){Confirm-FgoMaleMissionQuestPending $Flow $Expected $Pending $CheckLimit $Record;return}
 if($Pending.objective.MissionId -eq 80632007){Confirm-FgoHumanoidMissionQuestPending $Flow $Expected $Pending $CheckLimit $Record;return}
 $last=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;$current=Read-FgoEventMissionObjectiveSource $Flow $Expected $Pending.objective.MissionId
  Assert-FgoEventMissionObjectiveSame $Pending.objective $current
  $quest=Read-FgoEventProgress $Flow ([int]$current.QuestId) $CheckLimit
  $counterAdvanced=if($current.MissionId -in @(80632004,80632005)){$current.Count -gt $Pending.objective.Count}else{$current.Count -eq ($Pending.objective.Count+1)}
  if(-not $current.CounterPresent -or -not $counterAdvanced -or $quest.Owner -ne $current.Owner -or $quest.ClearCount -ne ($Pending.before.ClearCount+1) -or $quest.ChallengeCount -ne ($Pending.before.ChallengeCount+1) -or $quest.Phase -ne 1){throw 'Required mission sortie has no verified counter and quest increment; no further sortie'}
  if($last){if($current.Count -ne $last.Count -or $current.UserCounter -ne $last.UserCounter){throw 'Required mission counter changed during confirmation'}}
  $last=$current;Start-Sleep -Milliseconds 250
 }
 & $Record 'mission-quest-progress-confirmed' @{missionId=$current.MissionId;count=$current.Count;target=$current.Target;questId=$current.QuestId;proof='same-user-mission-counter-and-single-quest-clear-increment-twice';inputSent=0}
}
function Assert-FgoEventMissionSortieStillNeeded($Flow,$Expected,$Pending,$Baseline,[scriptblock]$CheckLimit={}){
 if($Pending.objective.MissionId -eq 80632008){Assert-FgoKingMissionSortieStillNeeded $Flow $Expected $Pending $CheckLimit;return}
 if($Pending.objective.MissionId -eq 80632007){Assert-FgoHumanoidMissionSortieStillNeeded $Flow $Expected $Pending $CheckLimit;return}
 & $CheckLimit;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 if(-not $Pending -or $Pending.kind -cne 'mission-required'){throw 'Required mission sortie has no saved objective'}
 $current=Read-FgoEventMissionQuestObjective $Flow $Expected $Baseline $CheckLimit $Pending.objective.MissionId
 Assert-FgoEventMissionObjectiveSame $Pending.objective $current
 if($current.Count -ne $Pending.objective.Count -or $current.Count -ge $current.Target){throw 'Required mission sortie is no longer needed'}
 $quest=Read-FgoEventProgress $Flow ([int]$current.QuestId) $CheckLimit
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($quest.$key -ne $Pending.before.$key){throw 'Required mission sortie progress changed before start'}}
}
function Open-FgoEventMissionQuest {
 param($Flow,$Expected,$Selection,$Baseline,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview)
 if($Selection.objective.MissionId -eq 80632008){return Open-FgoKingMissionQuest $Flow $Expected $Selection $CheckLimit $Record -Preview:$Preview}
 if($Selection.objective.MissionId -eq 80632007){return Open-FgoHumanoidMissionQuest $Flow $Expected $Selection $CheckLimit $Record -Preview:$Preview}
 $previous=$null;$ui=$null;$button=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $objective=Read-FgoEventMissionQuestObjective $Flow $Expected $Baseline $CheckLimit $Selection.objective.MissionId;Assert-FgoEventMissionObjectiveSame $Selection.objective $objective
  if($objective.Count -ne $Selection.objective.Count){throw 'Required mission progress changed before sortie'}
  $terminal=Read-FgoEventMapTerminal $Flow $CheckLimit
  $fresh=Get-FgoEventMissionQuestSelection $terminal $Expected $objective {param($id)Read-FgoEventProgress $Flow $id $CheckLimit} $Selection.gate
  if(-not $fresh){throw 'Required mission sortie is no longer needed'}
  Assert-FgoEventQuestSame $fresh.listQuest $Selection.listQuest -AllowViewRebuild
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($fresh.before.$key -ne $Selection.before.$key){throw 'Required mission quest progress changed before input'}}
  if($previous){Assert-FgoEventQuestSame $fresh.listQuest $previous.listQuest}
  $button=$fresh.listQuest.Row.Button;$ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if($ui.Status -cne 'matched' -or $ui.SceneRoot -ne $terminal.Terminal.Root -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneChanging -or -not $button.FullyVisible){throw 'Required mission target row is not stably visible'}
  Assert-FgoWidgetUncovered $ui $button;Assert-FgoFlowInputTarget $Flow;$previous=$fresh
 }
 & $CheckLimit
 if($Preview){return @{status='preview';questId=$Selection.quest.QuestId;missionCount=$objective.Count;x=$button.X;y=$button.Y;address=$button.Address;inputSent=0}}
 & $Record 'input-attempt' @{kind='quest';questId=$Selection.quest.QuestId;phase=0;x=$button.X;y=$button.Y;missionId=$objective.MissionId;missionCount=$objective.Count}
 Send-FgoFlowTap $Flow ([int][Math]::Round($button.X)) ([int][Math]::Round($button.Y))
}
