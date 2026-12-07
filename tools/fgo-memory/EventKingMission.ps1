# No.8 starts with sparse server records. Unknown counters stay unknown until
# an idle, owned mission row proves zero twice. The optimizer receives an
# explicitly derived copy; native counter presence is never claimed.
function Assert-FgoKingMissionSession($Flow,$Saved){
 if($Saved.target.versionCode -ne 503){throw 'Unsupported king mission session'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'King mission belongs to another session'}}
}
function Assert-FgoKingMissionPrerequisites($Flow,$Expected,[ulong]$Owner){
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or -not $Owner){throw 'Unsupported king mission context'}
 Assert-FgoEventMapRuntime $Flow;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9206,80632)) $Expected
 $gate=$Flow.reader.ReadEventProgress(94162311);$release=$Flow.reader.ReadEventProgress(94162310)
 if($gate.Owner -ne $Owner -or $gate.QuestId -ne 94162311 -or $gate.Phase -ne 0 -or $gate.ClearCount -ne 0 -or $gate.ChallengeCount -ne 0 -or $gate.Status -ne 0 -or $release.Owner -ne $Owner -or $release.QuestId -ne 94162310 -or $release.Phase -ne 5 -or $release.ClearCount -ne 1 -or $release.ChallengeCount -ne 5 -or $release.Status -ne 0){throw 'King mission release or eleventh-act progress changed'}
}
function Assert-FgoKingMissionZeroBaseline($Baseline){
 $row=$Baseline.row
 if($Baseline.source -cne 'owned-king-mission-row-zero-twice' -or $row.Id -ne 80632008 -or $row.EventId -ne 80632 -or $row.Number -ne 8 -or $row.Status -ne 2 -or $row.Target -ne 5 -or $row.Progress -ne 0 -or -not $row.Root -or -not $row.Manager -or -not $row.Row -or -not $row.Entity){throw 'King mission has no owned zero baseline'}
 foreach($id in @(94162806,94162808)){
  $o=$Baseline.objectives[[string]$id]
  if($o.MissionId -ne 80632008 -or $o.QuestId -ne $id -or $o.GateQuestId -ne 94162311 -or $o.Target -ne 5 -or $o.Count -ne -1 -or $o.CounterPresent -or $o.UserCounter -ne 0 -or $o.ConditionId -ne 80632021 -or $o.DetailId -ne 80632028 -or -not $o.Owner -or -not $o.Condition -or -not $o.Detail -or -not $o.GateEntity -or -not $o.QuestEntity -or -not $o.SpotEntity -or -not $o.EnemySourceSignature){throw 'King zero baseline lost its typed objective'}
 }
 if($Baseline.objectives['94162806'].Owner -ne $Baseline.objectives['94162808'].Owner -or $Baseline.row.Entity -ne $Baseline.missionEntity){throw 'King zero baseline changed its native owner'}
}
function New-FgoKingMissionZeroBaseline($Flow,$Expected,[scriptblock]$CheckLimit={}){
 $last=$null;$capturedTarget=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$capturedTarget[$key]=$Flow.target.$key}
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoEventMapRuntime $Flow
  $objectives=@{};foreach($id in @(94162806,94162808)){$objectives[[string]$id]=$Flow.reader.ReadEventKingMissionObjective(9206,80632,$id)}
  $rows=@($Flow.reader.ReadEventMissions(9206,80632)|Where-Object Id -eq 80632008)
  if($rows.Count -ne 1){throw 'King zero row is missing or ambiguous'}
  Assert-FgoMissionIdle $Flow $rows[0].Root
  $result=@{source='owned-king-mission-row-zero-twice';row=$rows[0];missionEntity=$rows[0].Entity;objectives=$objectives;target=$capturedTarget}
  Assert-FgoKingMissionZeroBaseline $result;Assert-FgoKingMissionSession $Flow $result
  Assert-FgoKingMissionPrerequisites $Flow $Expected $objectives['94162808'].Owner
  foreach($id in @(94162806,94162808)){
   $p=$Flow.reader.ReadEventProgress($id)
   if($p.Owner -ne $objectives[[string]$id].Owner -or $p.QuestId -ne $id -or $p.Phase -ne 0 -or $p.ClearCount -ne 0 -or $p.ChallengeCount -ne 0 -or $p.Status -ne 0){throw 'King zero baseline requires unstarted candidate quests'}
  }
  $signature=$result|ConvertTo-Json -Depth 7 -Compress
  if($last -and $last -cne $signature){throw 'King zero baseline changed between reads'};$last=$signature
  if($pass -eq 0){Start-Sleep -Milliseconds 250}
 }
 return $result
}
function Read-FgoKingMissionObjective($Flow,$Expected,$Baseline,[int]$QuestId=94162808){
 Assert-FgoEventMapRuntime $Flow
 $native=$Flow.reader.ReadEventKingMissionObjective(9206,80632,$QuestId)
 Assert-FgoKingMissionPrerequisites $Flow $Expected $native.Owner
 $resolved=$native|ConvertTo-Json -Depth 5|ConvertFrom-Json -AsHashtable
 if($native.CounterPresent){if($native.Count -lt 0){throw 'Invalid king mission counter'};$resolved.CounterProof='native-owned-counter';return $resolved}
 if($native.Count -ne -1 -or $native.UserCounter -ne 0){throw 'Unknown king counter has inconsistent native presence'}
 Assert-FgoKingMissionZeroBaseline $Baseline;Assert-FgoKingMissionSession $Flow $Baseline
 Assert-FgoEventMissionObjectiveSame $Baseline.objectives[[string]$QuestId] $native
 foreach($id in @(94162806,94162808)){
  $p=$Flow.reader.ReadEventProgress($id)
  if($p.Owner -ne $native.Owner -or $p.QuestId -ne $id -or $p.Phase -ne 0 -or $p.ClearCount -ne 0 -or $p.ChallengeCount -ne 0 -or $p.Status -notin @(0,16) -or ($id -ne $QuestId -and $p.Status -ne 0)){throw 'Sparse king zero no longer matches candidate progress'}
 }
 $resolved.Count=0;$resolved.CounterProof='owned-king-mission-row-zero-twice';return $resolved
}
function Read-FgoKingMissionEfficiencyPlan($Flow,$Expected,$Baseline,$Objective){
 $verified=Read-FgoKingMissionObjective $Flow $Expected $Baseline $Objective.QuestId
 Assert-FgoEventMissionObjectiveSame $Objective $verified
 if($verified.Count -ne $Objective.Count){throw 'King optimizer objective changed'}
 $source=$Flow.reader.ReadEventMissionEfficiencySource(9206,80632)
 $primary=@($source.Objectives|Where-Object MissionId -eq 80632008)
 if($source.Owner -ne $verified.Owner -or $primary.Count -ne 1 -or $primary[0].ConditionId -ne $verified.ConditionId -or $primary[0].Condition -ne $verified.Condition -or $primary[0].DetailId -ne $verified.DetailId -or $primary[0].Target -ne 5 -or $primary[0].CounterPresent -ne $verified.CounterPresent -or ($primary[0].CounterPresent -and $primary[0].Count -ne $verified.Count)){throw 'King optimizer native source changed'}
 # Adapt only this proven sparse zero for the pure calculator. Preserve the
 # native absence and its provenance in the returned plan.
 $planning=$source|ConvertTo-Json -Depth 12|ConvertFrom-Json -AsHashtable
 if(-not $verified.CounterPresent){
  if($verified.Count -ne 0 -or $verified.CounterProof -cne 'owned-king-mission-row-zero-twice' -or $primary[0].Count -ne -1 -or $primary[0].Counter -ne 0){throw 'King optimizer cannot derive this missing counter'}
  $derived=@($planning.Objectives|Where-Object MissionId -eq 80632008)[0];$derived.CounterPresent=$true;$derived.Count=0
 }
 $cache=Get-Content -LiteralPath (Join-Path $Flow.repo 'presets/fgo-event/data/eigetsu-revival-mission-enemies.json') -Raw|ConvertFrom-Json -AsHashtable
 $plan=Get-FgoEventMissionEfficiencyPlan $planning $cache @(80632008)
 $plan.nativeCounterPresent=$verified.CounterPresent;$plan.counterProof=$verified.CounterProof;$plan.count=$verified.Count
 return $plan
}
function Assert-FgoKingMissionEfficientQuest($Flow,$Expected,$Baseline,$Objective){
 $plan=Read-FgoKingMissionEfficiencyPlan $Flow $Expected $Baseline $Objective
 if($plan.questId -ne $Objective.QuestId){throw "Most efficient king quest is $($plan.questId); its execution profile needs support. No lower-ranked sortie was selected."}
 $rank=@($plan.rankings|Where-Object questId -eq $Objective.QuestId)
 if($rank.Count -ne 1 -or $rank[0].gains['80632008'] -ne 1 -or $rank[0].ap -ne 40){throw 'King route requires exactly one credited enemy per ordinary AP40 run'}
 return $plan
}
