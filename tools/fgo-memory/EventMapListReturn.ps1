# Ordinary map navigation after a local list has no unfinished main quest.
function Test-FgoEventMapListHasMain($Terminal){
 if(Get-FgoEventNextQuest $Terminal $Terminal.WarId -MainTypeOnly){return $true}
 return @($Terminal.Quests|Where-Object {$_.WarId -eq $Terminal.WarId -and $_.Type -eq 1 -and $_.AfterClear -in @(1,5) -and $_.TouchType -eq 0 -and $_.DisplayType -eq 2 -and $_.Phase -lt $_.PhaseCount -and ($_.Flags -band 16396) -eq 0}).Count -gt 0
}
function Assert-FgoEventMapListReturnSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Map list return source disappeared'}
 foreach($key in @('Root','ListRoot','Map','Title','Control','Owner')){if($Before.$key -ne $After.$key){throw 'Map list return owner changed'}}
 foreach($key in @('Address','Panel','Type','Text','X','Y')){if($Before.Button.$key -ne $After.Button.$key){throw 'Map list return control changed'}}
}
function Complete-FgoEventMapListReturn {
 param($Context,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,30)][int]$Seconds=30)
 Assert-FgoEventMapRuntime $Context
 if($Saved.kind -cne 'map-list-return' -or $Saved.warId -ne $Expected.warId -or $Saved.eventId -ne $Expected.eventId -or -not $Saved.source.Root -or -not $Saved.source.ListRoot -or -not $Saved.source.Map -or -not $Saved.source.Owner){throw 'Saved map list return has no supported owner'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Context.target.$key){throw 'Map list return belongs to another game session; no retry'}}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0
 do{
  & $CheckLimit;Assert-FgoEventTarget ($Context.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  try{$ready=$Context.reader.ReadEventMapListReturned([int]$Expected.warId,[int]$Expected.eventId,[ulong]$Saved.source.Root,[ulong]$Saved.source.ListRoot,[ulong]$Saved.source.Map,[ulong]$Saved.source.Owner)}catch{
   if($_.Exception.GetBaseException().Message -notin @('Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   $stable=0;Start-Sleep -Milliseconds 250;continue
  }
  if($ready){$stable++}else{$stable=0}
  if($stable -ge 2){& $Record 'map-list-return-input-confirmed' @{root=$Saved.source.Root;list=$Saved.source.ListRoot;map=$Saved.source.Map;owner=$Saved.source.Owner;proof='same-user-and-owned-map-enabled-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Map list return destination is unconfirmed; no retry'
}
function Read-FgoEventMapListReturnReady($Context,$Expected,$Terminal,[scriptblock]$CheckLimit={},[ValidateRange(1,30)][int]$Seconds=30){
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)
 do{
  & $CheckLimit
  try{return $Context.reader.ReadEventMissionMapReturn([int]$Expected.warId,[int]$Expected.eventId)}catch{
   if($_.Exception.GetBaseException().Message -cnotin @('Mission route return is not visible','Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   # Wait only before the initial plan, while the same owned local list is
   # enabled and still has no unfinished main. Final validation stays raw.
   $current=$Context.reader.ReadEventMapQuestList()
   if($current.WarId -ne $Expected.warId -or $current.EventId -ne $Expected.eventId -or $current.Terminal.Root -ne $Terminal.Terminal.Root -or $current.Terminal.ListRoot -ne $Terminal.Terminal.ListRoot -or $current.Terminal.Manager -ne $Terminal.Terminal.Manager -or -not $current.Terminal.InputEnabled -or -not @($current.Quests).Count -or (Test-FgoEventMapListHasMain $current)){throw 'Map list return readiness lost its owned local list'}
   Start-Sleep -Milliseconds 250
  }
 }while($true)
}
function Invoke-FgoEventMapListReturn {
 param($Context,$Expected,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview)
 Assert-FgoEventMapRuntime $Context
 & $CheckLimit;Assert-FgoEventTarget ($Context.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 $terminal=Read-FgoEventMapTerminal $Context $CheckLimit
 if(-not $terminal.Terminal.InputEnabled -or $terminal.WarId -ne $Expected.warId -or $terminal.EventId -ne $Expected.eventId -or -not @($terminal.Quests).Count -or (Test-FgoEventMapListHasMain $terminal)){throw 'Map list return requires an owned list with no unfinished main'}
 $source=Read-FgoEventMapListReturnReady $Context $Expected $terminal $CheckLimit
 if($source.Root -ne $terminal.Terminal.Root -or -not $source.Owner){throw 'Map list return has no matching terminal user'}
 $identity=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$identity[$key]=$Context.target.$key}
 $saved=@{kind='map-list-return';warId=$Expected.warId;eventId=$Expected.eventId;source=$source;target=$identity}
 $receipt=Invoke-FgoMemoryButton $Context 'icon_return_bg' -Type UISprite -MinimumY 58 -Preview:$Preview -OwnedAddress $source.Button.Address -OwnedPanel $source.Button.Panel -SnapshotValidator {
  param($v)& $CheckLimit
  Assert-FgoEventTarget ($Context.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $current=$Context.reader.ReadEventMapQuestList()
  if($current.WarId -ne $Expected.warId -or $current.EventId -ne $Expected.eventId -or $current.Terminal.Root -ne $source.Root -or -not $current.Terminal.InputEnabled -or (Test-FgoEventMapListHasMain $current)){throw 'Map list changed before Return'}
  Assert-FgoEventMapListReturnSame $source ($Context.reader.ReadEventMissionMapReturn([int]$Expected.warId,[int]$Expected.eventId))
  return $v.Scene -ceq 'TerminalSceneComponent' -and $v.SceneState -ceq 'Idle' -and -not $v.SceneChanging -and $v.SceneRoot -eq $source.Root
 } -BeforeSend {& $CheckLimit;& $Record 'map-list-return-input-attempt' $saved}
 if($Preview){return @{status='preview';owner=$source;receipt=$receipt;inputSent=0}}
 Complete-FgoEventMapListReturn $Context $Expected $saved $CheckLimit $Record
}
