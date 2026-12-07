# Direct quest-group clears, separate from event mission receipt conditions.
function Assert-FgoRequiredDefenseProfileSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Required defense profile is absent'}
 foreach($key in @('WarId','EventId','GroupId','Target','GateQuestId','PreviousQuestId','GroupMaster','ReleaseMaster','QuestMaster','PhaseMaster','GateEntity','PreviousEntity')){if($Before.$key -ne $After.$key){throw "Required defense source changed: $key"}}
 if(@($Before.Members).Count -ne 4 -or @($After.Members).Count -ne 4 -or ($Before.GateReleases -join '/') -cne ($After.GateReleases -join '/')){throw 'Required defense source membership changed'}
 for($i=0;$i -lt 4;$i++){foreach($key in @('QuestId','SpotId','Name','QuestEntity','SpotEntity','GroupEntity','PhaseEntity','ReleaseQuest','ReleaseTime')){if($Before.Members[$i].$key -cne $After.Members[$i].$key){throw 'Required defense member source changed'}}}
}
function Read-FgoRequiredDefenseContext($Flow,$Expected,[scriptblock]$CheckLimit={},[int]$PreparedQuestId=0,[switch]$SingleRead){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632){throw 'Unsupported required defense event'}
 $profile=$Flow.reader.ReadFirstDefenseGroupProfile(9206,80632)
 if($profile.GroupId -ne 94162301 -or $profile.Target -ne 2 -or @($profile.Members).Count -ne 4){throw 'Required defense profile is unsupported'}
 $progress=@();$owner=0;$count=0
 foreach($member in $profile.Members){
  & $CheckLimit;$p=if($SingleRead){$Flow.reader.ReadEventProgress([int]$member.QuestId)}else{Read-FgoEventProgress $Flow ([int]$member.QuestId) $CheckLimit}
  if(-not $p.Owner -or ($owner -and $p.Owner -ne $owner) -or $p.QuestId -ne $member.QuestId){throw 'Required defense member belongs to another user'};$owner=$p.Owner
  if($p.Phase -eq 1 -and $p.ClearCount -eq 1 -and $p.ChallengeCount -eq 1 -and $p.Status -eq 0){$count++}
  elseif($p.Phase -eq 0 -and $p.ClearCount -eq 0 -and $p.ChallengeCount -eq 0 -and ($p.Status -eq 0 -or ($PreparedQuestId -eq $member.QuestId -and $p.Status -eq 16))){}
  else{throw 'Required defense has an incomplete or unsupported sortie'}
  $progress+=,$p
 }
 $previous=if($SingleRead){$Flow.reader.ReadEventProgress(94162307)}else{Read-FgoEventProgress $Flow 94162307 $CheckLimit};$gate=if($SingleRead){$Flow.reader.ReadEventProgress(94162404)}else{Read-FgoEventProgress $Flow 94162404 $CheckLimit}
 if($previous.Owner -ne $owner -or $previous.QuestId -ne 94162307 -or $previous.Phase -ne 2 -or $previous.ClearCount -ne 1 -or $previous.ChallengeCount -ne 2 -or $previous.Status -ne 0 -or $gate.Owner -ne $owner -or $gate.QuestId -ne 94162404 -or $gate.Phase -ne 0 -or $gate.ClearCount -ne 0 -or $gate.ChallengeCount -ne 0 -or $gate.Status -ne 0){throw 'Required defense previous or gate progress changed'}
 return @{profile=$profile;owner=$owner;count=$count;progress=$progress;previous=$previous;gate=$gate}
}
function Assert-FgoRequiredDefenseContextSame($Before,$After,[int]$ChangingQuestId=0){
 Assert-FgoRequiredDefenseProfileSame $Before.profile $After.profile
 if($Before.owner -ne $After.owner -or (-not $ChangingQuestId -and $Before.count -ne $After.count)){throw 'Required defense count or owner changed'}
 foreach($name in @('previous','gate')){foreach($key in @('Owner','QuestId','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.$name.$key -ne $After.$name.$key){throw 'Required defense prerequisite progress changed'}}}
 if(@($Before.progress).Count -ne 4 -or @($After.progress).Count -ne 4){throw 'Required defense progress set changed'}
 for($i=0;$i -lt 4;$i++){
  if($Before.progress[$i].QuestId -eq $ChangingQuestId){continue}
  foreach($key in @('Owner','QuestId','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.progress[$i].$key -ne $After.progress[$i].$key){throw 'Another required defense progress changed'}}
 }
}
function Get-FgoRequiredDefenseMember($Context){
 if($Context.profile.GroupId -ne 94162301 -or $Context.profile.Target -ne 2 -or -not $Context.owner -or $Context.count -lt 0){throw 'Unsupported required defense context'}
 if($Context.count -ge 2){return $null}
 for($i=0;$i -lt 4;$i++){$p=$Context.progress[$i];$m=$Context.profile.Members[$i];if($p.QuestId -ne $m.QuestId -or $p.Owner -ne $Context.owner){throw 'Required defense member order changed'};if($p.Phase -eq 0 -and $p.ClearCount -eq 0 -and $p.ChallengeCount -eq 0 -and $p.Status -eq 0){return $m}}
 throw 'Required defense has no supported unstarted member'
}
function Get-FgoRequiredDefenseQuestSelection($Terminal,$Expected,$Context,$Member){
 if(-not $Member -or $Context.count -ge 2 -or $Member.QuestId -ne (Get-FgoRequiredDefenseMember $Context).QuestId){throw 'Required defense selection is unnecessary or not canonical'}
 if($Terminal.WarId -ne $Expected.warId -or $Terminal.EventId -ne $Expected.eventId -or -not $Terminal.Terminal.InputEnabled){throw 'Required defense quest list is not ready'}
 $next=Get-FgoEventNextQuest $Terminal $Expected.warId;if($next -and $next.QuestId -ne $Member.QuestId){throw 'Another event quest is already playable on this list'}
 $rows=@($Terminal.Quests|Where-Object QuestId -eq $Member.QuestId);if($rows.Count -ne 1){throw 'Required defense quest is absent or ambiguous'};$q=$rows[0]
 if($q.Row.Entity -ne $Member.QuestEntity -or $q.WarId -ne 9206 -or $q.Name -cne $Member.Name -or $q.Type -ne 5 -or $q.AfterClear -ne 1 -or $q.Phase -ne 0 -or $q.PhaseCount -ne 1 -or $q.TouchType -ne 1 -or $q.DisplayType -ne 1 -or $q.Cost -ne 5 -or $q.ConsumeType -ne 1 -or $q.Flags -ne 0){throw 'Required defense quest is not the supported first clear'}
 $before=@($Context.progress|Where-Object QuestId -eq $q.QuestId)[0];Assert-FgoEventUnclearedProgress $q $before $Context.owner
 if($before.ClearCount -ne 0 -or $before.ChallengeCount -ne 0 -or $before.Status -ne 0){throw 'Required defense sortie already started'}
 return @{kind='required-defense';quest=$q;listQuest=$q;before=$before;context=$Context;member=$Member;pointGate=$null}
}
function Assert-FgoRequiredDefenseSortieNeeded($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={}){
 Assert-FgoRequiredDefenseSession $Flow $Saved
 $id=[int]$Saved.member.QuestId
 if($Saved.kind -cne 'required-defense' -or $id -notin @(94162500,94162501,94162502,94162503) -or $Saved.before.QuestId -ne $id -or $Saved.before.Owner -ne $Saved.context.owner -or $Saved.before.Phase -ne 0 -or $Saved.before.ClearCount -ne 0 -or $Saved.before.ChallengeCount -ne 0 -or $Saved.before.Status -ne 0){throw 'Required defense has no saved unstarted sortie'}
 $current=Read-FgoRequiredDefenseContext $Flow $Expected $CheckLimit -PreparedQuestId $id -SingleRead
 Assert-FgoRequiredDefenseContextSame $Saved.context $current -ChangingQuestId $id
 $p=@($current.progress|Where-Object QuestId -eq $id)[0]
 if($current.count -ne $Saved.context.count -or $current.count -ge 2 -or $p.Owner -ne $Saved.context.owner -or $p.Phase -ne 0 -or $p.ClearCount -ne 0 -or $p.ChallengeCount -ne 0 -or $p.Status -notin @(0,16)){throw 'Required defense no longer needs this unstarted sortie'}
}
function Confirm-FgoRequiredDefenseCompleted($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 Assert-FgoRequiredDefenseSession $Flow $Saved
 $id=[int]$Saved.member.QuestId
 if($Saved.kind -cne 'required-defense' -or $Saved.before.QuestId -ne $id -or $Saved.context.count -lt 0 -or $Saved.context.count -ge 2 -or $Saved.before.Owner -ne $Saved.context.owner -or $Saved.before.Phase -ne 0 -or $Saved.before.ClearCount -ne 0 -or $Saved.before.ChallengeCount -ne 0 -or $Saved.before.Status -ne 0){throw 'Required defense completion has no supported saved sortie'}
 $last=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;$current=Read-FgoRequiredDefenseContext $Flow $Expected $CheckLimit;Assert-FgoRequiredDefenseContextSame $Saved.context $current -ChangingQuestId $id
  $p=@($current.progress|Where-Object QuestId -eq $id)
  if($p.Count -ne 1 -or $p[0].Owner -ne $Saved.context.owner -or $p[0].Phase -ne 1 -or $p[0].ClearCount -ne 1 -or $p[0].ChallengeCount -ne 1 -or $p[0].Status -ne 0 -or $current.count -ne $Saved.context.count+1){throw 'Required defense lacks one distinct first-clear increment'}
  if($last){Assert-FgoRequiredDefenseContextSame $last $current};$last=$current;Start-Sleep -Milliseconds 250
 }
 & $Record 'required-defense-progress-confirmed' @{groupId=94162301;questId=$id;owner=$current.owner;count=$current.count;target=2;context=$current;proof='same-owned-defense-group-and-single-distinct-first-clear-increment-twice';inputSent=0}
}
function Assert-FgoRequiredDefenseSession($Flow,$Saved){
 if($Saved.target.versionCode -ne 503){throw 'Required defense saved session is unsupported'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Required defense sortie belongs to another session'}}
}
