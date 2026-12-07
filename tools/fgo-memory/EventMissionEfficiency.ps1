# Compare native availability/progress with pinned primary wave data. Enemy
# preview rows describe types; only actual stage entries count as kills.
if(-not ('FgoMissionEfficiencyPlanner' -as [type])){Add-Type -Path (Join-Path $PSScriptRoot 'MissionEfficiencyPlanner.cs')}
function Get-FgoEventMissionEfficiencyPlan($Source,$Cache,[int[]]$RequiredMissionIds){
 if($Source.WarId -ne 9206 -or $Source.EventId -ne 80632 -or -not $Source.Owner -or $Cache.schemaVersion -ne 1 -or $Cache.warId -ne 9206 -or $Cache.eventId -ne 80632 -or $Cache.region -cne 'JP' -or -not $RequiredMissionIds.Count){throw 'Unsupported mission optimization source'}
 $missions=[Collections.Generic.List[FgoMissionEfficiencyPlanner+Mission]]::new();$known=@{};$missing=@()
 foreach($o in $Source.Objectives){
  if($known.ContainsKey([int]$o.MissionId)){throw 'Duplicate mission optimization objective'};$known[[int]$o.MissionId]=$o
  if(-not $o.CounterPresent){$missing+=,[int]$o.MissionId;continue}
  if($o.Count -lt 0 -or $o.Target -lt 1){throw 'Invalid mission optimization counter'}
  $m=[FgoMissionEfficiencyPlanner+Mission]::new();$m.Id=$o.MissionId;$m.Remaining=[Math]::Max(0,$o.Target-$o.Count);$m.Required=$o.MissionId -in $RequiredMissionIds;$missions.Add($m)
 }
 foreach($id in $RequiredMissionIds){if(-not $known.ContainsKey($id) -or -not $known[$id].CounterPresent){throw 'Required mission optimization counter is unknown'}}
 $remainingRequired=@($missions|Where-Object {$_.Required -and $_.Remaining -gt 0})
 if(-not $remainingRequired.Count){return @{questId=0;totalAp=0;rankings=@();missingOptionalCounters=$missing;basis='required-missions-already-complete'}}
 $quests=[Collections.Generic.List[FgoMissionEfficiencyPlanner+Quest]]::new();$gainsByQuest=@{};$names=@{};$excluded=@();$questIds=@{}
 foreach($q in $Source.Quests){
  if($questIds.ContainsKey([int]$q.QuestId)){throw 'Duplicate mission optimization quest'};$questIds[[int]$q.QuestId]=$true
  $reason=$null
  if($q.TouchType -ne 1 -or $q.DisplayType -ne 1 -or $q.SpotTouch -ne 1 -or $q.SpotDisplay -ne 1 -or -not $q.CurrentLayer){$reason='locked-hidden-or-other-layer'}
  elseif($q.Type -ne 5 -or $q.AfterClear -notin @(1,3) -or $q.PhaseCount -ne 1 -or $q.ConsumeType -ne 1 -or ($q.Flags -band 16396) -ne 0){$reason='unsupported-quest-kind-or-resource'}
  elseif($q.Progress.Owner -ne $Source.Owner -or $q.Progress.QuestId -ne $q.QuestId){throw 'Foreign mission optimization progress'}
  elseif($q.Progress.Status -ne 0 -or $q.Progress.ChallengeCount -ne $q.Progress.ClearCount){$reason='unfinished-attempt'}
  elseif(($q.AfterClear -eq 1 -and ($q.Progress.ClearCount -ne 0 -or $q.Phase -ne 0)) -or ($q.AfterClear -eq 3 -and $q.Phase -ne $(if($q.Progress.ClearCount){1}else{0}))){$reason='completed-one-off-or-phase-mismatch'}
  $native=@($Source.Enemies|Where-Object QuestId -eq $q.QuestId)
  if(-not $reason -and -not @($native|Where-Object {$_.ImpossibleKill -eq 0 -and @($_.MissionIds|Where-Object {$_ -in $RequiredMissionIds}).Count}).Count){$reason='no-required-mission-progress'}
  if($reason){$excluded+=@{questId=$q.QuestId;reason=$reason};continue}
  $profiles=@($Cache.quests|Where-Object questId -eq $q.QuestId)
  if($profiles.Count -ne 1){throw "Missing or duplicate enemy wave profile for quest $($q.QuestId); no inferior fallback"};$profile=$profiles[0]
  if($profile.warId -ne 9206 -or $profile.spotId -ne $q.SpotId -or $profile.phase -ne 1 -or $profile.cost -ne $q.Cost -or $profile.consumeType -cne 'ap' -or $profile.type -cne 'event' -or $profile.afterClear -cne $(if($q.AfterClear -eq 3){'repeatLast'}else{'close'}) -or @($profile.availableEnemyHashes).Count -ne 1 -or $profile.enemyHash -cne $profile.availableEnemyHashes[0] -or @($profile.enemies).Count -lt 1 -or @($profile.enemies).Count -gt 128){throw 'Enemy wave profile disagrees with the native quest or has unmodelled variants'}
  if($profile.deckCounts -isnot [Collections.IDictionary] -or @($profile.deckCounts.Keys).Count -ne 1 -or -not $profile.deckCounts.Contains('enemy') -or $profile.deckCounts.enemy -ne @($profile.enemies).Count){throw 'Enemy profile has missing, summoned, shifted or unknown decks'}
  $gains=[Collections.Generic.Dictionary[int,int]]::new();$enemyKeys=@{}
  foreach($enemy in $profile.enemies){
   $key="$($enemy.wave)/$($enemy.uniqueId)";if($enemy.wave -lt 1 -or $enemy.uniqueId -lt 1 -or $enemyKeys.ContainsKey($key)){throw 'Duplicate or invalid enemy wave entry'};$enemyKeys[$key]=$true
   $keys=if($enemy.script -is [Collections.IDictionary]){@($enemy.script.Keys)}else{@($enemy.script.PSObject.Properties.Name)}
   if(@($keys|Where-Object {$_ -cnotin @('appear','billBoardGroup')}).Count){throw 'Conditional or summoned enemy needs an explicit credit model'}
   if($keys -contains 'appear' -and ($enemy.script.appear -isnot [bool] -or -not $enemy.script.appear)){throw 'Conditional enemy appearance needs an explicit credit model'}
   if($keys -contains 'billBoardGroup' -and ($enemy.script.billBoardGroup -isnot [int] -and $enemy.script.billBoardGroup -isnot [long] -or $enemy.script.billBoardGroup -lt 0)){throw 'Invalid enemy display group'}
   $matches=@($native|Where-Object ServantId -eq $enemy.servantId)
   if(-not $matches.Count -or @($matches|Where-Object DisplayType -ne 1).Count){throw 'Wave enemy is missing from the native mission preview'}
   $signatures=@($matches|ForEach-Object {"$($_.ImpossibleKill)/"+(@($_.MissionIds|Sort-Object) -join ',')}|Sort-Object -Unique)
   if($signatures.Count -ne 1){throw 'Enemy has ambiguous native mission credits'}
   if($matches[0].ImpossibleKill -ne 0){continue}
   foreach($id in $matches[0].MissionIds){if(-not $known.ContainsKey([int]$id)){continue};if(-not $gains.ContainsKey([int]$id)){$gains[[int]$id]=0};$gains[[int]$id]++}
  }
  if(-not @($remainingRequired|Where-Object {$gains.ContainsKey($_.Id) -and $gains[$_.Id] -gt 0}).Count){throw 'Native preview and actual wave have different required mission credits'}
  $candidate=[FgoMissionEfficiencyPlanner+Quest]::new();$candidate.Id=$q.QuestId;$candidate.Ap=$q.Cost;$candidate.MaxRuns=if($q.AfterClear -eq 1){1}else{-1};$candidate.Cleared=$q.Progress.ClearCount -gt 0;$candidate.Gains=$gains;$quests.Add($candidate);$gainsByQuest[[int]$q.QuestId]=$gains;$names[[int]$q.QuestId]=$q.Name
 }
 $result=[FgoMissionEfficiencyPlanner]::Calculate($missions.ToArray(),$quests.ToArray())
 $rankings=@(foreach($r in $result.Rankings){$credits=@{};foreach($entry in $gainsByQuest[$r.QuestId].GetEnumerator()){$credits[[string]$entry.Key]=$entry.Value};@{questId=$r.QuestId;name=$names[$r.QuestId];ap=$r.Ap;totalAp=$r.TotalAp;totalRuns=$r.TotalRuns;soloRuns=$r.SoloRuns;bonusCompletions=$r.BonusCompletions;bonusScore=$r.BonusScore;cleared=$r.Cleared;gains=$credits}})
 return @{questId=$result.QuestId;totalAp=$result.TotalAp;rankings=$rankings;states=$result.States;basis=$result.Basis;bonusScope='known-native-counter-targets-not-reward-or-unlock';missingOptionalCounters=$missing;excluded=$excluded;requiredMissionIds=$RequiredMissionIds;owner=$Source.Owner}
}
function Read-FgoEventMissionEfficiencyPlan($Flow,$Expected,$Objective){
 Assert-FgoEventMapRuntime $Flow
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Flow.target.versionCode -ne 503){throw 'Unsupported mission optimizer runtime'}
 Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9206,80632)) $Expected
 $source=$Flow.reader.ReadEventMissionEfficiencySource(9206,80632)
 $primary=@($source.Objectives|Where-Object MissionId -eq $Objective.MissionId)
 if($source.Owner -ne $Objective.Owner -or $primary.Count -ne 1 -or -not $primary[0].CounterPresent -or $primary[0].Count -ne $Objective.Count -or $primary[0].Target -ne $Objective.Target -or $primary[0].ConditionId -ne $Objective.ConditionId -or $primary[0].DetailId -ne $Objective.DetailId -or $primary[0].Condition -ne $Objective.Condition){throw 'Mission optimization objective changed'}
 $cache=Get-Content -LiteralPath (Join-Path $Flow.repo 'presets/fgo-event/data/eigetsu-revival-mission-enemies.json') -Raw|ConvertFrom-Json -AsHashtable
 return Get-FgoEventMissionEfficiencyPlan $source $cache @([int]$Objective.MissionId)
}
function Assert-FgoEventMissionEfficientQuest($Flow,$Expected,$Objective){
 $plan=Read-FgoEventMissionEfficiencyPlan $Flow $Expected $Objective
 if($plan.questId -ne $Objective.QuestId){throw "Most efficient quest is $($plan.questId); its execution profile needs support. No lower-ranked sortie was selected."}
 return $plan
}
