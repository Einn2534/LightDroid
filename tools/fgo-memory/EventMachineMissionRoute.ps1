# Navigate only to the owned quest needed by mission No.5. Each move has its
# own durable intent; resuming a move only checks its destination.
function Assert-FgoMachineMissionRouteContext($Context,$Expected,$Route,[scriptblock]$CheckLimit={},[switch]$SingleRead){
 Assert-FgoEventMapRuntime $Context
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Route.target.$key -cne [string]$Context.target.$key){throw 'Mission route belongs to another game session'}}
 $o=Read-FgoEventMissionObjectiveSource $Context $Expected 80632005;Assert-FgoEventMissionObjectiveSame $Route.objective $o
 if($o.MissionId -ne 80632005 -or $o.QuestId -ne 94162803 -or $o.SpotId -ne 920601 -or $o.Count -ne $Route.objective.Count -or $o.Count -ge $o.Target){throw 'Machine mission route is no longer needed'}
 $g=$Route.gate
 if($g.QuestId -ne 94162402 -or $g.Row.Entity -ne $o.GateEntity -or $g.Phase -ne 0 -or $g.TouchType -ne 0 -or $g.DisplayType -ne 2){throw 'Mission route has no saved interlude gate'}
 if($g.RequiredMissionId -eq 80632005){
  $freshGate=$Context.reader.ReadEventMachineMissionMapGate()
  foreach($k in @('QuestId','WarId','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','ConsumeType','Cost','RequiredMissionId')){if($g.$k -ne $freshGate.$k){throw 'Canonical machine gate changed'}}
  foreach($k in @('Info','Entity')){if($g.Row.$k -ne $freshGate.Row.$k){throw 'Canonical machine gate source changed'}}
 }elseif($g.RequiredMissionId -or $g.UnlockMessage -cnotmatch '^ミッションNo\.5達成で開放$'){throw 'Mission route has no verified No5 release'}
 & $CheckLimit;Assert-FgoEventTarget ($Context.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 if($SingleRead){$gp=$Context.reader.ReadEventProgress(94162402);$release=$Context.reader.ReadEventProgress(94163001)}else{$gp=Read-FgoEventProgress $Context 94162402 $CheckLimit;$release=Read-FgoEventProgress $Context 94163001 $CheckLimit}
 if($gp.Owner -ne $o.Owner -or $gp.QuestId -ne 94162402 -or $gp.Phase -ne 0 -or $gp.ClearCount -ne 0 -or $gp.ChallengeCount -ne 0 -or $release.Owner -ne $o.Owner -or $release.QuestId -ne 94163001 -or $release.Phase -ne 1 -or $release.ClearCount -ne 1 -or $release.ChallengeCount -ne 1){throw 'Mission route release/main progress changed'}
 return $o
}
function Get-FgoMachineMissionMapSelection($Map,$Objective){
 if(-not $Map.InputEnabled -or $Map.WarId -ne $Objective.WarId -or $Map.EventId -ne $Objective.EventId){throw 'Mission route map is not owned and ready'}
 $spots=@($Map.Spots|Where-Object {$_.SpotId -eq $Objective.SpotId -and $_.LayerId -eq $Map.LayerId -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.State -ceq 'StateMapMain'})
 if($spots.Count -ne 1){throw 'Required mission spot is not available'}
 $quests=@($spots[0].Quests|Where-Object QuestId -eq $Objective.QuestId)
 if($quests.Count -ne 1){throw 'Required mission map quest is missing or ambiguous'};$q=$quests[0]
 if($q.Row.Entity -ne $Objective.QuestEntity -or $q.WarId -ne $Objective.WarId -or $q.Type -ne 5 -or $q.AfterClear -ne 3 -or $q.Phase -notin @(0,1) -or $q.PhaseCount -ne 1 -or $q.TouchType -ne 1 -or $q.DisplayType -ne 1 -or $q.Cost -ne 40 -or $q.ConsumeType -ne 1 -or ($q.Flags -band 16396) -ne 0){throw 'Mission map target is not the supported repeat quest'}
 $all=@{WarId=$Map.WarId;EventId=$Map.EventId;Terminal=@{InputEnabled=$true};Quests=@($Map.Spots|Where-Object {$_.TouchType -eq 1 -and $_.DisplayType -eq 1}|ForEach-Object {$_.Quests})}
 if(Get-FgoEventNextQuest $all $Map.WarId){throw 'A main quest is already available; no mission route'}
 return @{quest=$q;spot=$spots[0];locked=$false}
}
function Complete-FgoMachineMissionRoutePending {
 param($Context,$Expected,$Route,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,30)][int]$Seconds=30)
 if($Pending.kind -ceq 'mission-map-camera'){Complete-FgoMachineCameraPending $Context $Expected $Route $Pending $CheckLimit $Record;return}
 if($Pending.kind -notin @('mission-map-return','mission-map-spot') -or $Pending.missionId -ne 80632005 -or $Pending.questId -ne 94162803 -or -not $Pending.source.Root -or -not $Pending.source.ListRoot -or -not $Pending.source.Map){throw 'Saved mission route move is invalid; no retry'}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0;$last=$null
 do{
  $null=Assert-FgoMachineMissionRouteContext $Context $Expected $Route $CheckLimit
  $map=Read-FgoEventMap $Context $Expected.warId $CheckLimit
  if($map.Root -ne $Pending.source.Root -or $map.ListRoot -ne $Pending.source.ListRoot -or $map.Map -ne $Pending.source.Map -or $map.EventId -ne $Expected.eventId){throw 'Mission route returned to another map owner'}
  $proof=$null
  if($Pending.kind -ceq 'mission-map-return' -and $map.InputEnabled -and -not $map.ListInputEnabled){$proof="$($map.Root)/$($map.Map)/Map Touch Enable"}
  if($Pending.kind -ceq 'mission-map-spot' -and $map.ListInputEnabled){
   $t=Read-FgoEventMapTerminal $Context $CheckLimit
   if($t.Terminal.Root -ne $map.Root -or $t.WarId -ne $Expected.warId -or $t.EventId -ne $Expected.eventId){throw 'Mission route spot opened another event'}
   $rows=@($t.Quests|Where-Object QuestId -eq 94162803)
   if($rows.Count -ne 1 -or $rows[0].Row.Entity -ne $Route.objective.QuestEntity -or $rows[0].Phase -ne $Pending.quest.Phase -or $rows[0].TouchType -ne 1 -or $rows[0].DisplayType -ne 1){throw 'Mission route did not open its requested quest list'}
   $p=Read-FgoEventProgress $Context 94162803 $CheckLimit
   foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount','Status')){if($p.$key -ne $Pending.before.$key){throw 'Mission route quest progressed before selection'}}
   $proof="$($map.Root)/$($t.Terminal.Manager)/$($rows[0].Row.Entity)/$($rows[0].Phase)"
  }
  if($proof -and $proof -ceq $last){$stable++}elseif($proof){$stable=1}else{$stable=0};$last=$proof
  if($stable -ge 2){& $Record 'mission-route-input-confirmed' @{kind=$Pending.kind;missionId=80632005;questId=94162803;proof='owned-requested-mission-route-destination-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Mission route destination is unconfirmed; no retry'
}
function Open-FgoMachineMissionQuestList {
 param($Context,$Expected,$Route,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview)
 $o=Assert-FgoMachineMissionRouteContext $Context $Expected $Route $CheckLimit
 $t=Read-FgoEventMapTerminal $Context $CheckLimit
 if($t.Terminal.InputEnabled -and @($t.Quests|Where-Object QuestId -eq 94162803).Count -eq 1){return $t}
 if($t.Terminal.InputEnabled){
  $return=$Context.reader.ReadEventMissionMapReturn([int]$Expected.warId,[int]$Expected.eventId)
  $returnReceipt=Invoke-FgoMemoryButton $Context 'icon_return_bg' -Type UISprite -MinimumY 58 -Preview:$Preview -OwnedAddress $return.Button.Address -OwnedPanel $return.Button.Panel -SnapshotValidator {
   param($v)$null=Assert-FgoMachineMissionRouteContext $Context $Expected $Route $CheckLimit -SingleRead
   $fresh=$Context.reader.ReadEventMissionMapReturn([int]$Expected.warId,[int]$Expected.eventId);Assert-FgoMissionMapReturnSame $return $fresh
   return $v.Scene -ceq 'TerminalSceneComponent' -and $v.SceneState -ceq 'Idle' -and -not $v.SceneChanging -and $v.SceneRoot -eq $return.Root
  } -BeforeSend {& $CheckLimit;& $Record 'mission-route-input-attempt' @{kind='mission-map-return';missionId=80632005;questId=94162803;source=$return}}
  if($Preview){return @{status='preview-return';owner=$return;receipt=$returnReceipt;inputSent=0}}
  Complete-FgoMachineMissionRoutePending $Context $Expected $Route @{kind='mission-map-return';missionId=80632005;questId=94162803;source=$return} $CheckLimit $Record
 }
 $cameraPreview=Show-FgoMachineMissionSpot $Context $Expected $Route $CheckLimit $Record -Preview:$Preview
 if($Preview -and $cameraPreview){return $cameraPreview}
 $before=Read-FgoEventMap $Context $Expected.warId $CheckLimit;$selection=Get-FgoMachineMissionMapSelection $before $o
 $progress=Read-FgoEventProgress $Context 94162803 $CheckLimit
 if($progress.Owner -ne $o.Owner -or $progress.QuestId -ne 94162803 -or $progress.ClearCount -lt 0 -or $progress.ClearCount -ne $progress.ChallengeCount){throw 'Mission route target has an unfinished or foreign sortie'}
 Assert-FgoEventMapSpotUncovered $before $selection (Read-FgoEventSnapshot $Context $CheckLimit);Assert-FgoFlowInputTarget $Context
 $fresh=Read-FgoEventMap $Context $Expected.warId $CheckLimit;$confirmed=Get-FgoMachineMissionMapSelection $fresh $o
 Assert-FgoEventMapSelectionSame $fresh $confirmed $before $selection
 $null=Assert-FgoMachineMissionRouteContext $Context $Expected $Route $CheckLimit
 $current=Read-FgoEventProgress $Context 94162803 $CheckLimit
 foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount','Status')){if($progress.$key -ne $current.$key){throw 'Mission route target progressed before spot input'}}
 Assert-FgoEventMapSpotUncovered $fresh $confirmed (Read-FgoEventSnapshot $Context $CheckLimit);$point=Get-FgoButtonTouchPoint $confirmed.spot.Button
 if($Preview){return @{status='preview-spot';map=$fresh;selection=$confirmed;x=$point.X;y=$point.Y;inputSent=0}}
 $saved=@{kind='mission-map-spot';missionId=80632005;questId=94162803;source=@{Root=$fresh.Root;ListRoot=$fresh.ListRoot;Map=$fresh.Map};quest=$confirmed.quest;before=$current;spotId=920601}
 & $CheckLimit;& $Record 'mission-route-input-attempt' $saved;Send-FgoFlowTap $Context $point.X $point.Y
 Complete-FgoMachineMissionRoutePending $Context $Expected $Route $saved $CheckLimit $Record
 return Read-FgoEventMapTerminal $Context $CheckLimit
}


