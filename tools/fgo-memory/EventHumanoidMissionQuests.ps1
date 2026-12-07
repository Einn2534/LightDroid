function Get-FgoHumanoidMissionQuestSelection($Terminal,$Expected,$Objective,[scriptblock]$ReadProgress,$Gate=$null){
 if(-not $Objective -or $Objective.WarId -ne $Expected.warId -or $Objective.EventId -ne $Expected.eventId -or $Objective.Count -lt 0 -or $Objective.Count -ge $Objective.Target){return $null}
 if($Objective.MissionId -ne 80632007){throw 'Unsupported humanoid mission identity'}
 $humanoid=$true
 if($humanoid){if($Objective.QuestId -ne 94162804 -or $Objective.Target -ne 10 -or $Objective.GateQuestId -ne 94162309 -or -not $Objective.EnemySourceSignature){throw 'Unsupported humanoid mission quest profile'}}
 if(-not $Terminal.Terminal.InputEnabled -or $Terminal.WarId -ne $Expected.warId -or $Terminal.EventId -ne $Expected.eventId){throw 'Required mission quest list is not owned'}
 $mains=@{WarId=$Terminal.WarId;EventId=$Terminal.EventId;Terminal=$Terminal.Terminal;Quests=@($Terminal.Quests|Where-Object Type -eq 1)}
 if(Get-FgoEventNextQuest $mains $Expected.warId){throw 'Main quest is already playable; no required mission sortie'}
 if($humanoid){
  if(-not $Gate){$Gate=@($Terminal.Quests|Where-Object {$_.QuestId -eq 94162309 -and $_.TouchType -eq 0 -and $_.DisplayType -eq 2 -and $_.UnlockMessage -cmatch '^ミッションNo\.7達成(?:\r?\n|$)'})}
  if(@($Gate).Count -ne 1 -or $Gate.QuestId -ne 94162309 -or $Gate.Phase -ne 0 -or $Gate.Row.Entity -ne $Objective.GateEntity -or $Gate.TouchType -ne 0 -or $Gate.DisplayType -ne 2 -or ($Gate.UnlockMessage -cnotmatch '^ミッションNo\.7達成(?:\r?\n|$)') -or ($Gate.RequiredMissionId -and $Gate.RequiredMissionId -ne 80632007)){throw 'Humanoid mission has no exact ninth-act unlock gate'}
  $gp=& $ReadProgress 94162309;$release=& $ReadProgress 94162308
  if($gp.Owner -ne $Objective.Owner -or $gp.QuestId -ne 94162309 -or $gp.Phase -ne 0 -or $gp.ClearCount -ne 0 -or $gp.ChallengeCount -ne 0 -or $release.Owner -ne $Objective.Owner -or $release.QuestId -ne 94162308 -or $release.Phase -ne 4 -or $release.ClearCount -ne 1 -or $release.ChallengeCount -ne 4){throw 'Humanoid mission release or main progress changed'}
 }
 $rows=@($Terminal.Quests|Where-Object QuestId -eq $Objective.QuestId)
 if($rows.Count -ne 1){throw 'Required mission target quest is absent or ambiguous'}
 $row=$rows[0]
 if($row.Type -ne 5 -or $row.AfterClear -ne 3 -or $row.Phase -notin @(0,1) -or $row.PhaseCount -ne 1 -or $row.TouchType -ne 1 -or $row.DisplayType -ne 1 -or ($row.Flags -band 16396) -ne 0 -or $row.ConsumeType -ne 1 -or $row.Cost -ne $(if($humanoid){40}else{30}) -or $row.Row.Entity -ne $Objective.QuestEntity){throw 'Required mission quest source changed'}
 $before=& $ReadProgress $row.QuestId
 if($before.Owner -ne $Objective.Owner -or $before.QuestId -ne $row.QuestId -or $before.ClearCount -lt 0 -or $before.ChallengeCount -ne $before.ClearCount -or $before.Status -ne 0 -or $before.Phase -ne $(if($before.ClearCount){1}else{0})){throw 'Required mission quest has an incomplete or foreign sortie'}
 $copy=@{};foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost','Row','UnlockMessage')){$copy[$key]=$row.$key}
 $copy.Phase=0
 if($before.ClearCount -gt 0){$copy.RepeatProgress=$before;Assert-FgoEventRepeatProgress $copy $before $before}else{Assert-FgoEventUnclearedProgress $row $before $Objective.Owner}
 return @{kind='mission-required';quest=$copy;listQuest=$row;before=$before;objective=$Objective;pointGate=$null;gate=$Gate}
}
function Confirm-FgoHumanoidMissionQuestPending($Flow,$Expected,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 Assert-FgoHumanoidMissionPending $Pending;Assert-FgoHumanoidMissionSession $Flow $Pending
 $old=$Pending.objective;$before=$Pending.before
 if($Pending.kind -cne 'mission-required' -or $old.MissionId -ne 80632007 -or $old.QuestId -ne 94162804 -or $old.GateQuestId -ne 94162309 -or $old.Target -ne 10 -or $old.Count -lt 0 -or $old.Count -ge 10 -or -not $old.Owner -or $before.Owner -ne $old.Owner -or $before.QuestId -ne 94162804 -or $before.ClearCount -lt 0 -or $before.ClearCount -ne $before.ChallengeCount -or $before.Status -ne 0 -or $before.Phase -ne $(if($before.ClearCount){1}else{0})){throw 'Humanoid mission completion has no supported saved sortie'}
 $last=$null;$lastQuest=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoEventMapRuntime $Flow
  $current=Read-FgoEventMissionObjectiveSource $Flow $Expected 80632007;Assert-FgoEventMissionObjectiveSame $old $current
  $quest=Read-FgoEventProgress $Flow 94162804 $CheckLimit
  if(-not $current.CounterPresent -or $current.Count -ne ($old.Count+1) -or $quest.Owner -ne $old.Owner -or $quest.QuestId -ne 94162804 -or $quest.Phase -ne 1 -or $quest.ClearCount -ne ($before.ClearCount+1) -or $quest.ChallengeCount -ne ($before.ChallengeCount+1) -or $quest.Status -ne 0){throw 'Humanoid mission lacks its single eligible servant and single-clear increment'}
  if($last){Assert-FgoEventMissionObjectiveSame $last $current;if($last.Count -ne $current.Count -or $last.UserCounter -ne $current.UserCounter){throw 'Humanoid mission current counter changed'};foreach($k in @('Owner','QuestId','Entity','Phase','ClearCount','ChallengeCount','Status')){if($lastQuest.$k -ne $quest.$k){throw 'Humanoid mission current quest changed'}}}
  $last=$current;$lastQuest=$quest;Start-Sleep -Milliseconds 250
 }
 & $Record 'mission-quest-progress-confirmed' @{missionId=80632007;count=$current.Count;target=10;questId=94162804;objective=$current;after=$quest;proof='same-owned-humanoid-servant-counter-and-single-quest-clear-increment-twice';inputSent=0}
}
function Assert-FgoHumanoidMissionSession($Flow,$Saved){
 if($Saved.target.versionCode -ne 503){throw 'Humanoid mission session is unsupported'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Humanoid mission belongs to another session'}}
}
function Assert-FgoHumanoidMissionPending($Saved){
 $o=$Saved.objective;$b=$Saved.before
 if($Saved.kind -cne 'mission-required' -or $o.MissionId -ne 80632007 -or $o.QuestId -ne 94162804 -or $o.GateQuestId -ne 94162309 -or $o.Target -ne 10 -or $o.Count -lt 0 -or $o.Count -ge 10 -or -not $o.CounterPresent -or -not $o.Owner -or -not $o.EnemySourceSignature -or $b.Owner -ne $o.Owner -or $b.QuestId -ne 94162804 -or $b.ClearCount -lt 0 -or $b.ChallengeCount -ne $b.ClearCount -or $b.Status -ne 0 -or $b.Phase -ne $(if($b.ClearCount){1}else{0})){throw 'Humanoid mission has no supported saved sortie'}
}
function Assert-FgoHumanoidMissionSortieStillNeeded($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={}){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;Assert-FgoHumanoidMissionPending $Saved;Assert-FgoHumanoidMissionSession $Flow $Saved
 Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 $o=$Flow.reader.ReadEventHumanoidMissionObjective([int]$Expected.warId,[int]$Expected.eventId);Assert-FgoEventMissionObjectiveSame $Saved.objective $o
 if($o.Count -ne $Saved.objective.Count -or $o.Count -ge 10){throw 'Humanoid sortie is no longer needed'}
 $p=$Flow.reader.ReadEventProgress(94162804)
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount')){if($p.$key -ne $Saved.before.$key){throw 'Humanoid sortie progress changed'}}
 if($p.Status -notin @(0,16)){throw 'Humanoid sortie has an unsupported prepared state'}
 $gate=$Flow.reader.ReadEventProgress(94162309);$release=$Flow.reader.ReadEventProgress(94162308)
 if($gate.Owner -ne $o.Owner -or $gate.Phase -ne 0 -or $gate.ClearCount -ne 0 -or $gate.ChallengeCount -ne 0 -or $gate.Status -ne 0 -or $release.Owner -ne $o.Owner -or $release.Phase -ne 4 -or $release.ClearCount -ne 1 -or $release.ChallengeCount -ne 4 -or $release.Status -ne 0){throw 'Humanoid sortie prerequisites changed'}
}
function Open-FgoHumanoidMissionQuest($Flow,$Expected,$Selection,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 $saved=@{kind='mission-required';objective=$Selection.objective;before=$Selection.before;target=$Selection.target};$previous=$null
 for($pass=0;$pass -lt 2;$pass++){
  Assert-FgoHumanoidMissionSortieStillNeeded $Flow $Expected $saved $CheckLimit
  $null=Assert-FgoEventMissionEfficientQuest $Flow $Expected $Selection.objective
  $t=$Flow.reader.ReadEventMapQuestList();$fresh=Get-FgoHumanoidMissionQuestSelection $t $Expected $Selection.objective {param($id)$Flow.reader.ReadEventProgress($id)} $Selection.gate
  if(-not $fresh){throw 'Humanoid quest selection is no longer needed'}
  Assert-FgoEventQuestSame $fresh.listQuest $Selection.listQuest -AllowViewRebuild
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($fresh.before.$key -ne $Selection.before.$key){throw 'Humanoid row progress changed'}}
  if($previous){Assert-FgoEventQuestSame $fresh.listQuest $previous.listQuest}
  $button=$fresh.listQuest.Row.Button;$ui=Read-FgoFlowSnapshot $Flow
  if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $t.Terminal.Root -or -not $button.FullyVisible){throw 'Humanoid row is not stably visible'}
  Assert-FgoWidgetUncovered $ui $button;Assert-FgoFlowInputTarget $Flow;$previous=$fresh
 }
 if($Preview){return @{status='preview';questId=94162804;missionCount=$Selection.objective.Count;x=$button.X;y=$button.Y;inputSent=0}}
 & $CheckLimit;Assert-FgoFlowInputTarget $Flow;& $Record 'input-attempt' @{kind='quest';questId=94162804;phase=0;x=$button.X;y=$button.Y;missionId=80632007;missionCount=$Selection.objective.Count};Send-FgoFlowTap $Flow ([int][Math]::Round($button.X)) ([int][Math]::Round($button.Y))
}


