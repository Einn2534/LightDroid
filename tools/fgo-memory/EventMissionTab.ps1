function Assert-FgoMissionTabSame($Before,$After){
 foreach($k in @('Root','Manager','TabManager','Control','ClickEvent','Background','MissionScene','ShopScene','Owner','EventId')){if(-not $Before.$k -or $Before.$k -ne $After.$k){throw "Mission tab owner changed: $k"}}
 foreach($k in @('Address','Panel','Text','Type','X','Y','Left','Top','Right','Bottom')){if($Before.Button.$k -cne $After.Button.$k){throw 'Mission tab surface changed'}}
}
function Assert-FgoMissionTabIntent($Pending){
 if($Pending.kind -cne 'mission-tab' -or $Pending.eventId -ne 80632 -or $Pending.target.versionCode -ne 503 -or $Pending.source.EventId -ne 80632 -or
  $Pending.source.Button.Type -cne 'UISprite' -or $Pending.source.Button.Text -cne 'btn_txt_off_80632_0' -or -not $Pending.source.Button.FullyVisible -or -not $Pending.source.Button.GeometrySupportsInput){throw 'Invalid saved mission tab input'}
 Assert-FgoMissionTabSame $Pending.source $Pending.source
}
function Complete-FgoMissionTabPending($Context,$Expected,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 Assert-FgoEventMapRuntime $Context;Assert-FgoMissionTabIntent $Pending
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632){throw 'Mission tab belongs to another event'}
 foreach($k in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Pending.target.$k -cne [string]$Context.target.$k){throw 'Mission tab input belongs to another session'}}
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$last=$null;$stable=0
 do{
  & $CheckLimit;Assert-FgoEventTarget ($Context.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $ui=Read-FgoEventSnapshot $Context $CheckLimit
  if($ui.Scene -cne 'EventRewardRootComponent' -or $ui.SceneRoot -ne $Pending.source.Root){throw 'Mission tab returned to another scene; no retry'}
  if(-not $Context.reader.EventMissionTabSelected($Expected.warId,$Expected.eventId,[ulong]$Pending.source.Root)){Start-Sleep -Milliseconds 250;continue}
  try{$rows=@(Read-FgoEventMissionRowsReady $Context $Expected $CheckLimit)}catch{
   if($_.Exception.GetBaseException().Message -cne 'Mission list is not ready' -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 250;continue
  }
  $user=Read-FgoEventMissionProgressReady $Context $Expected 80632005 $CheckLimit
  if($ui.SceneChanging -or $ui.SceneState -cne 'Wait_Action' -or -not $rows.Count -or @($rows|Where-Object {$_.Root -ne $Pending.source.Root -or $_.Manager -ne $Pending.source.Manager -or $_.EventId -ne $Expected.eventId}).Count -or $user.Owner -ne $Pending.source.Owner -or $user.Id -ne 80632005 -or $user.EventId -ne $Expected.eventId -or -not $user.Entity -or $user.Status -notin @(4,5)){throw 'Mission tab has no owned ready list'}
  $key="$($ui.SceneRoot)/$($rows[0].Manager)/$($user.Entity)/$($user.Status)/$((@($rows.Id)|Sort-Object) -join ',')"
  if($key -ceq $last){$stable++}else{$stable=1};$last=$key
  if($stable -ge 2){& $Record 'mission-tab-input-confirmed' @{kind='mission-tab';eventId=$Expected.eventId;root=$Pending.source.Root;manager=$Pending.source.Manager;owner=$user.Owner;proof='owned-mission-tab-list-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Mission tab did not confirm; no retry'
}
function Read-FgoEventMissionTabReady($Context,$Expected,[scriptblock]$CheckLimit={}){
 # The entrance can still be selecting the remembered tab. Re-probe both
 # native outcomes after a readiness failure; never use an assumed slot.
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30)
 do{
  & $CheckLimit
  try{
   if($Context.reader.EventMissionTabSelected($Expected.warId,$Expected.eventId) -or $Context.reader.EventMissionDirectEntrySelected($Expected.warId,$Expected.eventId)){return @{selected=$true;source=$null}}
   return @{selected=$false;source=$Context.reader.ReadEventMissionTabControl($Expected.warId,$Expected.eventId)}
  }catch{
   if($_.Exception.GetBaseException().Message -notin @('Mission tab scene is not ready','Event reward scene is changing','Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 250
  }
 }while($true)
}
function Ensure-FgoEventMissionTab($Context,$Expected,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 Assert-FgoEventMapRuntime $Context
 $ready=Read-FgoEventMissionTabReady $Context $Expected $CheckLimit
 if($ready.selected){
  $rows=@(Read-FgoEventMissionRowsReady $Context $Expected $CheckLimit);if(-not $rows.Count){throw 'Mission list is empty'};return
 }
 $source=$ready.source
 $target=@{};foreach($k in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$k]=$Context.target.$k}
 $intent=@{kind='mission-tab';eventId=$Expected.eventId;source=$source;target=$target};Assert-FgoMissionTabIntent $intent
 $receipt=Invoke-FgoMemoryButton $Context $source.Button.Text -Type UISprite -OwnedAddress $source.Button.Address -OwnedPanel $source.Button.Panel -Preview:$Preview -SnapshotValidator {
  param($v)& $CheckLimit;Assert-FgoEventTarget ($Context.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $fresh=$Context.reader.ReadEventMissionTabControl($Expected.warId,$Expected.eventId);Assert-FgoMissionTabSame $source $fresh
  return $v.Scene -ceq 'EventRewardRootComponent' -and -not $v.SceneChanging -and $v.SceneState -ceq 'Wait_Action' -and $v.SceneRoot -eq $source.Root
 } -BeforeSend {& $CheckLimit;& $Record 'mission-tab-input-attempt' $intent}
 if($Preview){return @{inputSent=0;intent=$intent;receipt=$receipt}}
 Complete-FgoMissionTabPending $Context $Expected $intent $CheckLimit $Record
}
