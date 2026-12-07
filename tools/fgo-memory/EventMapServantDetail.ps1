# Acquired servant status is a distinct stage after the temporary-join notice.
function Test-FgoEventMapServantRewardEnd($Flow,$Expected,$Saved,[ulong]$CommonClass){
 if(-not $Saved.detailClose){return $false}
 Assert-FgoEventMapServantDetailOwner $Saved.detailClose $Saved
 $owner=$Saved.owner;$end=$Flow.reader.ReadEventMapServantRewardEnd([int]$Expected.warId,[int]$Expected.eventId,[int]$owner.QuestId,[int]$owner.ServantId,$CommonClass)
 if(-not $end){return $false}
 foreach($key in @('Root','ListRoot','Map','Fsm','Action','Manager','Machine','Callback','CallbackTarget','Touch','Overlay','TouchParent','WarId','EventId','QuestId','ServantId','Kind')){if($end.$key -cne $owner.$key){throw "Retired servant reward differs from saved acquisition: $key"}}
 return $true
}
function Assert-FgoEventMapServantDetailOwner($Detail,$Saved){
 if(-not $Detail -or $Saved.owner.Kind -cne 'servant'){throw 'Servant detail has no saved acquisition'}
 foreach($key in @('Root','ListRoot','Map','Action','WarId','EventId','QuestId','ServantId')){if($Detail.$key -cne $Saved.owner.$key){throw "Servant detail belongs to another acquisition: $key"}}
}
function Assert-FgoEventMapServantDetailSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Servant detail disappeared before return'}
 foreach($key in @('Root','ListRoot','Map','Action','State','Common','Dialog','Callback','Info','UserView','HeaderLabel','TabTitle','WarId','EventId','QuestId','ServantId','ClassName')){if($Before.$key -cne $After.$key){throw "Servant detail changed: $key"}}
 foreach($key in @('Address','Panel','Text','PanelDepth')){if($Before.Button.$key -cne $After.Button.$key){throw 'Servant detail Return changed'}}
 if([Math]::Abs($Before.Button.X-$After.Button.X) -gt 0.5 -or [Math]::Abs($Before.Button.Y-$After.Button.Y) -gt 0.5){throw 'Servant detail Return moved'}
}
function Invoke-FgoEventMapServantDetailReturn {
 param($Flow,$Expected,$Saved,[ulong]$CommonClass,[scriptblock]$CheckLimit={},[scriptblock]$Record)
 & $CheckLimit;$owner=$Saved.owner
 $detail=$Flow.reader.ReadEventMapServantDetail([int]$Expected.warId,[int]$Expected.eventId,[int]$owner.QuestId,[int]$owner.ServantId,$CommonClass)
 if(-not $detail){return $false}
 Assert-FgoEventMapServantDetailOwner $detail $Saved
 if($Saved.detailClose){Assert-FgoEventMapServantDetailSame $Saved.detailClose $detail;return $false}
 $null=Invoke-FgoMemoryButton $Flow 'btn_servantdetail_return2' -Type UISprite -MinimumY 58 -SnapshotValidator {
  param($ui)& $CheckLimit
  Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $fresh=$Flow.reader.ReadEventMapServantDetail([int]$Expected.warId,[int]$Expected.eventId,[int]$owner.QuestId,[int]$owner.ServantId,$CommonClass)
  Assert-FgoEventMapServantDetailOwner $fresh $Saved;Assert-FgoEventMapServantDetailSame $detail $fresh
  $progress=Read-FgoEventProgress $Flow ([int]$Saved.progress.QuestId) $CheckLimit
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($progress.$key -ne $Saved.progress.$key){throw 'Servant detail user progress changed before return'}}
  return $ui.SceneRoot -eq $fresh.Root -and (Get-FgoMemoryButton $ui 'btn_servantdetail_return2' -Type UISprite).Address -eq $fresh.Button.Address
 } -BeforeSend {
  & $CheckLimit;& $Record 'map-clear-reward-detail-input-attempt' $detail
  $Saved.detailClose=$detail
 }
 return $true
}
