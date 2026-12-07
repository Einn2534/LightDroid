. (Join-Path $PSScriptRoot 'EventMapSupport.ps1')
function Get-FgoEventMapInterruptedSearchEvidence($Flow,$Quest,$Pending,$OriginRun){
 $runs=[IO.Path]::GetFullPath((Join-Path $Flow.repo 'artifacts/runtime/fgo-event-main/runs'))+[IO.Path]::DirectorySeparatorChar
 $origin=[IO.Path]::GetFullPath($OriginRun)
 if(-not $origin.StartsWith($runs,[StringComparison]::OrdinalIgnoreCase) -or (Split-Path $origin -Leaf) -notmatch '^[a-f0-9]{32}$' -or $Pending.action -cne 'input-attempt' -or $Pending.data.kind -cne 'support' -or $Pending.data.questId -ne $Quest.QuestId -or $Pending.data.phase -ne $Quest.Phase){throw 'Interrupted support search has no matching event origin'}
 $resultPath=Join-Path $origin 'result.json';$end=Get-Content $resultPath -Raw|ConvertFrom-Json
 if($end.status -cne 'stopped' -or $end.stage -cne 'support' -or $end.reason -cne 'Event stop was requested' -or @(Get-ChildItem $origin -Filter 'Select-FgoSupport.ps1.*.json').Count){throw 'Interrupted search requires its original stopped parent without a child receipt'}
 $events=@(Get-Content (Join-Path $origin 'events.jsonl')|ForEach-Object {$_|ConvertFrom-Json})
 $last=$events[-1]
 if($last.action -cne 'input-attempt' -or $last.data.kind -cne 'support' -or $last.data.questId -ne $Quest.QuestId -or $last.data.phase -ne $Quest.Phase){throw 'Interrupted search is not the final saved parent action'}
 $start=[DateTimeOffset]::Parse($last.at).UtcDateTime;$finish=(Get-Item $resultPath).LastWriteTimeUtc
 $dirs=@(Get-ChildItem (Join-Path $Flow.repo 'artifacts/runtime/fgo-support-actions') -Directory|Where-Object {$_.CreationTimeUtc -ge $start -and $_.CreationTimeUtc -le $finish}|Where-Object {
  $p=Join-Path $_.FullName 'initial.json';if(Test-Path $p){$v=Get-Content $p -Raw|ConvertFrom-Json;$v.questId -eq $Quest.QuestId -and $v.questPhase -eq ($Quest.Phase+1)}
 })
 if($dirs.Count -ne 1){throw 'Interrupted support search evidence is ambiguous'}
 $searchDir=$dirs[0].FullName;$files=@(Get-ChildItem $searchDir -File)
 if(@($files|Where-Object {$_.Name -notmatch '^(initial\.json|search\.jsonl|refresh\.jsonl|refreshed-[1-9][0-9]*\.json)$'}).Count -or @(Get-ChildItem $searchDir -Directory).Count){throw 'Interrupted search may contain a selection plan or input request'}
 $initial=Get-Content (Join-Path $searchDir 'initial.json') -Raw|ConvertFrom-Json
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$initial.$key -cne [string]$Flow.target.$key){throw 'Interrupted search belongs to another process'}}
 if($initial.status -cne 'matched' -or $initial.state -cne 'WaitShowFriend' -or -not @($initial.candidates).Count -or @($initial.candidates|Where-Object {-not $_.npc}).Count){throw 'Interrupted search was not NPC-only'}
 $search=@(Get-Content (Join-Path $searchDir 'search.jsonl')|ForEach-Object {$_|ConvertFrom-Json})
 if(-not $search.Count -or @($search|Where-Object {$_.matches -ne 0 -or $_.candidates -lt 1}).Count){throw 'Interrupted search previously found a selectable candidate'}
 $refresh=@(Get-Content (Join-Path $searchDir 'refresh.jsonl')|ForEach-Object {$_|ConvertFrom-Json})
 if($refresh.Count%2 -ne 0){throw 'Interrupted support refresh remains unconfirmed'}
 for($i=0;$i -lt $refresh.Count;$i+=2){if($refresh[$i].step -cne 'refresh-requested' -or $refresh[$i+1].step -cne 'refresh-confirmed' -or $refresh[$i].attempt -ne $refresh[$i+1].attempt -or $refresh[$i].attempt -ne ($i/2+1)){throw 'Interrupted support refresh sequence is unsupported'}}
 $manifest=@($files|Sort-Object Name|ForEach-Object {@{name=$_.Name;hash=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash}})
 return @{directory=$searchDir;initial=$initial;manifest=$manifest;refreshes=($refresh.Count/2);origin=$origin}
}
function Confirm-FgoEventMapInterruptedNpcSearch($Flow,$Expected,$Quest,$Before,$Pending,$Previous,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 Assert-FgoEventMapRuntime $Flow
 if($Before.QuestId -ne $Quest.QuestId -or $Before.Phase -ne $Quest.Phase -or -not $Before.Owner -or $Quest.WarId -ne $Expected.warId){throw 'Interrupted NPC search has no owned quest baseline'}
 $old=Get-Process -Id $Previous.workerPid -ErrorAction SilentlyContinue
 if($old -and $old.StartTime.ToUniversalTime().ToString('o') -eq [DateTimeOffset]::Parse($Previous.workerStartedAt).UtcDateTime.ToString('o')){throw 'Interrupted search parent is still running'}
 $origin=if($Pending.data.originRun){$Pending.data.originRun}else{$Previous.evidence}
 $evidence=Get-FgoEventMapInterruptedSearchEvidence $Flow $Quest $Pending $origin;$last=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $live=Read-FgoEventMapNpcSupport $Flow
  if($live.status -cne 'matched' -or $live.state -cne 'WaitShowFriend' -or $live.rootAddress -cne $evidence.initial.rootAddress -or $live.questId -ne $Quest.QuestId -or $live.questPhase -ne ($Quest.Phase+1)){throw 'Interrupted search no longer has its unselected support root'}
  foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$live.$key -cne [string]$Flow.target.$key){throw 'Interrupted search process changed'}}
  $receipt=Read-FgoEventMapSupportReceipt $Flow $live.managerAddress $live.rootAddress
  Assert-FgoSupportContext $live $receipt
  $r=$receipt.receipt
  if($receipt.status -cne 'receipt' -or $r.ManagerAddress -cne $live.managerAddress -or $r.RootAddress -cne $live.rootAddress -or $r.QuestId -ne $Quest.QuestId -or $r.QuestPhase -ne ($Quest.Phase+1) -or $r.OwnerState -ne 3 -or $r.State -cne 'WaitShowFriend' -or $r.SelectedSourceIndex -ne -1 -or $r.LastSelectedIndex -ne -1 -or $r.SelectedFriendCode -ne 0 -or -not $r.InputEnabled -or $r.CallbackCleared -or $r.ScreenDestroyed){throw 'Interrupted search has no positive never-selected receipt'}
  if($last){Assert-FgoSupportContext $last $live};$last=$live
  $progress=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
  foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount','Status')){if($progress.$key -ne $Before.$key){throw 'Quest progressed after interrupted support search'}}
  Start-Sleep -Milliseconds 250
 }
 $end=Get-FgoEventMapInterruptedSearchEvidence $Flow $Quest $Pending $origin
 if(($end.manifest|ConvertTo-Json -Compress) -cne ($evidence.manifest|ConvertTo-Json -Compress)){throw 'Interrupted search evidence changed during confirmation'}
 & $Record 'input-rejected' @{kind='support';questId=$Quest.QuestId;phase=$Quest.Phase;proof='stopped-NPC-only-zero-match-search-with-no-selection-plan-and-never-selected-live-list-twice';evidence=$evidence;manager=$last.managerAddress;root=$last.rootAddress;inputSent=0}
}
function Read-FgoEventMapNpcSupport($Flow){
 return (& (Join-Path $Flow.repo 'scripts/Read-FgoSupport.ps1') -Layout -AsObject)
}
function Read-FgoEventMapSupportReceipt($Flow,$Manager,$Root){
 return (& (Join-Path $Flow.repo 'scripts/Read-FgoSupport.ps1') -ReceiptManager $Manager -ReceiptRoot $Root -AsObject)
}
function Get-FgoEventMapNpcSupportPlan($Flow,$Expected,$Quest,$Settings,$Snapshot){
 Assert-FgoEventMapRuntime $Flow
 if($Settings.supportServant -or @($Settings.supportEquipment).Count){throw 'NPC support does not satisfy configured friend/equipment criteria'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Flow.target.$key -cne [string]$Snapshot.$key){throw 'NPC support process changed'}}
 if($Snapshot.status -cne 'matched' -or $Snapshot.state -cne 'WaitShowFriend' -or $Snapshot.versionCode -ne 503 -or $Snapshot.questId -ne $Quest.QuestId -or $Snapshot.questPhase -ne ($Quest.Phase+1) -or $Quest.WarId -ne $Expected.warId){throw 'NPC support belongs to another prepared quest'}
 $rows=@($Snapshot.candidates)
 if(-not $rows.Count -or $rows.Count -ne $Snapshot.totalCount -or @($rows|Where-Object {-not $_.npc -or $_.grandSupport -or $_.supportDeckId -ne 0 -or $_.source -cne 'eventUserSvtLeaderHash' -or @($_.restrictions).Count}).Count){throw 'Unsupported NPC-only support source'}
 $chosen=@($rows|Sort-Object row)[0];$p=$chosen.layout
 if(-not $chosen.identity -or -not $chosen.viewBound -or -not $p -or -not $p.fullyVisible -or $chosen.servantId -le 0 -or $chosen.level -lt 1 -or $chosen.treasureDeviceLevel -lt 1){throw 'First NPC support is not ready'}
 foreach($key in @('x','y','top','bottom','clipTop','clipBottom')){if(-not [double]::IsFinite([double]$p.$key)){throw 'Invalid NPC support geometry'}}
 if($p.x -lt 350 -or $p.x -gt 800 -or $p.y -lt 275 -or $p.y -gt 610 -or $p.top -lt $p.clipTop+4 -or $p.bottom -gt $p.clipBottom-4){throw 'NPC support is clipped'}
 $parts=@($chosen.identity -split ':');if($parts.Count -ne 4){throw 'Malformed NPC support identity'}
 return @{snapshot=$Snapshot;chosen=$chosen;fingerprint=(Get-FgoSupportFingerprint $chosen);action=@{kind='tap';x=[int][Math]::Round($p.x);y=[int][Math]::Round($p.y)}}
}
function Complete-FgoEventMapNpcSupport($Flow,$Expected,$Quest,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 $source=$Pending.plan;$chosen=$source.chosen;$parts=@($chosen.identity -split ':')
 if($Pending.kind -cne 'map-npc-support' -or $Pending.questId -ne $Quest.QuestId -or $Pending.phase -ne $Quest.Phase -or $source.snapshot.questPhase -ne ($Quest.Phase+1) -or $parts.Count -ne 4 -or $Quest.WarId -ne $Expected.warId -or $Pending.before.QuestId -ne $Quest.QuestId -or $Pending.before.Phase -ne $Quest.Phase -or -not $Pending.before.Owner){throw 'Saved NPC support belongs to another quest'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$source.snapshot.$key -cne [string]$Flow.target.$key){throw 'Saved NPC support belongs to another process'}}
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$previous=$null;$stable=0
 do{
  & $CheckLimit
  Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if(-not $ui.SceneChanging -and $ui.Scene -ceq 'PartyOrganizationRootComponent' -and $ui.SceneState -ceq 'WaitQuest'){
   $proof=$Flow.reader.ReadEventMapNpcPartyReceipt([int]$Quest.QuestId,[int]($Quest.Phase+1),[Convert]::ToUInt64($parts[3],16),[int]$chosen.servantId,[ulong]$Pending.source.NpcMasterId,[int]$chosen.level,[int]$chosen.treasureDeviceLevel,[int]$chosen.hp,[int]$chosen.atk,[int[]]@($chosen.skills|Sort-Object number|ForEach-Object id),[int[]]@($chosen.skills|Sort-Object number|ForEach-Object level))
   $progress=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
   foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($progress.$key -ne $Pending.before.$key){throw 'Quest progressed during NPC support selection'}}
   if($previous){foreach($key in @('Root','Setup','Party','Row','Follower','Leader','User','QuestId','Phase','ServantId','NpcMasterId')){if($previous.$key -ne $proof.$key){throw 'Prepared NPC support changed during confirmation'}}};$previous=$proof;$stable++
   if($stable -ge 2){& $Record 'map-npc-support-confirmed' @{questId=$Quest.QuestId;phase=$Quest.Phase;proof=$proof;verification='same-selected-NPC-in-new-owned-prepared-party-twice';inputSent=0};return}
  }else{$stable=0;$previous=$null}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'NPC support selection is unconfirmed; no retry'
}
function Invoke-FgoEventMapNpcSupport {
 param($Flow,$Expected,$Quest,$Settings,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview)
 & $CheckLimit
 $initial=Read-FgoEventMapNpcSupport $Flow;$plan=Get-FgoEventMapNpcSupportPlan $Flow $Expected $Quest $Settings $initial
 Assert-FgoFlowInputTarget $Flow
 $fresh=Read-FgoEventMapNpcSupport $Flow;Assert-FgoSupportContext $initial $fresh
 $current=Get-FgoEventMapNpcSupportPlan $Flow $Expected $Quest $Settings $fresh
 if($plan.fingerprint -cne $current.fingerprint -or ($plan.action|ConvertTo-Json -Compress) -cne ($current.action|ConvertTo-Json -Compress)){throw 'NPC support changed before input'}
 Assert-FgoEventMapSupportDrag $Flow $fresh @{anchor=$current.chosen;action=$current.action}
 $parts=@($current.chosen.identity -split ':')
 $source=$Flow.reader.ReadEventMapNpcSupportSource([Convert]::ToUInt64($fresh.managerAddress.Substring(2),16),[Convert]::ToUInt64($fresh.rootAddress.Substring(2),16),[Convert]::ToUInt64($parts[0],16),[int]$current.chosen.sourceIndex,[int]($current.chosen.row-1),[int]$Quest.QuestId,[int]($Quest.Phase+1),[Convert]::ToUInt64($parts[1],16),[Convert]::ToUInt64($parts[2],16),[Convert]::ToUInt64($parts[3],16),[int]$current.chosen.servantId)
 if(-not $source.NpcMasterId -or [Math]::Abs($source.Surface.X-$current.action.x) -gt 0.5 -or [Math]::Abs($source.Surface.Y-$current.action.y) -gt 0.5){throw 'NPC support source moved before input'}
 Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 $progress=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
 foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount','Status')){if($Before.$key -ne $progress.$key){throw 'Quest progressed before NPC support selection'}}
 Assert-FgoEventMapSupportDrag $Flow $fresh @{anchor=$current.chosen;action=$current.action}
 if($Preview){return @{plan=$current;source=$source;inputSent=0}}
 $intent=@{kind='map-npc-support';questId=$Quest.QuestId;phase=$Quest.Phase;before=$Before;plan=$current;source=$source}
 & $CheckLimit;& $Record 'map-npc-support-attempt' $intent
 Send-FgoFlowTap $Flow $current.action.x $current.action.y
 Complete-FgoEventMapNpcSupport $Flow $Expected $Quest $intent $CheckLimit $Record
}
