# The eighth act needs one first clear from EACH of two distinct groups.
function Get-FgoLaterDefenseGateMessage {return "浅草の迎撃戦1つ`n＆川崎大師か六郷大橋の迎撃戦1つクリアで開放"}
function Assert-FgoLaterDefenseProfileSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Later defense profile is absent'}
 foreach($key in @('WarId','EventId','Target','GateQuestId','PreviousQuestId','MainPreviousQuestId','GroupMaster','ReleaseMaster','QuestMaster','PhaseMaster','GateEntity','PreviousEntity','MainPreviousEntity')){if($Before.$key -ne $After.$key){throw "Later defense source changed: $key"}}
 if(($Before.GroupIds -join '/') -cne '94162302/94162303' -or ($After.GroupIds -join '/') -cne '94162302/94162303' -or @($Before.Members).Count -ne 4 -or @($After.Members).Count -ne 4 -or @($Before.GateReleases).Count -ne 4 -or ($Before.GateReleases -join '/') -cne ($After.GateReleases -join '/')){throw 'Later defense source membership changed'}
 for($i=0;$i -lt 4;$i++){foreach($key in @('QuestId','SpotId','GroupId','GiftId','Name','QuestEntity','SpotEntity','GroupEntity','PhaseEntity','ReleaseQuest','ReleaseTime')){if($Before.Members[$i].$key -cne $After.Members[$i].$key){throw 'Later defense member source changed'}}}
}
function Assert-FgoLaterDefenseContext($Context){
 $p=$Context.profile
 if($p.WarId -ne 9206 -or $p.EventId -ne 80632 -or $p.Target -ne 2 -or $p.GateQuestId -ne 94162308 -or $p.PreviousQuestId -ne 94162404 -or $p.MainPreviousQuestId -ne 94162307 -or ($p.GroupIds -join '/') -cne '94162302/94162303' -or @($p.Members).Count -ne 4 -or @($Context.progress).Count -ne 4 -or -not $Context.owner){throw 'Unsupported later defense context'}
 $counts=@(0,0)
 for($i=0;$i -lt 4;$i++){
  $m=$p.Members[$i];$v=$Context.progress[$i];$group=[int][Math]::Floor($i/2)
  if($m.QuestId -ne 94162504+$i -or $m.GroupId -ne 94162302+$group -or $v.QuestId -ne $m.QuestId -or $v.Owner -ne $Context.owner){throw 'Later defense member order or owner changed'}
  if($v.Phase -eq 1 -and $v.ClearCount -eq 1 -and $v.ChallengeCount -eq 1 -and $v.Status -eq 0){$counts[$group]++}
  elseif($v.Phase -ne 0 -or $v.ClearCount -ne 0 -or $v.ChallengeCount -ne 0 -or $v.Status -notin @(0,16)){throw 'Later defense has an incomplete or repeated sortie'}
 }
 if($counts[0] -gt 1 -or $counts[1] -gt 1 -or ($Context.counts -join '/') -cne ($counts -join '/') -or $Context.count -ne ($counts[0]+$counts[1])){throw 'Later defense quotas require one distinct first clear per group'}
}
function Read-FgoLaterDefenseContext($Flow,$Expected,[scriptblock]$CheckLimit={},[int]$PreparedQuestId=0,[switch]$SingleRead){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632){throw 'Unsupported later defense event'}
 $profile=$Flow.reader.ReadLaterDefenseGroupsProfile(9206,80632);$progress=@();$owner=0;$counts=@(0,0)
 foreach($member in $profile.Members){
  & $CheckLimit;$v=if($SingleRead){$Flow.reader.ReadEventProgress([int]$member.QuestId)}else{Read-FgoEventProgress $Flow ([int]$member.QuestId) $CheckLimit}
  if(-not $v.Owner -or ($owner -and $v.Owner -ne $owner) -or $v.QuestId -ne $member.QuestId){throw 'Later defense belongs to another user'};$owner=$v.Owner
  if($v.Phase -eq 1 -and $v.ClearCount -eq 1 -and $v.ChallengeCount -eq 1 -and $v.Status -eq 0){$counts[$member.GroupId-94162302]++}
  elseif($v.Phase -eq 0 -and $v.ClearCount -eq 0 -and $v.ChallengeCount -eq 0 -and ($v.Status -eq 0 -or ($PreparedQuestId -eq $member.QuestId -and $v.Status -eq 16))){}
  else{throw 'Later defense has an incomplete or unsupported sortie'}
  $progress+=,$v
 }
 $prerequisites=@()
 foreach($id in @(94162404,94162307,94162308)){
  & $CheckLimit;$v=if($SingleRead){$Flow.reader.ReadEventProgress($id)}else{Read-FgoEventProgress $Flow $id $CheckLimit}
  $phase=if($id -eq 94162308){0}else{2};$clear=if($id -eq 94162308){0}else{1}
  if($v.Owner -ne $owner -or $v.QuestId -ne $id -or $v.Phase -ne $phase -or $v.ClearCount -ne $clear -or $v.ChallengeCount -ne $phase -or $v.Status -ne 0){throw 'Later defense prerequisite or gate changed'}
  $prerequisites+=,$v
 }
 $c=@{profile=$profile;owner=$owner;counts=$counts;count=($counts[0]+$counts[1]);progress=$progress;prerequisites=$prerequisites};Assert-FgoLaterDefenseContext $c;return $c
}
function Assert-FgoLaterDefenseContextSame($Before,$After,[int]$ChangingQuestId=0){
 Assert-FgoLaterDefenseContext $Before;Assert-FgoLaterDefenseContext $After;Assert-FgoLaterDefenseProfileSame $Before.profile $After.profile
 if($Before.owner -ne $After.owner -or (-not $ChangingQuestId -and ($Before.counts -join '/') -cne ($After.counts -join '/')) -or @($Before.prerequisites).Count -ne 3 -or @($After.prerequisites).Count -ne 3){throw 'Later defense count or owner changed'}
 for($i=0;$i -lt 3;$i++){foreach($key in @('Owner','QuestId','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.prerequisites[$i].$key -ne $After.prerequisites[$i].$key){throw 'Later defense prerequisite progress changed'}}}
 for($i=0;$i -lt 4;$i++){
  if($Before.progress[$i].QuestId -eq $ChangingQuestId){continue}
  foreach($key in @('Owner','QuestId','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.progress[$i].$key -ne $After.progress[$i].$key){throw 'Another later defense progress changed'}}
 }
}
function Get-FgoLaterDefenseMember($Context){
 Assert-FgoLaterDefenseContext $Context
 if(@($Context.progress|Where-Object Status -ne 0).Count){throw 'Later defense already has a prepared sortie'}
 for($group=0;$group -lt 2;$group++){
  if($Context.counts[$group] -eq 1){continue}
  for($i=$group*2;$i -lt ($group*2+2);$i++){if($Context.progress[$i].Phase -eq 0){return $Context.profile.Members[$i]}}
 }
 return $null
}
function Get-FgoLaterDefenseQuestSelection($Terminal,$Expected,$Context,$Member){
 if(-not $Member -or $Member.QuestId -ne (Get-FgoLaterDefenseMember $Context).QuestId){throw 'Later defense selection is unnecessary or not canonical'}
 if($Terminal.WarId -ne $Expected.warId -or $Terminal.EventId -ne $Expected.eventId -or -not $Terminal.Terminal.InputEnabled){throw 'Later defense quest list is not ready'}
 # Asakusa has two sibling defense rows; only the needed canonical row may run.
 $mains=@($Terminal.Quests|Where-Object Type -eq 1);if(Get-FgoEventNextQuest @{WarId=$Terminal.WarId;EventId=$Terminal.EventId;Terminal=$Terminal.Terminal;Quests=$mains} $Expected.warId){throw 'A main quest is already playable'}
 $rows=@($Terminal.Quests|Where-Object QuestId -eq $Member.QuestId);if($rows.Count -ne 1){throw 'Later defense quest is absent or ambiguous'};$q=$rows[0]
 if($q.Row.Entity -ne $Member.QuestEntity -or $q.WarId -ne 9206 -or $q.Name -cne $Member.Name -or $q.Type -ne 5 -or $q.AfterClear -ne 1 -or $q.Phase -ne 0 -or $q.PhaseCount -ne 1 -or $q.TouchType -ne 1 -or $q.DisplayType -ne 1 -or $q.Cost -ne 5 -or $q.ConsumeType -ne 1 -or $q.Flags -ne 0){throw 'Later defense is not the supported first clear'}
 $before=@($Context.progress|Where-Object QuestId -eq $q.QuestId)[0];Assert-FgoEventUnclearedProgress $q $before $Context.owner
 return @{kind='later-defense';quest=$q;listQuest=$q;before=$before;context=$Context;member=$Member;pointGate=$null}
}
function Assert-FgoLaterDefenseSession($Flow,$Saved){
 if($Saved.target.versionCode -ne 503){throw 'Later defense saved session is unsupported'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Later defense belongs to another session'}}
}
function Assert-FgoLaterDefenseSavedSortie($Saved){
 $canonical=Get-FgoLaterDefenseMember $Saved.context
 if($Saved.kind -cne 'later-defense' -or -not $canonical -or $Saved.before.QuestId -ne $Saved.member.QuestId -or $Saved.before.Owner -ne $Saved.context.owner -or $Saved.before.Phase -ne 0 -or $Saved.before.ClearCount -ne 0 -or $Saved.before.ChallengeCount -ne 0 -or $Saved.before.Status -ne 0){throw 'Later defense has no canonical saved unstarted sortie'}
 foreach($key in @('QuestId','SpotId','GroupId','GiftId','Name','QuestEntity','SpotEntity','GroupEntity','PhaseEntity','ReleaseQuest','ReleaseTime')){if($Saved.member.$key -cne $canonical.$key){throw 'Saved later defense member source changed'}}
 $baseline=@($Saved.context.progress|Where-Object QuestId -eq $canonical.QuestId)[0]
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Saved.before.$key -ne $baseline.$key){throw 'Saved later defense baseline changed'}}
}
function Assert-FgoLaterDefenseSortieNeeded($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={}){
 Assert-FgoLaterDefenseSession $Flow $Saved;Assert-FgoLaterDefenseSavedSortie $Saved;$id=[int]$Saved.member.QuestId
 $c=Read-FgoLaterDefenseContext $Flow $Expected $CheckLimit -PreparedQuestId $id -SingleRead;Assert-FgoLaterDefenseContextSame $Saved.context $c -ChangingQuestId $id
 $v=@($c.progress|Where-Object QuestId -eq $id)[0]
 if(($c.counts -join '/') -cne ($Saved.context.counts -join '/') -or $v.Phase -ne 0 -or $v.ClearCount -ne 0 -or $v.ChallengeCount -ne 0 -or $v.Status -notin @(0,16)){throw 'Later defense no longer needs this sortie'}
}
function Confirm-FgoLaterDefenseCompleted($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 Assert-FgoLaterDefenseSession $Flow $Saved;Assert-FgoLaterDefenseSavedSortie $Saved;$id=[int]$Saved.member.QuestId;$group=$Saved.member.GroupId-94162302;$last=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;$c=Read-FgoLaterDefenseContext $Flow $Expected $CheckLimit;Assert-FgoLaterDefenseContextSame $Saved.context $c -ChangingQuestId $id
  $v=@($c.progress|Where-Object QuestId -eq $id)[0]
  if($v.Phase -ne 1 -or $v.ClearCount -ne 1 -or $v.ChallengeCount -ne 1 -or $v.Status -ne 0 -or $Saved.context.counts[$group] -ne 0 -or $c.counts[$group] -ne 1 -or $c.counts[1-$group] -ne $Saved.context.counts[1-$group] -or $c.count -ne $Saved.context.count+1){throw 'Later defense lacks one first-clear increment in the needed group'}
  if($last){Assert-FgoLaterDefenseContextSame $last $c};$last=$c;Start-Sleep -Milliseconds 250
 }
 & $Record 'later-defense-progress-confirmed' @{groupId=$Saved.member.GroupId;questId=$id;owner=$c.owner;counts=$c.counts;count=$c.count;context=$c;proof='same-owned-later-defense-single-needed-group-first-clear-twice';inputSent=0}
}
