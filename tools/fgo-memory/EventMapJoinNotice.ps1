# A temporary-join notice belongs to the acquisition's ScriptManager talk.
# Closing it is a separate durable action; the earlier acquisition touch is never replayed.
function Assert-FgoEventMapJoinNoticeOwner($Notice,$Saved){
 $owner=$Saved.owner
 if(-not $Notice -or $owner.Kind -cne 'servant'){throw 'Temporary join notice has no saved servant acquisition'}
 foreach($key in @('Root','ListRoot','Map','Action','WarId','EventId','QuestId','ServantId')){if($Notice.$key -cne $owner.$key){throw "Temporary join notice belongs to another reward: $key"}}
}
function Assert-FgoEventMapJoinNoticeSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Temporary join notice disappeared before input'}
 foreach($key in @('Root','ListRoot','Map','Action','State','Script','Template','Closure','Dialog','Callback','CloseEvent','WarId','EventId','QuestId','ServantId','Title','Message')){if($Before.$key -cne $After.$key){throw "Temporary join notice changed: $key"}}
 foreach($key in @('Address','Panel','Text','PanelDepth')){if($Before.Button.$key -cne $After.Button.$key){throw 'Temporary join close control changed'}}
 if([Math]::Abs($Before.Button.X-$After.Button.X) -gt 0.5 -or [Math]::Abs($Before.Button.Y-$After.Button.Y) -gt 0.5){throw 'Temporary join close control moved'}
}
function Invoke-FgoEventMapTemporaryJoinNotice {
 param($Flow,$Expected,$Saved,[ulong]$ScriptClass,[scriptblock]$CheckLimit={},[scriptblock]$Record)
 & $CheckLimit;$owner=$Saved.owner
 $notice=$Flow.reader.ReadEventMapTemporaryJoinNotice([int]$Expected.warId,[int]$Expected.eventId,[int]$owner.QuestId,[int]$owner.ServantId,$ScriptClass,[string]$Expected.name)
 if(-not $notice){return $false}
 Assert-FgoEventMapJoinNoticeOwner $notice $Saved
 if($Saved.noticeClose){Assert-FgoEventMapJoinNoticeSame $Saved.noticeClose $notice;return $false}
 $null=Invoke-FgoMemoryButton $Flow '閉じる' -RequiredText $notice.Title -SnapshotValidator {
  param($ui)& $CheckLimit
  Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $fresh=$Flow.reader.ReadEventMapTemporaryJoinNotice([int]$Expected.warId,[int]$Expected.eventId,[int]$owner.QuestId,[int]$owner.ServantId,$ScriptClass,[string]$Expected.name)
  Assert-FgoEventMapJoinNoticeOwner $fresh $Saved;Assert-FgoEventMapJoinNoticeSame $notice $fresh
  $progress=Read-FgoEventProgress $Flow ([int]$Saved.progress.QuestId) $CheckLimit
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($progress.$key -ne $Saved.progress.$key){throw 'Temporary join user progress changed before close'}}
  return $ui.SceneRoot -eq $fresh.Root -and (Get-FgoMemoryButton $ui '閉じる' -RequiredText $fresh.Title).Address -eq $fresh.Button.Address
 } -BeforeSend {
  & $CheckLimit;& $Record 'map-clear-reward-notice-input-attempt' $notice
  $Saved.noticeClose=$notice
 }
 return $true
}
