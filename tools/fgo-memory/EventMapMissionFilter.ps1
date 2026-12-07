function Assert-FgoEventMissionFilterSame($Before,$After,[switch]$AllowModeChange){
 foreach($key in @('Root','Manager','Control','ClickEvent','Owner','UserEntity','EventId','MissionId')){if(-not $Before.$key -or $Before.$key -cne $After.$key){throw "Mission filter owner changed: $key"}}
 foreach($key in @('Address','Panel')){if($Before.Button.$key -cne $After.Button.$key){throw 'Mission filter button changed'}}
 if(-not $AllowModeChange -and ($Before.Status -ne $After.Status -or $Before.Button.Text -cne $After.Button.Text)){throw 'Mission filter mode changed before input'}
}
function Get-FgoEventMissionNextFilter([int]$Status){
 # Build503 native OnClickFilterList switch table; CLEAR=1, ACHIVE=4.
 if($Status -lt 0 -or $Status -gt 4){throw 'Unregistered mission filter mode'}
 return @(3,4,1,2,0)[$Status]
}
function Read-FgoEventMissionFilterReady($Context,$Expected,[int]$MissionId,[scriptblock]$CheckLimit={},[ValidateRange(1,30)][int]$Seconds=30){
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)
 do{
  & $CheckLimit
  try{return $Context.reader.ReadEventMissionFilterControl([int]$Expected.warId,[int]$Expected.eventId,$MissionId)}catch{
   if($_.Exception.GetBaseException().Message -notin @('Mission filter is not ready','Mission filter scene is not ready','Mission filter callback is not ready','Event reward scene is changing','Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 250
  }
 }while($true)
}
function Confirm-FgoEventMissionFilterPending($Context,$Expected,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 if($Pending.kind -cne 'mission-filter' -or $Pending.before.EventId -ne $Expected.eventId -or [string]::IsNullOrEmpty($Pending.before.Button.Text) -or ($Pending.before.Status -eq 0 -and $Pending.before.Button.Text -cne 'btn_txt_all')){throw 'Saved mission filter has no registered origin'}
 $expectedMode=Get-FgoEventMissionNextFilter $Pending.before.Status
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$stable=0;$previous=$null
 do{
  & $CheckLimit
  try{$now=$Context.reader.ReadEventMissionFilterControl([int]$Expected.warId,[int]$Expected.eventId,[int]$Pending.before.MissionId)}catch{
   if($_.Exception.GetBaseException().Message -notin @('Mission filter is not ready','Mission filter scene is not ready','Mission filter callback is not ready','Event reward scene is changing','Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 250;continue
  }
  Assert-FgoEventMissionFilterSame $Pending.before $now -AllowModeChange
  if($now.Status -eq $expectedMode -and $now.Button.Text -cne $Pending.before.Button.Text -and (($now.Status -eq 0) -eq ($now.Button.Text -ceq 'btn_txt_all'))){
   if($previous -and $previous.Status -eq $now.Status -and $previous.Button.Text -ceq $now.Button.Text){$stable++}else{$stable=1};$previous=$now
  }else{$stable=0;$previous=$null}
  if($stable -ge 2){& $Record 'mission-filter-input-confirmed' @{kind='mission-filter';proof='same-owned-filter-control-and-changed-mode-twice';before=$Pending.before;after=$now;inputSent=0};return $now}
  Start-Sleep -Milliseconds 300
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Mission filter change is unconfirmed; no retry'
}
function Move-FgoEventMissionFilter {
 param($Context,$Expected,[int]$MissionId,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview)
 Assert-FgoEventMapRuntime $Context;& $CheckLimit
 $filterOwner=Read-FgoEventMissionFilterReady $Context $Expected $MissionId $CheckLimit
 $null=Get-FgoEventMissionNextFilter $filterOwner.Status
 if($filterOwner.Status -eq 0 -and $filterOwner.Button.Text -cne 'btn_txt_all'){throw 'Mission ALL caption disagrees'}
 $pending=@{kind='mission-filter';before=$filterOwner}
 $receipt=Invoke-FgoMemoryButton $Context $filterOwner.Button.Text -Type UISprite -Preview:$Preview -SnapshotValidator {
  param($ui)& $CheckLimit
  $fresh=$Context.reader.ReadEventMissionFilterControl([int]$Expected.warId,[int]$Expected.eventId,$MissionId)
  Assert-FgoEventMissionFilterSame $filterOwner $fresh
  return $ui.SceneRoot -eq $filterOwner.Root -and (Get-FgoMemoryButton $ui $filterOwner.Button.Text -Type UISprite).Address -eq $filterOwner.Button.Address
 } -BeforeSend {& $CheckLimit;& $Record 'mission-filter-input-attempt' $pending}
 if($Preview){return @{inputSent=0;control=$filterOwner;receipt=$receipt}}
 return Confirm-FgoEventMissionFilterPending $Context $Expected $pending $CheckLimit $Record
}
function Set-FgoEventMissionClearFilter {
 param($Context,$Expected,[int]$MissionId,$SavedTarget,[scriptblock]$CheckLimit={},[scriptblock]$Record)
 $control=Read-FgoEventMissionFilterReady $Context $Expected $MissionId $CheckLimit
 if($SavedTarget){
  foreach($key in @('Root','Manager','Owner','EventId','MissionId')){if($SavedTarget.$key -cne $control.$key){throw 'Saved mission filter target owner changed'}}
 }
 $target=@{Root=$control.Root;Manager=$control.Manager;Owner=$control.Owner;EventId=$control.EventId;MissionId=$MissionId}
 & $Record 'mission-filter-target' $target
 for($step=0;$step -le 4;$step++){
  & $CheckLimit
  if($control.Status -eq 1){
   $fresh=Read-FgoEventMissionFilterReady $Context $Expected $MissionId $CheckLimit
   Assert-FgoEventMissionFilterSame $control $fresh
   & $Record 'mission-filter-ready' @{target=$target;control=$fresh;proof='owned-CLEAR-mode-twice';inputSent=0};return
  }
  if($step -eq 4){throw 'Mission filter cycle limit reached'}
  $control=Move-FgoEventMissionFilter $Context $Expected $MissionId $CheckLimit $Record
 }
}
