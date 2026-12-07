# Event80639's idle map entry, followed by the existing list/point/battle flow.
. (Join-Path $PSScriptRoot 'EventMapJoinNotice.ps1')
. (Join-Path $PSScriptRoot 'EventMapServantDetail.ps1')
. (Join-Path $PSScriptRoot 'EventPointMapUnstarted.ps1')
. (Join-Path $PSScriptRoot 'EventPointNpcParty.ps1')
. (Join-Path $PSScriptRoot 'EventPointNpReward.ps1')
. (Join-Path $PSScriptRoot 'EventPointFarm.ps1')
. (Join-Path $PSScriptRoot 'EventPointFarmUnstarted.ps1')
. (Join-Path $PSScriptRoot 'EventPointFarmCamera.ps1')
. (Join-Path $PSScriptRoot 'EventPointMainCamera.ps1')
function Read-FgoPointMapObservation([scriptblock]$Read,[scriptblock]$CheckLimit={}){
 $until=[DateTimeOffset]::UtcNow.AddSeconds(15)
 do{
  & $CheckLimit
  try{return & $Read}catch{
   if($_.Exception.GetBaseException().Message -cnotin @('Scene is changing','Story scene is changing','Flow state changed during read','Flow changed before snapshot validation','Pointer outside supported user address space','Event map camera transform disagrees','Event map quest list is not ready','Event support list is not ready','Party arrow collider projection is changing') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 250
  }
 }while($true)
}
function Assert-FgoPointMapRuntime($Flow,$Settings){
 $fixedFarm=$Settings.farmMode -and $Settings.expectedMasterSkill -and $Settings.expectedQuest.questId -eq 94164108 -and $Flow.target.versionCode -eq 506
 if((-not $Settings.pointMapNavigation -and -not $fixedFarm) -or $Settings.navigationType -cne 'list' -or $Flow.target.versionCode -notin @(505,506) -or $Settings.expectedEvent.warId -ne 9208 -or $Settings.expectedEvent.eventId -ne 80639){throw 'Unsupported point-event map runtime or target'}
 Assert-FgoFlowReadTarget $Flow
 Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9208,80639)) $Settings.expectedEvent
}
function Assert-FgoPointMapPartySupported($Flow,$Settings,$Quest){
 if(-not $Settings.pointMapNavigation -or $Quest.QuestId -ne 94164003){return}
 Assert-FgoPointMapRuntime $Flow $Settings
 $setup=$Flow.reader.ReadEventSetup()
 if($setup.QuestId -ne $Quest.QuestId -or $setup.Phase -ne ($Quest.Phase+1)){throw 'Point-event party belongs to another quest'}
 $party=$Flow.reader.ReadPointNpcParty505()
 if(-not $party.Ready -or $party.Root -ne $setup.Root -or $party.Setup -ne $setup.Setup -or $party.QuestId -ne 94164003 -or $party.Phase -ne 1 -or $party.EventId -ne 80639){throw 'Unsupported point-event NPC party or unready required deck; no start input sent'}
}
function Read-FgoPointMap($Flow,$Settings,[scriptblock]$CheckLimit={},[scriptblock]$HandleReward){
 # Closing a source-owned notice and its queued acquisition displays belongs
 # to this same bounded wait. It must not exhaust the ordinary map-only wait.
 $until=[DateTimeOffset]::UtcNow.AddSeconds($(if($HandleReward){90}else{30}))
 do{
  & $CheckLimit;Assert-FgoPointMapRuntime $Flow $Settings
  $map=$null
  try{$map=$Flow.reader.ReadPointEventMap505();if($map.InputEnabled -or $map.ListInputEnabled){return $map}}catch{
   if($_.Exception.GetBaseException().Message -notin @('Scene is changing','Flow state changed during read','Flow changed before snapshot validation','Pointer outside supported user address space','Event map camera transform disagrees','Event map quest list is not ready')){throw}
  }
  if($map -and $map.State -ceq 'State Roring' -and $HandleReward){
   $null=& $HandleReward
   # The handler may return to HOME and destroy the map's war entity. Give
   # the outer terminal/home observer control before another full map read.
   return @{ReobserveTerminal=$true;InputEnabled=$false;ListInputEnabled=$false}
  }
  if([DateTimeOffset]::UtcNow -ge $until){throw 'Point-event map did not settle; no input sent'}
  Start-Sleep -Milliseconds 250
 }while($true)
}
function Read-FgoPointMapBattleCompletion {
 param($Flow,$Settings,$Quest,$Identity,$Before,$BattleContext,$ResultOwner,[scriptblock]$CheckLimit)
 & $CheckLimit
 try{
  Assert-FgoPointMapRuntime $Flow $Settings
  return Read-FgoEventMapBattleCompletion $Flow $Quest $Identity $Before $BattleContext $ResultOwner $Settings.expectedEvent $CheckLimit
 }catch{
  # An input-free observation may straddle the old battle and new terminal.
  # ResultFlow retains its pending Next and its original bounded deadline.
  if($_.Exception.GetBaseException().Message -cin @('Scene is changing','Story scene is changing','Flow state changed during read','Flow changed before snapshot validation','Pointer outside supported user address space')){return $null}
  throw
 }
}
function Confirm-FgoPointMapResultStoryPending {
 param($Flow,$Settings,$Quest,$Before,$Pending,[ulong]$ScriptClass,[scriptblock]$CheckLimit={})
 if($Pending.action -cne 'battle-input-attempt' -or $Pending.data.action -cne 'result-Next' -or $Pending.data.questId -ne $Quest.QuestId -or $Pending.data.phase -ne ($Quest.Phase+1) -or
  $Pending.data.environment -cnotmatch '^0x[0-9A-Fa-f]+$' -or -not $Before.Owner -or $Before.QuestId -ne $Quest.QuestId -or $Before.Phase -ne $Quest.Phase){throw 'Pending point-map result has no matching quest baseline'}
 $previous=$null;$lastProgress=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoPointMapRuntime $Flow $Settings
  $ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if($pass -eq 0 -and $ui.Scene -cne 'BattleScriptRootComponent'){return $null}
  if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'BattleScriptRootComponent' -or -not $ui.SceneRoot){throw 'Pending point-map result has no stable post-battle story'}
  $story=Read-FgoEventStory $Flow $ScriptClass $CheckLimit
  if(-not $story.Active -or -not $story.Manager -or -not $story.Callback -or $story.SceneRoot -ne $ui.SceneRoot -or $story.QuestId -ne $Quest.QuestId -or $story.Phase -ne ($Quest.Phase+1)){throw 'Post-battle point-map story belongs to another quest'}
  $after=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
  $expectedClears=$Before.ClearCount+$(if(($Quest.Phase+1) -eq $Quest.PhaseCount){1}else{0})
  if($after.Owner -ne $Before.Owner -or $after.QuestId -ne $Quest.QuestId -or $after.Phase -ne ($Quest.Phase+1) -or $after.ClearCount -ne $expectedClears -or $after.ChallengeCount -ne ($Before.ChallengeCount+1) -or $after.Status -ne 0){throw 'Post-battle point-map story has no exact completed phase proof'}
  if($previous){
   foreach($key in @('Manager','Callback','SceneRoot','QuestId','Phase')){if($story.$key -ne $previous.$key){throw 'Post-battle story owner changed during result reconciliation'}}
   foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($after.$key -ne $lastProgress.$key){throw 'Post-battle quest progress changed during result reconciliation'}}
  }
  $previous=$story;$lastProgress=$after
  if($pass -eq 0){Start-Sleep -Milliseconds 250}
 }
 return @{kind='point-map-result-story';questId=$Quest.QuestId;phase=($Quest.Phase+1);after=$after;proof='same-owned-post-battle-story-and-exact-phase-progress-twice';inputSent=0}
}
function Get-FgoPointMapSelection($Map){
 if(-not $Map.InputEnabled -or $Map.WarId -ne 9208 -or $Map.EventId -ne 80639 -or $Map.MapId -notin @(9208,9209)){throw 'Point-event map is not ready'}
 $spots=@($Map.Spots|Where-Object {$_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.LayerId -eq $Map.LayerId -and $_.State -ceq 'StateMapMain'})
 $quests=@($spots|ForEach-Object {$_.Quests});$adapter=@{Terminal=@{InputEnabled=$true};WarId=$Map.WarId;EventId=$Map.EventId;Quests=$quests}
 $quest=Get-FgoEventNextQuest $adapter $Map.WarId -MainTypeOnly;$locked=$false
 if(-not $quest){
  $gates=@($quests|Where-Object {$_.Type -eq 1 -and $_.WarId -eq $Map.WarId -and $_.AfterClear -in @(1,5) -and $_.TouchType -eq 0 -and $_.DisplayType -eq 2 -and $_.Phase -lt $_.PhaseCount -and ($_.Flags -band 16396) -eq 0}|Sort-Object Chapter,Priority,QuestId)
  if($gates.Count){$quest=$gates[0];$locked=$true}
 }
 if(-not $quest){return $null}
 $owners=@($spots|Where-Object {@($_.Quests|Where-Object QuestId -eq $quest.QuestId).Count -eq 1})
 if($owners.Count -ne 1){throw 'Point-event quest has no unique spot owner'}
 return @{quest=$quest;spot=$owners[0];locked=$locked}
}
function Test-FgoFixedFarmMapQuest($Quest){
 return $Quest.QuestId -eq 94164108 -and $Quest.WarId -eq 9208 -and $Quest.Name -ceq '【GUNMA巡り】山頂にて響けこだま' -and
  $Quest.Phase -eq 1 -and $Quest.PhaseCount -eq 1 -and $Quest.Type -eq 5 -and $Quest.AfterClear -eq 3 -and
  $Quest.TouchType -eq 1 -and $Quest.DisplayType -eq 1 -and $Quest.ConsumeType -eq 1 -and $Quest.Cost -eq 40 -and $Quest.Flags -eq 549755813888
}
function Test-FgoFixedFarmMapBoard($Terminal){
 $rows=@($Terminal.Quests|Where-Object QuestId -eq 94164108)
 return $rows.Count -eq 1 -and (Test-FgoFixedFarmMapQuest $rows[0])
}
function Get-FgoFixedFarmMapSelection($Map){
 if(-not $Map.InputEnabled -or $Map.ListInputEnabled -or $Map.WarId -ne 9208 -or $Map.EventId -ne 80639){throw 'The 90++ map is not accepting spot input'}
 $spots=@($Map.Spots|Where-Object {$_.Name -ceq '青城山山頂' -and $_.LayerId -eq $Map.LayerId -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.State -ceq 'StateMapMain'})
 if(-not $spots.Count){return $null}
 if($spots.Count -ne 1 -or -not (Test-FgoFixedFarmMapBoard $spots[0])){throw 'The 90++ quest has no unique playable mountain spot'}
 $quest=@($spots[0].Quests|Where-Object QuestId -eq 94164108)[0]
 return @{quest=$quest;spot=$spots[0]}
}
function Assert-FgoPointEntryGrantSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Point-entry grant source disappeared before input'}
 foreach($key in @('Root','ListRoot','Map','Fsm','Action','Manager','Machine','State','Callback','CallbackTarget','Touch','Overlay','TouchParent','Panel','ServantId','Kind')){if($Before.$key -cne $After.$key){throw 'Point-entry grant source changed before input'}}
 foreach($key in @('Address','Panel','PanelDepth','Type','Text')){if($Before.TouchPoint.$key -cne $After.TouchPoint.$key){throw 'Point-entry grant touch changed before input'}}
 # The owned prompt pulses in scale. Its native reader verifies its center
 # twice; input still needs a stable center inside both observed rectangles.
 foreach($key in @('X','Y')){if([Math]::Abs($Before.TouchPoint.$key-$After.TouchPoint.$key) -gt 0.5){throw 'Point-entry grant geometry moved before input'}}
 foreach($source in @($Before,$After)){
  $p=$source.TouchPoint
  if($p.X-$p.Left -lt 12 -or $p.Right-$p.X -lt 12 -or $p.Y-$p.Top -lt 12 -or $p.Bottom-$p.Y -lt 12){throw 'Point-entry grant has no stable interior'}
 }
}
function Assert-FgoPointEntryGrantProgress($Target,$Grant,$Before,$Inventory){
 if($Grant.ServantId -eq 9809900){
  if($Before.Owner -ne $Inventory.Owner){throw 'Point-entry grant progress and inventory owners disagree'}
  if($Target.versionCode -ne 506 -or $Before.QuestId -ne 94164604 -or -not $Before.Entity -or
     $Before.Phase -ne 1 -or $Before.ClearCount -ne 1 -or $Before.ChallengeCount -ne 1 -or $Before.Status -ne 0){throw 'Raid finale grant requires its owned first clear'}
 }elseif($Before.QuestId -ne 94164001){throw 'Point-entry grant has no first-main context'}
}
function Complete-FgoPointMapPending {
 param($Flow,$Settings,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=30)
 if($Saved.kind -ceq 'farm-camera'){Complete-FgoPointFarmCamera $Flow $Settings $Saved $CheckLimit $Record -Seconds ([Math]::Min($Seconds,60));return}
 if($Saved.kind -ceq 'main-camera'){Complete-FgoPointMainCamera $Flow $Settings $Saved $CheckLimit $Record -Seconds ([Math]::Min($Seconds,60));return}
 if($Saved.kind -cnotin @('spot','return','entrance','grant','join','detail','np-notice') -or $Saved.warId -ne 9208 -or $Saved.eventId -ne 80639 -or $Saved.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Flow.target)){throw 'Saved point-map input belongs to another process or event; no retry'}
 if($Saved.kind -ceq 'np-notice'){Assert-FgoPointNpNoticeIntent $Saved}
 if($Saved.kind -ceq 'spot' -and (-not $Saved.map.Root -or -not $Saved.selection.quest.QuestId -or $Saved.before.QuestId -ne $Saved.selection.quest.QuestId -or -not $Saved.before.Owner)){throw 'Saved point-map spot has no owned quest baseline'}
 if($Saved.kind -ceq 'return' -and (-not $Saved.source.Root -or -not $Saved.source.Map -or -not $Saved.source.Owner)){throw 'Saved point-map return has no owner'}
 if($Saved.kind -ceq 'entrance' -and (-not $Saved.homeRoot -or $Saved.banner -cne $Flow.reader.ReadEventTarget(9208,80639).Banner)){throw 'Saved point-map entrance has no matching live banner'}
 if($Saved.kind -ceq 'grant'){
  if($Saved.grant.Kind -cne 'point-entry-grant' -or $Saved.grant.ServantId -notin @(705500,9809910,9809900) -or -not $Saved.grant.Action -or -not $Saved.before.Owner){throw 'Saved point-map entry grant has no owned source'}
  Assert-FgoPointEntryGrantProgress $Flow.target $Saved.grant $Saved.before $Saved.inventory
 }
 if($Saved.kind -ceq 'join' -and ($Saved.notice.ServantId -ne 705500 -or -not $Saved.notice.Dialog -or -not $Saved.notice.Action -or -not $Saved.before.Owner)){throw 'Saved point-map join close has no owned source'}
 if($Saved.kind -ceq 'detail' -and ($Saved.source.Kind -cne 'point-entry-detail' -or $Saved.source.ServantId -ne 705500 -or -not $Saved.detail.Dialog -or -not $Saved.commonClass -or -not $Saved.before.Owner)){throw 'Saved point-map detail close has no owned source'}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0;$last=$null
 do{
  & $CheckLimit;Assert-FgoPointMapRuntime $Flow $Settings
  try{
  if($Saved.kind -ceq 'np-notice'){
   $n=$Saved.source
   $ready=$Flow.reader.ReadPointNpNoticeClosed505([ulong]$n.Owner,[ulong]$n.CommonClass,[ulong]$n.Root,[ulong]$n.ListRoot,[ulong]$n.Map,[ulong]$n.Action,[ulong]$n.State,[ulong]$n.Dialog)
   if($ready){Assert-FgoPointNpNoticeUnchanged $Flow $Saved $CheckLimit;$key="$($n.Root)/$($n.Action)/$($n.Dialog)/np-notice-closed"}
  }elseif($Saved.kind -ceq 'detail'){
   $g=$Saved.source
   $proof=$Flow.reader.ReadPointMapEntryDetailClosed505([ulong]$Saved.commonClass,[ulong]$Saved.detail.Dialog,[ulong]$g.Root,[ulong]$g.ListRoot,[ulong]$g.Map,[ulong]$g.Action,[ulong]$g.Manager,[ulong]$g.Machine,[ulong]$g.State,[ulong]$g.Callback,[ulong]$g.CallbackTarget)
   $ready=[bool]$proof
   if($ready){
    $after=Read-FgoEventProgress $Flow 94164001 $CheckLimit
    foreach($field in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($after.$field -ne $Saved.before.$field){throw 'Quest context changed during entry detail close'}}
    $inventory=$Flow.reader.ReadSilverApInventory()
    if($inventory.Owner -ne $Saved.before.Owner){throw 'Entry detail inventory owner changed'}
    foreach($field in @('Silver','Gold','Bronze','BlueBronze','Stone')){if($inventory.$field -lt $Saved.inventory.$field){throw 'A protected resource decreased during entry detail close'}}
    $key="$($g.Root)/$($g.Action)/$proof"
   }
  }elseif($Saved.kind -ceq 'join'){
   $n=$Saved.notice
   $ready=$Flow.reader.ReadPointMapEntryJoinClosed505([ulong]$n.Root,[ulong]$n.ListRoot,[ulong]$n.Map,[ulong]$n.Action,[ulong]$n.Script,[ulong]$n.Dialog)
   if($ready){
    $after=Read-FgoEventProgress $Flow 94164001 $CheckLimit
    foreach($field in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($after.$field -ne $Saved.before.$field){throw 'Quest context changed during temporary join close'}}
    $inventory=$Flow.reader.ReadSilverApInventory()
    if($inventory.Owner -ne $Saved.before.Owner){throw 'Join notice inventory owner changed'}
    foreach($field in @('Silver','Gold','Bronze','BlueBronze','Stone')){if($inventory.$field -lt $Saved.inventory.$field){throw 'A protected resource decreased during join notice close'}}
    $key="$($n.Root)/$($n.Dialog)/closed"
   }
  }elseif($Saved.kind -ceq 'grant'){
   $g=$Saved.grant
   $proof=$Flow.reader.ReadPointMapEntryGrantAdvanced505([ulong]$g.Root,[ulong]$g.ListRoot,[ulong]$g.Map,[ulong]$g.Action,[ulong]$g.Manager,[ulong]$g.Machine,[ulong]$g.State,[ulong]$g.Callback,[ulong]$g.CallbackTarget,[int]$g.ServantId)
   $ready=[bool]$proof
   if($ready){
    $after=Read-FgoEventProgress $Flow ([int]$Saved.before.QuestId) $CheckLimit
    foreach($field in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($after.$field -ne $Saved.before.$field){throw 'Quest context changed during entry grant touch'}}
    $inventory=$Flow.reader.ReadSilverApInventory()
    if($inventory.Owner -ne $Saved.before.Owner){throw 'Entry grant inventory owner changed'}
    foreach($field in @('Silver','Gold','Bronze','BlueBronze','Stone')){if($inventory.$field -lt $Saved.inventory.$field){throw 'A protected resource decreased during entry grant touch'}}
    $key="$($g.Root)/$($g.Action)/$proof"
   }
  }elseif($Saved.kind -ceq 'entrance'){
   $terminal=$Flow.reader.ReadPointMapTerminal505()
   $ready=$terminal.WarId -eq 9208 -and $terminal.EventId -eq 80639
   if($ready){$map=Read-FgoPointMap $Flow $Settings $CheckLimit;$ready=$map.InputEnabled -or $map.ListInputEnabled;$key="$($map.Root)/$($map.Map)/$($map.MapId)"}
  }elseif($Saved.kind -ceq 'spot'){
   $terminal=$Flow.reader.ReadEventMapQuestList();$ready=Test-FgoEventMapOpenedList $terminal $Saved.map $Saved.selection
   if($ready){
    $progress=Read-FgoEventProgress $Flow ([int]$Saved.before.QuestId) $CheckLimit
    foreach($field in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($progress.$field -ne $Saved.before.$field){throw 'Quest progressed during point-map spot input'}}
    $key="$($terminal.Terminal.Root)/$($terminal.Terminal.Manager)/$($Saved.selection.quest.QuestId)/$($Saved.selection.quest.Phase)"
   }
  }else{
   $map=Read-FgoPointMap $Flow $Settings $CheckLimit
   $ready=$map.InputEnabled -and -not $map.ListInputEnabled -and $map.Root -eq $Saved.source.Root -and $map.ListRoot -eq $Saved.source.ListRoot -and $map.Map -eq $Saved.source.Map
   if($Flow.reader.ReadSilverApInventory().Owner -ne $Saved.source.Owner){throw 'Point-map return user changed'}
   if($ready){$key="$($map.Root)/$($map.Map)/$($map.MapId)/$($map.State)"}
  }
  }catch{
   if($_.Exception.GetBaseException().Message -cnotin @('Scene is changing','Event map quest list is not ready','Flow state changed during read','Flow changed before snapshot validation','Pointer outside supported user address space','Invalid list viewport','Event map camera transform disagrees')){throw}
   $ready=$false
  }
  if($ready -and $key -ceq $last){$stable++}elseif($ready){$stable=1}else{$stable=0};$last=if($ready){$key}else{$null}
  if($stable -ge 2){
   & $Record 'point-map-input-confirmed' @{kind=$Saved.kind;questId=$Saved.selection.quest.QuestId;proof='same-owned-point-map-destination-and-unchanged-quest-twice';inputSent=0}
   if($Saved.kind -ceq 'spot'){return $terminal};return
  }
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Point-map input destination is unconfirmed; no retry'
}
function Open-FgoPointMapQuestList {
 param($Flow,$Settings,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[scriptblock]$HandleReward,$FarmContext=$null)
 Assert-FgoPointMapRuntime $Flow $Settings
 $fixedFarm=$Settings.farmMode -and $Settings.expectedMasterSkill
 if($FarmContext){Assert-FgoPointFarmContextShape $FarmContext;if($FarmContext.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Flow.target)){throw 'Point-farm context belongs to another process'}}
 if($Saved){$terminal=Complete-FgoPointMapPending $Flow $Settings $Saved $CheckLimit $Record -Seconds $(if($Saved.kind -cin @('grant','join','detail')){90}else{30});if($terminal){return $terminal}}
 $sceneReadyUntil=[DateTimeOffset]::UtcNow.AddSeconds(90)
 for($step=0;$step -lt 6;$step++){
  & $CheckLimit;Assert-FgoPointMapRuntime $Flow $Settings
  $currentUi=Read-FgoEventSnapshot $Flow $CheckLimit
  if($currentUi.Scene -ceq 'EventRewardRootComponent'){
   $reward=$Flow.reader.ReadEventRewardPanel(9208)
   if(-not $HandleReward -or $reward.EventId -ne 80639 -or $reward.Root -ne $currentUi.SceneRoot){throw 'Point-map continuation has no owned reward-panel handler'}
   $null=& $HandleReward;continue
  }
  $terminal=Read-FgoPointMapObservation {$Flow.reader.ReadPointMapTerminal505()} $CheckLimit
  if($terminal.WarId -le 0){
   $target=$Flow.reader.ReadEventTarget(9208,80639)
   $screen=Read-FgoEventSnapshot $Flow $CheckLimit
   if(-not (Test-FgoTerminalHome $screen $terminal.Terminal)){
    $inventory=Read-FgoPointMapObservation {$Flow.reader.ReadSilverApInventory()} $CheckLimit
    $common=Resolve-FgoFlowCommonUiClass $Flow
    $grant=Read-FgoPointMapObservation {$Flow.reader.ReadPointMapEntryGrant505([ulong]$inventory.Owner,$common)} $CheckLimit
    if(-not $grant){
     $scriptClass=Get-FgoEventStoryClass $Flow
     $notice=Read-FgoPointMapObservation {$Flow.reader.ReadPointMapEntryJoin505([ulong]$inventory.Owner,$scriptClass)} $CheckLimit
     if($notice){
      $before=Read-FgoEventProgress $Flow 94164001 $CheckLimit
      $intent=@{kind='join';warId=9208;eventId=80639;notice=$notice;before=$before;inventory=$inventory;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target)}
      $null=Invoke-FgoMemoryButton $Flow '閉じる' -RequiredText $notice.Title -OwnedAddress $notice.Button.Address -OwnedPanel $notice.Button.Panel -SnapshotValidator {
       param($v)& $CheckLimit;Assert-FgoPointMapRuntime $Flow $Settings
       $fresh=Read-FgoPointMapObservation {$Flow.reader.ReadPointMapEntryJoin505([ulong]$inventory.Owner,$scriptClass)} $CheckLimit;Assert-FgoEventMapJoinNoticeSame $notice $fresh
       return -not $v.SceneChanging -and $v.SceneRoot -eq $fresh.Root
      } -BeforeSend {& $CheckLimit;& $Record 'point-map-input-attempt' $intent}
      $null=Complete-FgoPointMapPending $Flow $Settings $intent $CheckLimit $Record -Seconds 90
      $sceneReadyUntil=[DateTimeOffset]::UtcNow.AddSeconds(90);continue
     }
     $entry=Read-FgoPointMapObservation {$Flow.reader.ReadPointMapEntryDetail505([ulong]$inventory.Owner,$common)} $CheckLimit
     if($entry){
      $detail=$entry.Detail;$source=$entry.Source;$before=Read-FgoEventProgress $Flow 94164001 $CheckLimit
      $intent=@{kind='detail';warId=9208;eventId=80639;detail=$detail;source=$source;commonClass=$common;before=$before;inventory=$inventory;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target)}
      $null=Invoke-FgoMemoryButton $Flow 'btn_servantdetail_return2' -Type UISprite -MinimumY 58 -OwnedAddress $detail.Button.Address -OwnedPanel $detail.Button.Panel -SnapshotValidator {
       param($v)& $CheckLimit;Assert-FgoPointMapRuntime $Flow $Settings
       $fresh=Read-FgoPointMapObservation {$Flow.reader.ReadPointMapEntryDetail505([ulong]$inventory.Owner,$common)} $CheckLimit
       if(-not $fresh){throw 'Point-entry detail source disappeared before return'}
       Assert-FgoEventMapServantDetailSame $detail $fresh.Detail
       foreach($key in @('Root','ListRoot','Map','Fsm','Action','Manager','Machine','State','Callback','CallbackTarget','Kind','ServantId')){if($source.$key -cne $fresh.Source.$key){throw 'Point-entry detail action changed before return'}}
       return -not $v.SceneChanging -and $v.SceneRoot -eq $fresh.Detail.Root
      } -BeforeSend {& $CheckLimit;& $Record 'point-map-input-attempt' $intent}
      $null=Complete-FgoPointMapPending $Flow $Settings $intent $CheckLimit $Record -Seconds 90
      $sceneReadyUntil=[DateTimeOffset]::UtcNow.AddSeconds(90);continue
     }
     if([DateTimeOffset]::UtcNow -ge $sceneReadyUntil){throw 'Point-map deferred reward did not return to an owned map or home'}
     if($HandleReward){$null=& $HandleReward}
     $step--;Start-Sleep -Milliseconds 250;continue
    }
    Assert-FgoWidgetUncovered $screen $grant.TouchPoint
    Assert-FgoFlowInputTarget $Flow
    $fresh=Read-FgoPointMapObservation {$Flow.reader.ReadPointMapEntryGrant505([ulong]$inventory.Owner,$common)} $CheckLimit;Assert-FgoPointEntryGrantSame $grant $fresh
    Assert-FgoWidgetUncovered (Read-FgoEventSnapshot $Flow $CheckLimit) $fresh.TouchPoint
    $grantQuest=if($fresh.ServantId -eq 9809900){94164604}else{94164001}
    $before=Read-FgoEventProgress $Flow $grantQuest $CheckLimit
    Assert-FgoPointEntryGrantProgress $Flow.target $fresh $before $inventory
    $intent=@{kind='grant';warId=9208;eventId=80639;grant=$fresh;before=$before;inventory=$inventory;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target)}
    Assert-FgoFlowInputTarget $Flow
    & $CheckLimit;& $Record 'point-map-input-attempt' $intent
    Send-FgoFlowTap $Flow ([int][Math]::Round($fresh.TouchPoint.X)) ([int][Math]::Round($fresh.TouchPoint.Y))
    $null=Complete-FgoPointMapPending $Flow $Settings $intent $CheckLimit $Record -Seconds 90;continue
   }
   $banner=Get-FgoEventEntrance $screen $target
   $intent=@{kind='entrance';warId=9208;eventId=80639;homeRoot=$terminal.Terminal.Root;banner=$target.Banner;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target)}
   $null=Invoke-FgoMemoryButton $Flow $target.Banner -Type UISprite -OwnedAddress $banner.Address -OwnedPanel $banner.Panel -SnapshotValidator {
    param($v)& $CheckLimit;Assert-FgoPointMapRuntime $Flow $Settings
    $pointHomeTerminal=$Flow.reader.ReadPointMapTerminal505()
    if(-not (Test-FgoTerminalHome $v $pointHomeTerminal.Terminal) -or $pointHomeTerminal.Terminal.Root -ne $intent.homeRoot -or $pointHomeTerminal.WarId -gt 0){throw 'Point-map home changed before entrance'}
    return (Get-FgoEventEntrance $v ($Flow.reader.ReadEventTarget(9208,80639))).Address -eq $banner.Address
   } -BeforeSend {& $CheckLimit;& $Record 'point-map-input-attempt' $intent}
   $null=Complete-FgoPointMapPending $Flow $Settings $intent $CheckLimit $Record;continue
  }
  if($terminal.WarId -ne 9208 -or $terminal.EventId -ne 80639){throw 'Point-map navigation returned to another event'}
  if($FarmContext){
   $retirement=Confirm-FgoPointFarmMainUnlocked $Flow $Settings $FarmContext $CheckLimit
   if($retirement){& $Record 'point-farm-context-retired' $retirement;$FarmContext=$null}
  }
  if($terminal.Terminal.InputEnabled){
   if($FarmContext){
    $farmBoard=Add-FgoPointFarmGate $Flow $Settings $terminal $FarmContext
    if(Test-FgoPointFarmLocalBoard $farmBoard $Settings){return $farmBoard}
   }elseif($fixedFarm){
    if(Test-FgoFixedFarmMapBoard $terminal){return $terminal}
   }elseif(Test-FgoEventMapListHasMain $terminal){return $terminal}
   $source=$Flow.reader.ReadEventMissionMapReturn(9208,80639)
   $intent=@{kind='return';warId=9208;eventId=80639;source=$source;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target)}
   $null=Invoke-FgoMemoryButton $Flow 'icon_return_bg' -Type UISprite -MinimumY 58 -OwnedAddress $source.Button.Address -OwnedPanel $source.Button.Panel -SnapshotValidator {
    param($v)& $CheckLimit;Assert-FgoPointMapRuntime $Flow $Settings
    $current=$Flow.reader.ReadEventMapQuestList()
    if(-not $current.Terminal.InputEnabled -or $current.Terminal.Root -ne $source.Root){throw 'Point-map local list changed before return'}
    if($fixedFarm -and (Test-FgoFixedFarmMapBoard $current)){throw 'The 90++ board became available before map return'}
    if(-not $fixedFarm -and -not $FarmContext -and (Test-FgoEventMapListHasMain $current)){throw 'Point-map local list changed before return'}
    if($FarmContext){$currentFarmBoard=Add-FgoPointFarmGate $Flow $Settings $current $FarmContext;if(Test-FgoPointFarmLocalBoard $currentFarmBoard $Settings){throw 'Point-farming board became available before map return'}}
    Assert-FgoEventMapListReturnSame $source ($Flow.reader.ReadEventMissionMapReturn(9208,80639))
    return -not $v.SceneChanging -and $v.SceneRoot -eq $source.Root
   } -BeforeSend {& $CheckLimit;& $Record 'point-map-input-attempt' $intent}
   $null=Complete-FgoPointMapPending $Flow $Settings $intent $CheckLimit $Record;continue
  }
  $map=Read-FgoPointMap $Flow $Settings $CheckLimit -HandleReward $HandleReward
  if($map.ReobserveTerminal){if([DateTimeOffset]::UtcNow -ge $sceneReadyUntil){throw 'Deferred point rewards did not return to a ready terminal'};$step--;Start-Sleep -Milliseconds 250;continue}
  # The point gate can unlock and enable its board after the terminal read.
  # Re-read that board; a list-owned input state never authorizes a map tap.
  if($map.ListInputEnabled){continue}
  $selectSpot={
   param($view)
   if($fixedFarm){return Get-FgoFixedFarmMapSelection $view}
   if($FarmContext){return Get-FgoPointFarmMapSelection $Flow $Settings $view $FarmContext}
   return Get-FgoPointMapSelection $view
  }
  $selection=& $selectSpot $map
  if(-not $selection){
   # A newly revealed region can be input-ready before its main quest list
   # reflects the just-completed story. Wait without inputs under the same
   # original deadline; a permanent absence still stops.
   if([DateTimeOffset]::UtcNow -lt $sceneReadyUntil){$step--;Start-Sleep -Milliseconds 250;continue}
   if($fixedFarm){throw 'The 90++ mountain spot is unavailable on the point-event map'}
   throw 'No ordinary main or locked main is available on the point-event map'
  }
  if($FarmContext){if(Invoke-FgoPointFarmCamera $Flow $Settings $map $selection (Read-FgoEventSnapshot $Flow $CheckLimit) $FarmContext $CheckLimit $Record){continue}}
  elseif(-not $fixedFarm -and (Invoke-FgoPointMainCamera $Flow $Settings $map $selection (Read-FgoEventSnapshot $Flow $CheckLimit) $CheckLimit $Record)){continue}
  Assert-FgoEventMapSpotUncovered $map $selection (Read-FgoEventSnapshot $Flow $CheckLimit)
  $before=Read-FgoEventProgress $Flow ([int]$selection.quest.QuestId) $CheckLimit
  if($fixedFarm){
   if(-not $before.Owner -or $before.QuestId -ne $selection.quest.QuestId -or $before.Phase -ne $selection.quest.Phase -or
      $before.ClearCount -lt 1 -or $before.Status -ne 0){throw 'The 90++ spot has no verified repeatable quest progress'}
  }else{Assert-FgoEventUnclearedProgress $selection.quest $before}
  Assert-FgoFlowInputTarget $Flow
  $fresh=Read-FgoPointMap $Flow $Settings $CheckLimit;$chosen=& $selectSpot $fresh
  Assert-FgoEventMapSelectionSame $fresh $chosen $map $selection
  Assert-FgoEventMapSpotUncovered $fresh $chosen (Read-FgoEventSnapshot $Flow $CheckLimit)
  $progress=Read-FgoEventProgress $Flow ([int]$selection.quest.QuestId) $CheckLimit
  foreach($field in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($progress.$field -ne $before.$field){throw 'Point-map quest changed before spot input'}}
  $intent=@{kind='spot';warId=9208;eventId=80639;map=@{Root=$fresh.Root;WarId=$fresh.WarId;EventId=$fresh.EventId};selection=@{quest=$chosen.quest};before=$before;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target)}
  Assert-FgoFlowInputTarget $Flow
  & $CheckLimit;& $Record 'point-map-input-attempt' $intent
  Send-FgoFlowTap $Flow ([int][Math]::Round($chosen.spot.Button.X)) ([int][Math]::Round($chosen.spot.Button.Y))
  return Complete-FgoPointMapPending $Flow $Settings $intent $CheckLimit $Record
 }
 throw 'Point-map navigation exceeded its local-list transition limit'
}
