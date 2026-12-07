# Estimates are base event points. A common party/support point multiplier
# cancels in the comparison; these are not guaranteed rewards or gear optimization.
function Assert-FgoPointEfficiencySettings($Settings){
 if(-not $Settings.farmBestPointEfficiencyWhilePointLocked){return}
 if($Settings.farmBottomQuestWhilePointLocked -or -not $Settings.clearUnclearedQuestsWhilePointLocked -or -not $Settings.pointMapNavigation -or $Settings.navigationType -cne 'list' -or $Settings.expectedEvent.warId -ne 9208 -or $Settings.expectedEvent.eventId -ne 80639 -or $Settings.expectedQuest){throw 'Point efficiency requires event80639, uncleared-first and no bottom/fixed farming'}
 $table=$Settings.pointEfficiency
 if($table -isnot [Collections.IDictionary] -or $table.Count -ne 3 -or $table.basis -cne 'base-points-common-bonus' -or $table.checkedAt -notmatch '^\d{4}-\d{2}-\d{2}$' -or $table.quests -isnot [array] -or -not $table.quests.Count){throw 'Invalid point efficiency table'}
 $seen=[Collections.Generic.HashSet[int]]::new()
 foreach($row in $table.quests){
  if($row -isnot [Collections.IDictionary] -or $row.Count -ne 5 -or ($row.questId -isnot [int] -and $row.questId -isnot [long]) -or $row.questId -lt 94164100 -or $row.questId -gt 94164199 -or -not $seen.Add([int]$row.questId) -or $row.name -isnot [string] -or [string]::IsNullOrWhiteSpace($row.name) -or ($row.ap -isnot [int] -and $row.ap -isnot [long]) -or $row.ap -le 0 -or $row.ap -gt 1000 -or ($row.basePoints -isnot [int] -and $row.basePoints -isnot [long]) -or $row.basePoints -le 0 -or $row.basePoints -gt 10000000 -or $row.source -isnot [string] -or $row.source -notmatch '^https://[^\s]+$'){throw 'Invalid or duplicate point efficiency quest'}
 }
}
function Test-FgoPointEfficiencyCandidate($Quest){
 return $Quest.WarId -eq 9208 -and $Quest.Type -in @(2,5) -and $Quest.AfterClear -eq 3 -and $Quest.TouchType -eq 1 -and $Quest.DisplayType -eq 1 -and $Quest.PhaseCount -eq 1 -and $Quest.Phase -in @(0,1) -and $Quest.ConsumeType -eq 1 -and $Quest.Cost -gt 0 -and ($Quest.Flags -band 16396) -eq 0 -and $Quest.Name -notmatch '高難易度|超高難易度|チャレンジ|おまけ|ボーナスクエスト'
}
function Get-FgoPointEfficiencyChoice($Candidates,$Settings,[scriptblock]$ReadProgress,$Owner){
 Assert-FgoPointEfficiencySettings $Settings
 if(-not $Settings.farmBestPointEfficiencyWhilePointLocked){throw 'Point efficiency is disabled'}
 $quests=@($Candidates|Where-Object {Test-FgoPointEfficiencyCandidate $_}|Sort-Object Chapter,Priority,QuestId)
 if(-not $quests.Count){return $null}
 if(@($quests.QuestId|Select-Object -Unique).Count -ne $quests.Count){throw 'Duplicate point efficiency candidate'}
 $cleared=@()
 foreach($quest in $quests){
  $p=& $ReadProgress $quest.QuestId
  if($p.QuestId -ne $quest.QuestId -or -not $Owner -or $p.Owner -ne $Owner -or $p.ClearCount -lt 0){throw 'Point efficiency progress identity changed'}
  if($p.ClearCount -eq 0){Assert-FgoEventUnclearedProgress $quest $p $Owner;return @{kind='uncleared';questId=$quest.QuestId;quest=$quest;before=$p;comparison=@();basis='uncleared-first'}}
  if($p.Phase -ne 1 -or $p.ChallengeCount -lt $p.ClearCount){throw 'Point efficiency repeat progress changed'}
  $cleared+=@{quest=$quest;progress=$p}
 }
 $comparison=@(foreach($entry in $cleared){
  $quest=$entry.quest;$rows=@($Settings.pointEfficiency.quests|Where-Object questId -EQ $quest.QuestId)
  if($rows.Count -ne 1){throw "Point efficiency is unknown for quest $($quest.QuestId); no fallback sortie"}
  $row=$rows[0]
  if($row.name -cne $quest.Name -or $row.ap -ne $quest.Cost){throw "Point efficiency identity/AP changed for quest $($quest.QuestId)"}
  @{questId=$quest.QuestId;name=$quest.Name;ap=$quest.Cost;estimatedBasePoints=$row.basePoints;pointsPerAp=([decimal]$row.basePoints/[decimal]$quest.Cost);source=$row.source}
 })
 $ranked=@($comparison|Sort-Object @{Expression={$_.pointsPerAp};Descending=$true},@{Expression={$_.ap}},@{Expression={$_.questId}})
 $winner=$ranked[0];$entry=@($cleared|Where-Object {$_.quest.QuestId -eq $winner.questId})[0]
 return @{kind='point-farm';questId=$winner.questId;quest=$entry.quest;before=$entry.progress;comparison=$ranked;basis=$Settings.pointEfficiency.basis;checkedAt=$Settings.pointEfficiency.checkedAt}
}
function Assert-FgoPointEfficiencyPlanSame($Current,$Before){
 foreach($key in @('kind','questId','basis','checkedAt')){if($Current.$key -cne $Before.$key){throw 'The best point/AP quest changed before input'}}
 if(@($Current.comparison).Count -ne @($Before.comparison).Count){throw 'Point/AP comparison candidates changed before input'}
 for($i=0;$i -lt @($Before.comparison).Count;$i++){
  foreach($key in @('questId','name','ap','estimatedBasePoints','pointsPerAp','source')){if($Current.comparison[$i].$key -cne $Before.comparison[$i].$key){throw 'Point/AP comparison changed before input'}}
 }
}
