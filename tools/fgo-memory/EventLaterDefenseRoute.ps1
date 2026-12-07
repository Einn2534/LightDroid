function Assert-FgoLaterDefenseRouteIntent($Route){
 if($Route.kind -cne 'later-defense-route' -or $Route.target.versionCode -ne 503 -or ($Route.context.profile.GroupIds -join "/") -cne "94162302/94162303" -or $Route.context.profile.Target -ne 2 -or -not $Route.context.owner -or $Route.context.count -lt 0 -or $Route.context.count -ge 2){throw 'Unsupported saved required defense route'}
 $member=Get-FgoLaterDefenseMember $Route.context
 foreach($key in @('QuestId','SpotId','GroupId','GiftId','Name','QuestEntity','SpotEntity','GroupEntity','PhaseEntity','ReleaseQuest','ReleaseTime')){if($Route.member.$key -cne $member.$key){throw 'Required defense route target changed'}}
 $g=$Route.gate
 if($g.QuestId -ne 94162308 -or $g.Row.Entity -ne $Route.context.profile.GateEntity -or $g.Phase -ne 0 -or $g.Type -ne 1 -or $g.TouchType -ne 0 -or $g.DisplayType -ne 2 -or $g.UnlockMessage -cne (Get-FgoLaterDefenseGateMessage)){throw 'Required defense route has no exact closed gate'}
}
function Assert-FgoLaterDefenseRouteContext($Flow,$Expected,$Route,[scriptblock]$CheckLimit={},[switch]$SingleRead){
 Assert-FgoLaterDefenseRouteIntent $Route
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Route.target.$key -cne [string]$Flow.target.$key){throw 'Required defense route belongs to another session'}}
 $current=Read-FgoLaterDefenseContext $Flow $Expected $CheckLimit -SingleRead:$SingleRead;Assert-FgoLaterDefenseContextSame $Route.context $current
 if($current.count -ge 2){throw 'Required defense route is no longer needed'};return $current
}
function Get-FgoLaterDefenseMapSelection($Map,$Route){
 $c=$Route.context;$member=$Route.member
 if(-not $Map.InputEnabled -or $Map.WarId -ne 9206 -or $Map.EventId -ne 80632){throw 'Required defense map is not accepting owned input'}
 $spots=@($Map.Spots|Where-Object {$_.SpotId -eq $member.SpotId -and $_.Entity -eq $member.SpotEntity -and $_.LayerId -eq $Map.LayerId -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.State -ceq 'StateMapMain'})
 if($spots.Count -ne 1){throw 'Required defense spot is not uniquely available'}
 $quests=@($spots[0].Quests|Where-Object QuestId -eq $member.QuestId);if($quests.Count -ne 1){throw 'Required defense map quest is absent or ambiguous'}
 $t=@{WarId=9206;EventId=80632;Terminal=@{InputEnabled=$true};Quests=$quests};$null=Get-FgoLaterDefenseQuestSelection $t @{warId=9206;eventId=80632} $c $member
 $mains=@{WarId=9206;EventId=80632;Terminal=@{InputEnabled=$true};Quests=@($Map.Spots|Where-Object {$_.TouchType -eq 1 -and $_.DisplayType -eq 1}|ForEach-Object {$_.Quests}|Where-Object Type -eq 1)}
 if(Get-FgoEventNextQuest $mains 9206){throw 'A main quest is already playable; no required defense route'}
 return @{quest=$quests[0];spot=$spots[0];locked=$false}
}
function Assert-FgoLaterDefenseRouteInput($Pending,$Route){
 Assert-FgoLaterDefenseRouteIntent $Route
 if($Pending.kind -notin @('later-defense-map-return','later-defense-map-camera','later-defense-map-spot') -or $Pending.groupId -ne $Route.member.GroupId -or $Pending.questId -ne $Route.member.QuestId -or -not $Pending.source.Root -or -not $Pending.source.ListRoot -or -not $Pending.source.Map){throw 'Invalid saved required defense movement'}
 if($Pending.kind -ceq 'later-defense-map-camera'){Assert-FgoLaterDefenseCameraIntent $Pending $Route}
 if($Pending.kind -ceq 'later-defense-map-spot' -and ($Pending.spotId -ne $Route.member.SpotId -or $Pending.quest.Row.Entity -ne $Route.member.QuestEntity -or $Pending.quest.Phase -ne 0)){throw 'Required defense spot input has another target'}
}
function Complete-FgoLaterDefenseRoutePending($Flow,$Expected,$Route,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 Assert-FgoLaterDefenseRouteInput $Pending $Route
 if($Pending.kind -ceq 'later-defense-map-camera'){Complete-FgoLaterDefenseCamera $Flow $Expected $Route $Pending $CheckLimit $Record;return}
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$stable=0;$last=$null
 do{
  $null=Assert-FgoLaterDefenseRouteContext $Flow $Expected $Route $CheckLimit;$map=Read-FgoEventMap $Flow 9206 $CheckLimit
  if($map.Root -ne $Pending.source.Root -or $map.ListRoot -ne $Pending.source.ListRoot -or $map.Map -ne $Pending.source.Map){throw 'Required defense movement returned to another owner'}
  $proof=$null
  if($Pending.kind -ceq 'later-defense-map-return' -and $map.InputEnabled -and -not $map.ListInputEnabled){$proof="$($map.Root)/$($map.Map)/map"}
  if($Pending.kind -ceq 'later-defense-map-spot' -and $map.ListInputEnabled){$t=Read-FgoEventMapTerminal $Flow $CheckLimit;$s=Get-FgoLaterDefenseQuestSelection $t $Expected $Route.context $Route.member;if($t.Terminal.Root -ne $map.Root){throw 'Required defense list has another terminal'};$proof="$($map.Root)/$($s.quest.QuestId)/$($s.quest.Row.Entity)"}
  if($proof -and $proof -ceq $last){$stable++}elseif($proof){$stable=1}else{$stable=0};$last=$proof
  if($stable -ge 2){& $Record 'later-defense-route-confirmed' @{kind=$Pending.kind;groupId=$Route.member.GroupId;questId=$Route.member.QuestId;proof='same-owned-later-defense-move-destination-twice';inputSent=0};return};Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Required defense movement is unconfirmed; no retry'
}
function Open-FgoLaterDefenseQuestList($Flow,$Expected,$Route,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview,[scriptblock]$HandleNotice){
 $null=Assert-FgoLaterDefenseRouteContext $Flow $Expected $Route $CheckLimit;$t=Read-FgoEventMapTerminal $Flow $CheckLimit
 if($t.Terminal.InputEnabled -and @($t.Quests|Where-Object QuestId -eq $Route.member.QuestId).Count -eq 1){$null=Get-FgoLaterDefenseQuestSelection $t $Expected $Route.context $Route.member;return $t}
 if($t.Terminal.InputEnabled){
  $ownedReturn=$Flow.reader.ReadEventMissionMapReturn(9206,80632);$defenseFlow=$Flow;$defenseExpected=$Expected;$defenseRoute=$Route;$defenseLimit=$CheckLimit;$defenseRecord=$Record;$defenseReturn=$ownedReturn
  $receipt=Invoke-FgoMemoryButton $Flow 'icon_return_bg' -Type UISprite -MinimumY 58 -OwnedAddress $ownedReturn.Button.Address -OwnedPanel $ownedReturn.Button.Panel -Preview:$Preview -SnapshotValidator {
   param($ui)$null=Assert-FgoLaterDefenseRouteContext $defenseFlow $defenseExpected $defenseRoute $defenseLimit -SingleRead;$freshReturn=$defenseFlow.reader.ReadEventMissionMapReturn(9206,80632);Assert-FgoMissionMapReturnSame $defenseReturn $freshReturn
   return $ui.Scene -ceq 'TerminalSceneComponent' -and $ui.SceneState -ceq 'Idle' -and -not $ui.SceneChanging -and $ui.SceneRoot -eq $defenseReturn.Root
  } -BeforeSend {& $defenseLimit;Assert-FgoFlowInputTarget $defenseFlow;& $defenseRecord 'later-defense-route-input-attempt' @{kind='later-defense-map-return';groupId=$defenseRoute.member.GroupId;questId=$defenseRoute.member.QuestId;source=$defenseReturn}}
  if($Preview){return @{status='preview-return';receipt=$receipt;inputSent=0}}
  Complete-FgoLaterDefenseRoutePending $Flow $Expected $Route @{kind='later-defense-map-return';groupId=$Route.member.GroupId;questId=$Route.member.QuestId;source=$ownedReturn} $CheckLimit $Record
 }
 $camera=Show-FgoLaterDefenseSpot $Flow $Expected $Route $CheckLimit $Record -Preview:$Preview -HandleNotice $HandleNotice;if($Preview -and $camera){return $camera}
 $null=Assert-FgoLaterDefenseRouteContext $Flow $Expected $Route $CheckLimit;$map=Read-FgoEventMap $Flow 9206 $CheckLimit;$selection=Get-FgoLaterDefenseMapSelection $map $Route
 Assert-FgoEventMapSpotUncovered $map $selection (Read-FgoEventSnapshot $Flow $CheckLimit)
 $null=Assert-FgoLaterDefenseRouteContext $Flow $Expected $Route $CheckLimit -SingleRead;$fresh=$Flow.reader.ReadEventMap(9206);$confirmed=Get-FgoLaterDefenseMapSelection $fresh $Route;Assert-FgoEventMapSelectionSame $fresh $confirmed $map $selection
 $ui=Read-FgoFlowSnapshot $Flow;Assert-FgoEventMapSpotUncovered $fresh $confirmed $ui;Assert-FgoFlowInputTarget $Flow;$point=Get-FgoButtonTouchPoint $confirmed.spot.Button
 if($Preview){return @{status='preview-spot';x=$point.X;y=$point.Y;inputSent=0}}
 $pending=@{kind='later-defense-map-spot';groupId=$Route.member.GroupId;questId=$Route.member.QuestId;spotId=$Route.member.SpotId;source=@{Root=$fresh.Root;ListRoot=$fresh.ListRoot;Map=$fresh.Map};quest=$confirmed.quest}
 & $CheckLimit;& $Record 'later-defense-route-input-attempt' $pending;Send-FgoFlowTap $Flow $point.X $point.Y;Complete-FgoLaterDefenseRoutePending $Flow $Expected $Route $pending $CheckLimit $Record
 return Read-FgoEventMapTerminal $Flow $CheckLimit
}
function Open-FgoLaterDefenseQuest($Flow,$Expected,$Selection,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 $saved=@{kind='later-defense';context=$Selection.context;member=$Selection.member;before=$Selection.before;target=$Selection.target};$previous=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoLaterDefenseSortieNeeded $Flow $Expected $saved $CheckLimit
  $terminal=$Flow.reader.ReadEventMapQuestList();$current=Get-FgoLaterDefenseQuestSelection $terminal $Expected $Selection.context $Selection.member;Assert-FgoEventQuestSame $current.quest $Selection.quest
  if($previous){Assert-FgoEventQuestSame $previous.quest $current.quest};$ui=Read-FgoFlowSnapshot $Flow;$button=$current.quest.Row.Button
  if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $terminal.Terminal.Root -or -not $button.FullyVisible){throw 'Required defense row is not stably visible'}
  Assert-FgoWidgetUncovered $ui $button;Assert-FgoFlowInputTarget $Flow;$previous=$current
 }
 if($Preview){return @{status='preview-quest';questId=$Selection.member.QuestId;x=$button.X;y=$button.Y;inputSent=0}}
 & $CheckLimit;Assert-FgoFlowInputTarget $Flow;& $Record 'input-attempt' @{kind='quest';questId=$Selection.member.QuestId;phase=0;x=$button.X;y=$button.Y;laterDefenseGroup=$Selection.member.GroupId};Send-FgoFlowTap $Flow ([int][Math]::Round($button.X)) ([int][Math]::Round($button.Y))
}
