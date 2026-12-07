function Read-FgoTerminalGrantReturnMap($Flow,$Expected,$Owner,[scriptblock]$CheckLimit={}){
 # Called only after the saved native grant's closure has been proved.
 # Never accept a mismatched transform: wait on the same owned return until
 # the unchanged native map validator succeeds, or stop after this deadline.
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30)
 do{
  & $CheckLimit
  try{
   $map=$Flow.reader.ReadEventMap([int]$Expected.warId)
   if($map.Root -ne $Owner.Root -or $map.ListRoot -ne $Owner.ListRoot -or $map.Map -ne $Owner.Map -or $map.WarId -ne $Expected.warId -or $map.EventId -ne $Expected.eventId){throw 'Grant return map owner changed'}
   return $map
  }catch{
   $failure=$_
   if($failure.Exception.GetBaseException().Message -notin @('Flow state changed during read','Flow changed before snapshot validation','Event map camera transform disagrees') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   $ui=Read-FgoEventSnapshot $Flow $CheckLimit;$t=Read-FgoEventMapTerminal $Flow $CheckLimit
   if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $Owner.Root -or $t.Terminal.Root -ne $Owner.Root -or $t.Terminal.ListRoot -ne $Owner.ListRoot -or $t.WarId -ne $Expected.warId -or $t.EventId -ne $Expected.eventId -or $Flow.reader.P([ulong]$Owner.ListRoot,'mTerminalMap') -ne $Owner.Map){throw 'Grant return wait lost its owned map'}
   Start-Sleep -Milliseconds 250
  }
 }while($true)
}
# This closes an owned, already-granted item display. No quest-origin claim.
function ConvertTo-FgoTerminalRewardTimestamp($Value){
 if($Value -is [DateTimeOffset]){return $Value}
 if($Value -is [DateTime]){if($Value.Kind -eq [DateTimeKind]::Unspecified){throw 'Terminal reward timestamp has no timezone'};return [DateTimeOffset]$Value}
 if($Value -isnot [string] -or $Value -cnotmatch '(?:Z|[+-]\d{2}:\d{2})$'){throw 'Terminal reward timestamp has no timezone'}
 return [DateTimeOffset]::Parse($Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::RoundtripKind)
}
function Set-FgoTerminalRewardAttemptStamp($Repo,$Pending,[string]$Evidence){
 if($Pending.inputAtUtc){return}
 $runs=[IO.Path]::GetFullPath((Join-Path $Repo 'artifacts/runtime/fgo-event-main/runs'))+[IO.Path]::DirectorySeparatorChar
 $folder=[IO.Path]::GetFullPath($Evidence)
 if(-not $folder.StartsWith($runs,[StringComparison]::OrdinalIgnoreCase) -or (Split-Path $folder -Leaf) -cnotmatch '^[a-f0-9]{32}$'){throw 'Terminal reward intent evidence is outside event runs'}
 $path=Join-Path $folder 'events.jsonl';$intents=@()
 foreach($line in Get-Content -LiteralPath $path){
  $v=$line|ConvertFrom-Json -AsHashtable
  if($v.action -cne 'terminal-item-display-input-attempt' -or $v.data.kind -cne $Pending.kind -or $v.data.owner.Root -ne $Pending.owner.Root -or $v.data.owner.Action -ne $Pending.owner.Action){continue}
  Assert-FgoTerminalItemRewardSame $Pending.owner $v.data.owner
  Assert-FgoTerminalRewardContextSame $Pending.context $v.data.context
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Pending.before.$key -ne $v.data.before.$key){throw 'Terminal reward intent evidence belongs to another quest context'}}
  $intents+=,$v
 }
 if($intents.Count -ne 1){throw 'Terminal reward intent has no unique recorded attempt time'}
 $stamp=ConvertTo-FgoTerminalRewardTimestamp $intents[0].at
 if($stamp -gt [DateTimeOffset]::UtcNow){throw 'Terminal reward intent timestamp is in the future'}
 $Pending.inputAtUtc=$stamp.ToUniversalTime().ToString('o');$Pending.intentEvidence=$path
}
function Test-FgoTerminalRewardNewEmulatorSession($Flow,$Saved){
 if(-not $Saved.inputAtUtc -or -not $Flow.target.hostStartedAt){return $false}
 if($Flow.target.deviceId -cne '7ff1727df7b64fe5bf50979236450db0' -or $Flow.target.versionCode -ne 503){throw 'Terminal reward session is not the registered supported device'}
 $attempt=ConvertTo-FgoTerminalRewardTimestamp $Saved.inputAtUtc
 $start=[DateTimeOffset]$Flow.target.hostStartedAt
 if($start -gt [DateTimeOffset]::UtcNow){throw 'Terminal reward session start is in the future'}
 return $start -gt $attempt
}
function Assert-FgoTerminalRewardSemanticContextSame($Before,$After){
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Before.progress.$key -ne $After.progress.$key){throw 'New session quest context differs from saved reward intent'}}
 foreach($key in @('Owner','WarId','EventId','MissionId','ConditionId','DetailId','QuestId','SpotId','Target','CounterPresent','Count')){if($Before.objective.$key -cne $After.objective.$key){throw 'New session mission context differs from saved reward intent'}}
}
function Complete-FgoTerminalItemRewardNewSession {
 param($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90)
 if(-not (Test-FgoTerminalRewardNewEmulatorSession $Flow $Saved)){throw 'A newer verified emulator session is required'}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$last=$null;$stable=0
 do{
  & $CheckLimit;Assert-FgoFlowReadTarget $Flow
  $context=Read-FgoTerminalRewardContext $Flow $Expected $Saved.before $CheckLimit
  Assert-FgoTerminalRewardSemanticContextSame $Saved.context $context
  $root=$Flow.reader.ReadTerminalGrantIdleRoot();$destination=$null
  if($root){
   $ui=Read-FgoEventSnapshot $Flow $CheckLimit;$terminal=Read-FgoEventMapTerminal $Flow $CheckLimit
   if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.SceneRoot -ne $root -or $terminal.Terminal.Root -ne $root){throw 'New session terminal is not stable'}
   if(@($ui.Widgets|Where-Object {$_.Type -ceq 'UILabel' -and $_.CenterVisible -and $_.Text -clike '* GET!'}).Count){throw 'New session still has a visible item display; no replay'}
   if($terminal.WarId -eq $Expected.warId -and $terminal.EventId -eq $Expected.eventId){
    $map=$Flow.reader.ReadEventMap([int]$Expected.warId)
    if($map.Root -eq $root -and ($map.InputEnabled -or $map.ListInputEnabled)){$destination='expected-event-map'}
   }elseif($terminal.WarId -le 0 -and (Test-FgoTerminalHome $ui $terminal.Terminal)){
    $target=$Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId);Assert-FgoEventTarget $target $Expected
    $null=Get-FgoEventEntrance $ui $target;$destination='owned-home-with-uncovered-expected-event-entrance'
   }elseif($terminal.WarId -gt 0){throw 'New session returned to another event'}
  }
  if($destination){
   $key="$root/$destination"
   if($last -ceq $key){$stable++}else{$stable=1};$last=$key
  }else{$stable=0;$last=$null}
  if($stable -ge 2){
   & $Record 'terminal-item-display-superseded' @{proof='newer-verified-emulator-session-and-same-user-context-and-no-active-grant-and-owned-return-twice';previousRoot=$Saved.owner.Root;root=$root;attemptAt=$Saved.inputAtUtc;hostPid=$Flow.target.hostPid;hostStartedAt=$Flow.target.hostStartedAt;destination=$destination;inputSent=0}
   return
  }
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'New emulator session has not superseded the saved item display safely; no retry'
}
function Read-FgoTerminalRewardContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={}){
 & $CheckLimit;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Before.QuestId -ne 94162800 -or -not $Before.Owner -or $Before.Phase -ne 0 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 0){throw 'Terminal item display has no supported event context'}
 $progress=Read-FgoEventProgress $Flow 94162800 $CheckLimit
 $objective=$Flow.reader.ReadEventRequiredMissionObjective(9206,80632)
 if($progress.Owner -ne $Before.Owner -or $progress.QuestId -ne 94162800 -or $progress.Phase -ne 1 -or $progress.ClearCount -ne 1 -or $progress.ChallengeCount -ne 1 -or -not $objective.CounterPresent -or $objective.Owner -ne $Before.Owner -or $objective.MissionId -ne 80632003 -or $objective.Count -ne 1){throw 'Terminal item display event context changed'}
 return @{progress=$progress;objective=$objective}
}
function Assert-FgoTerminalRewardContextSame($Before,$After){
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Before.progress.$key -ne $After.progress.$key){throw 'Terminal reward quest context changed'}}
 Assert-FgoEventMissionObjectiveSame $Before.objective $After.objective
 foreach($key in @('CounterPresent','UserCounter','Count')){if($Before.objective.$key -cne $After.objective.$key){throw 'Terminal reward counter context changed'}}
}
function Assert-FgoTerminalItemRewardSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Terminal item display disappeared before input'}
 foreach($key in @('Root','ListRoot','Map','Fsm','Action','Manager','Machine','State','Callback','Closure','Next','NextClosure','RewardArray','Reward','SubEnd','Simple','Sys','SysClosure','Locals','RewardChain','RewardNext','Finish','OuterSimple','Occurrence','OuterChain','Touch','Overlay','Panel','Label','ItemId','Count','Message')){if($Before.$key -cne $After.$key){throw "Terminal item display changed: $key"}}
 foreach($key in @('RewardType','UserServantId','Owner','Entity')){if($Before.$key -cne $After.$key){throw "Terminal item grant identity changed: $key"}}
 foreach($key in @('Address','Panel','PanelDepth','Type','Text')){if($Before.Point.$key -cne $After.Point.$key){throw 'Terminal reward touch changed'}}
 if([Math]::Abs($Before.Point.X-$After.Point.X) -gt 0.5 -or [Math]::Abs($Before.Point.Y-$After.Point.Y) -gt 0.5){throw 'Terminal reward touch moved'}
}
function Complete-FgoTerminalItemReward {
 param($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90)
 if($Saved.kind -cne 'terminal-item-display' -or $Saved.owner.ItemId -ne 102 -or $Saved.owner.Count -ne 1 -or -not $Saved.owner.Action){throw 'Saved terminal item intent is invalid'}
 if(Test-FgoTerminalRewardNewEmulatorSession $Flow $Saved){Complete-FgoTerminalItemRewardNewSession $Flow $Expected $Saved $CheckLimit $Record -Seconds $Seconds;return}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0;$lastDestination=$null;$owner=$Saved.owner
 do{
  & $CheckLimit;$context=Read-FgoTerminalRewardContext $Flow $Expected $Saved.before $CheckLimit;Assert-FgoTerminalRewardContextSame $Saved.context $context
  $destination=$null
  try{
   $closed=$Flow.reader.ReadTerminalItemRewardClosed([ulong]$owner.Root,[ulong]$owner.ListRoot,[ulong]$owner.Map,[ulong]$owner.Action,[ulong]$owner.Label,[ulong]$owner.Manager,[ulong]$owner.Machine,[ulong]$owner.Callback,[ulong]$owner.Touch,[ulong]$owner.Overlay,[ulong]$owner.Occurrence,[ulong]$owner.OuterChain,[ulong]$owner.RewardChain)
   if($closed){
    $ui=Read-FgoEventSnapshot $Flow $CheckLimit;$terminal=Read-FgoEventMapTerminal $Flow $CheckLimit
    if($ui.SceneRoot -ne $owner.Root -or $terminal.Terminal.Root -ne $owner.Root){throw 'Terminal reward return owner changed'}
    if($terminal.WarId -eq $Expected.warId -and $terminal.EventId -eq $Expected.eventId){
     $map=$Flow.reader.ReadEventMap([int]$Expected.warId)
     if($map.Root -eq $owner.Root -and ($map.InputEnabled -or $map.ListInputEnabled)){$destination='expected-event-map'}
    }elseif($terminal.WarId -le 0 -and (Test-FgoTerminalHome $ui $terminal.Terminal)){
     $target=$Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId);Assert-FgoEventTarget $target $Expected
     $null=Get-FgoEventEntrance $ui $target;$destination='owned-home-with-uncovered-expected-event-entrance'
    }elseif($terminal.WarId -gt 0){throw 'Terminal item display returned to another event'}
   }
  }catch{if($_.Exception.GetBaseException().Message -notin @('Scene is changing','Flow state changed during read','Flow changed before snapshot validation','Event map quest list is not ready')){throw};$destination=$null}
  if($destination -and $destination -ceq $lastDestination){$stable++}elseif($destination){$stable=1}else{$stable=0}
  $lastDestination=$destination
  if($stable -ge 2){& $Record 'terminal-item-display-confirmed' @{itemId=102;count=1;proof='owned-item-display-closed-and-context-stable-and-owned-return-twice';destination=$destination;inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Terminal item display close/return is unconfirmed; no retry'
}
function Invoke-FgoTerminalItemReward {
 param($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview)
 & $CheckLimit;$owner=$Flow.reader.ReadTerminalItemReward();if(-not $owner){return $false}
 $context=Read-FgoTerminalRewardContext $Flow $Expected $Before $CheckLimit
 $ui=Read-FgoEventSnapshot $Flow $CheckLimit
 if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $owner.Root -or $owner.Point.Address -ne $owner.Overlay -or $owner.Point.Panel -ne $owner.Panel){throw 'Terminal item display has no stable owned surface'}
 Assert-FgoWidgetUncovered $ui $owner.Point;Assert-FgoFlowInputTarget $Flow
 $fresh=$Flow.reader.ReadTerminalItemReward();Assert-FgoTerminalItemRewardSame $owner $fresh
 $current=Read-FgoTerminalRewardContext $Flow $Expected $Before $CheckLimit;Assert-FgoTerminalRewardContextSame $context $current
 $ui2=Read-FgoEventSnapshot $Flow $CheckLimit
 if($ui2.Status -cne 'matched' -or $ui2.SceneChanging -or $ui2.Scene -cne 'TerminalSceneComponent' -or $ui2.SceneState -cne 'Idle' -or $ui2.SceneRoot -ne $owner.Root){throw 'Terminal reward UI changed before input'}
 Assert-FgoWidgetUncovered $ui2 $fresh.Point;$point=Get-FgoButtonTouchPoint $fresh.Point
 & $CheckLimit
 if($Preview){return @{status='preview';owner=$fresh;context=$current;x=$point.X;y=$point.Y;inputSent=0}}
 $saved=@{kind='terminal-item-display';before=$Before;context=$current;owner=$fresh;inputAtUtc=[DateTimeOffset]::UtcNow.ToString('o')}
 & $Record 'terminal-item-display-input-attempt' $saved
 Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoTerminalItemReward $Flow $Expected $saved $CheckLimit $Record
 return $true
}

