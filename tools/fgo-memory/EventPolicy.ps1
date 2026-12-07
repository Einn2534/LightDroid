# Event policy is independent of the coronation farming presets.
. (Join-Path $PSScriptRoot 'AttackCommand.ps1')
. (Join-Path $PSScriptRoot 'WavePlan.ps1')
. (Join-Path $PSScriptRoot 'EventRepeatCards.ps1')
. (Join-Path $PSScriptRoot 'EventPartyRules.ps1')
. (Join-Path $PSScriptRoot 'EventKingRaid.ps1')
. (Join-Path $PSScriptRoot 'EventPointEfficiency.ps1')
function Get-FgoEventReadiness($Snapshot,$Terminal,[int]$ExpectedWarId){
 $result=@{ready=$false;status='scene-not-ready';reason='Wait for a stable game scene';expectedWarId=$ExpectedWarId}
 if($Snapshot.Status -cne 'matched' -or $Snapshot.SceneChanging){return $result}
 if($Snapshot.Scene -ceq 'TitleRootComponent'){
  $result.status='login-required';$result.reason='Log in before inspecting the target event'
  if($Snapshot.SceneState -ceq 'ConfrimConsentLogin'){$result.status='consent-required';$result.reason='Confirm the updated terms manually in the emulator'}
  return $result
 }
 if($Snapshot.Scene -cne 'TerminalSceneComponent'){$result.status='event-list-required';$result.reason='Open the target event quest list';return $result}
 if($Snapshot.SceneState -cne 'Idle' -or -not $Terminal){return $result}
 if($Terminal.Terminal.Root -ne $Snapshot.SceneRoot){throw 'Event inspection scene changed during read'}
 if($Terminal.WarId -le 0){$result.status='event-not-selected';$result.reason='Open the target event quest list';return $result}
 if($ExpectedWarId -gt 0 -and $Terminal.WarId -ne $ExpectedWarId){$result.status='event-mismatch';$result.reason='The open event does not match WarId';return $result}
 if($Terminal.WarId -lt 8000 -or $Terminal.EventId -le 0){$result.status='limited-event-required';$result.reason='The open quest list is not a limited event';return $result}
 if(-not $Terminal.Terminal.InputEnabled -or -not @($Terminal.Quests).Count){$result.status='event-list-unavailable';$result.reason='No supported event quest list is ready';return $result}
 $result.ready=$true;$result.status='ready';$result.reason='Event quest list is ready for selection'
 return $result
}
function Assert-FgoEventTarget($Target,$Expected,[long]$Now=[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()){
 if(-not $Target -or $Target.WarId -ne $Expected.warId -or $Target.EventId -ne $Expected.eventId -or $Target.Name -cne $Expected.name){throw 'The live event does not match the configured event identity'}
 if($Now -lt $Target.StartedAt -or $Now -gt $Target.EndedAt){throw 'The configured event is outside its live opening period'}
}
function Get-FgoEventEntrance($Snapshot,$Target=$null){
 if($Snapshot.Status -cne 'matched' -or $Snapshot.Scene -cne 'TerminalSceneComponent' -or $Snapshot.SceneState -cne 'Idle' -or $Snapshot.SceneChanging){throw 'The event entrance scene is not ready'}
 $banners=@($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UISprite' -and $_.CenterVisible -and $_.Text -match '^event_war_\d+$'})
 if($Target){$banners=@($banners|Where-Object Text -CEQ $Target.Banner)}
 if($banners.Count -ne 1){throw 'Open the target event quest list first; the event entrance is ambiguous'}
 return Get-FgoMemoryButton $Snapshot -Text $banners[0].Text -Type UISprite
}
function Get-FgoEventSupportArguments($Settings,$Quest){
 $values=@('-ExpectedQuestId',[string]$Quest.QuestId,'-ExpectedQuestPhase',[string]($Quest.Phase+1))
 if($Settings.navigationType -ceq 'map'){$values+='-UseVisibleRowScroll'}
 if(-not $Settings.supportServant -and -not $Settings.supportEquipment.Count -and -not $Settings.supportServantId){$values+='-FirstAvailable'}else{
  $values+=@('-MatchIndex','1')
  if($Settings.supportServant){$values+=@('-Servant',$Settings.supportServant)}
  if($Settings.supportServantId){$values+=@('-ServantId',[string]$Settings.supportServantId)}
  if($Settings.supportLevel){
   $levelOption=if($Settings.expectedMasterSkill){'-ExactLevel'}else{'-MinLevel'}
   $values+=@($levelOption,[string]$Settings.supportLevel)
  }
  if($Settings.supportEquipment.Count){$values+=@('-Equipment',($Settings.supportEquipment -join ','))}
 }
 return ,([string[]]$values)
}
function Test-FgoEventSupportUnsent($Result){
 return $Result.status -ceq 'not-selected' -and $null -ne $Result.selectionTapAttempts -and $Result.selectionTapAttempts -eq 0 -and
  $null -ne $Result.scrollAttempts -and $Result.scrollAttempts -eq 0 -and $null -eq $Result.evidence
}
function Test-FgoEventAutoFormationScreen($Snapshot){
 if($Snapshot.Status -cne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -cne 'PartyOrganizationRootComponent'){return $false}
 $title=@($Snapshot.Widgets|Where-Object {$_.CenterVisible -and $_.Type -ceq 'UILabel' -and $_.Text -ceq '自動編成の実行確認'})
 if($title.Count -ne 1){return $false}
 foreach($text in @('自動編成する','自動編成しない','詳細設定')){
  if(@($Snapshot.Widgets|Where-Object {$_.CenterVisible -and $_.Type -ceq 'UILabel' -and $_.Text -ceq $text -and $_.Panel -eq $title[0].Panel}).Count -ne 1){return $false}
 }
 return $true
}
function Test-FgoEventPartyRestrictionScreen($Snapshot){
 if($Snapshot.Status -cne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -cne 'PartyOrganizationRootComponent'){return $false}
 $title=@($Snapshot.Widgets|Where-Object {$_.CenterVisible -and $_.Type -ceq 'UILabel' -and $_.Text -match '編成制限'})
 return $title.Count -eq 1 -and @($Snapshot.Widgets|Where-Object {$_.CenterVisible -and $_.Type -ceq 'UILabel' -and $_.Text -ceq '閉じる' -and $_.Panel -eq $title[0].Panel}).Count -eq 1
}
function Test-FgoEventQuestNoticeScreen($Snapshot){
 if($Snapshot.Status -ne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -cne 'TerminalSceneComponent' -or $Snapshot.SceneState -cne 'Idle'){return $false}
 $start=@($Snapshot.Widgets|Where-Object {$_.CenterVisible -and $_.Type -ceq 'UILabel' -and $_.Text -ceq '開始'})
 return $start.Count -eq 1 -and @($Snapshot.Widgets|Where-Object {$_.CenterVisible -and $_.Type -ceq 'UILabel' -and $_.Panel -eq $start[0].Panel -and $_.Text -ceq 'キャンセル'}).Count -eq 1
}
function Assert-FgoEventQuestNoticeSame($Current,$Before){
 if(-not $Current -or -not $Before){throw 'Event quest notice is unavailable'}
 foreach($key in @('Root','ListRoot','CommonUi','Dialog','Callback','Info','MessageEntity','QuestId','Phase','Message')){if($Current.$key -cne $Before.$key){throw "Event quest notice changed: $key"}}
 foreach($key in @('Address','Panel','Text')){if($Current.Button.$key -cne $Before.Button.$key){throw 'Event quest notice button changed'}}
}
function Test-FgoEventRecoveryDecision($Snapshot){
 return @($Snapshot.Widgets|Where-Object {
  $_.CenterVisible -and $_.Type -eq 'UILabel' -and
  ($_.Text -match 'APを回復|APが不足|APが足り' -or $_.Text -cin @('コンティニュー','撤退する'))
 }).Count -gt 0
}
function Test-FgoEventStorySkipReady($Story){
 return $Story.Active -and $Story.WaitingForText -and -not $Story.Choosing
}
function Test-FgoEventBattleEndScreen($Snapshot){
 if($Snapshot.Status -cne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -cne 'BattleRootComponent'){return $false}
 $title=@($Snapshot.Widgets|Where-Object {$_.CenterVisible -and $_.Type -ceq 'UILabel' -and $_.Text -ceq '戦闘終了'})
 return $title.Count -eq 1 -and @($Snapshot.Widgets|Where-Object {$_.CenterVisible -and $_.Type -ceq 'UILabel' -and $_.Panel -eq $title[0].Panel -and $_.Text -ceq '閉じる'}).Count -eq 1
}
function Test-FgoEventPointRewardScreen($Snapshot){
 return $Snapshot.Status -ceq 'matched' -and -not $Snapshot.SceneChanging -and $Snapshot.Scene -ceq 'BattleRootComponent' -and
  @($Snapshot.Widgets|Where-Object {$_.CenterVisible -and $_.Type -ceq 'UILabel' -and $_.Text -ceq '次のEP報酬まであと'}).Count -eq 1
}
function Assert-FgoEventPointRewardSame($Current,$Before){
 if(-not $Current -or -not $Before){throw 'Event points reward is unavailable'}
 foreach($key in @('Root','Data','Window','Payload','Child','QuestId','Phase','EventId','GroupIndex','BattleId')){if($Current.$key -cne $Before.$key){throw "Event points reward changed: $key"}}
 foreach($key in @('Address','Panel','Text')){if($Current.Button.$key -cne $Before.Button.$key){throw 'Event points next button changed'}}
}
function Test-FgoEventRepeatConfirmationScreen($Snapshot){
 if($Snapshot.Status -cne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -cne 'BattleRootComponent'){return $false}
 $title=@($Snapshot.Widgets|Where-Object {$_.CenterVisible -and $_.Type -ceq 'UILabel' -and $_.Text -ceq '連続して同じクエストに出撃しますか？'})
 if($title.Count -ne 1){return $false}
 foreach($text in @('閉じる','連続出撃')){if(@($Snapshot.Widgets|Where-Object {$_.CenterVisible -and $_.Type -ceq 'UILabel' -and $_.Panel -eq $title[0].Panel -and $_.Text -ceq $text}).Count -ne 1){return $false}}
 return $true
}
function Assert-FgoEventRepeatConfirmationSame($Current,$Before){
 if(-not $Current -or -not $Before){throw 'Repeat confirmation is unavailable'}
 foreach($key in @('Root','Data','Window','Payload','Dialog','DialogWindow','QuestId','Phase','BattleId')){if($Current.$key -cne $Before.$key){throw "Repeat confirmation changed: $key"}}
 foreach($key in @('Address','Panel','Text')){if($Current.Button.$key -cne $Before.Button.$key){throw 'Repeat cancel button changed'}}
}
function Test-FgoEventFriendRequestAdvanced($Snapshot,[ulong]$PreviousRoot,$Quest,$Confirmation,$BeforeProgress,$AfterProgress){
 if(-not (Test-FgoEventRepeatConfirmationScreen $Snapshot) -or -not $PreviousRoot -or -not $Quest -or -not $Confirmation){return $false}
 if($Snapshot.SceneRoot -ne $PreviousRoot -or $Confirmation.Root -ne $PreviousRoot -or $Confirmation.QuestId -ne $Quest.QuestId -or $Confirmation.Phase -ne ($Quest.Phase+1) -or $Confirmation.BattleId -le 0){return $false}
 if($BeforeProgress.QuestId -ne $Quest.QuestId -or -not $Confirmation.Button){return $false}
 $button=@($Snapshot.Widgets|Where-Object {$_.CenterVisible -and $_.Type -ceq 'UILabel' -and $_.Text -ceq '閉じる' -and $_.Address -eq $Confirmation.Button.Address -and $_.Panel -eq $Confirmation.Button.Panel})
 if($button.Count -ne 1){return $false}
 return Test-FgoEventProgressAdvanced $BeforeProgress $AfterProgress
}
function Assert-FgoEventPointAcquisitionSame($Current,$Before){
 if(-not $Current -or -not $Before){throw 'Event command code reward is unavailable'}
 foreach($key in @('Root','Data','Window','Payload','Child','QuestId','Phase','EventId','GroupIndex','BattleId')){if($Current.$key -cne $Before.$key){throw "Event point acquisition changed: $key"}}
}
function Assert-FgoEventBattleEndNoticeSame($Current,$Before){
 if(-not $Current -or -not $Before){throw 'Battle end notice is unavailable'}
 foreach($key in @('Root','Environment','Data','Logic','Dialog','Callback','QuestId','Phase','Message')){if($Current.$key -cne $Before.$key){throw "Battle end notice changed: $key"}}
 foreach($key in @('Address','Panel','Text')){if($Current.Button.$key -cne $Before.Button.$key){throw 'Battle end button changed'}}
}
function Get-FgoEventButtonIdentity($Button,$Snapshot){
 $text=(@($Snapshot.Widgets|Where-Object {$_.Panel -eq $Button.Panel -and $_.CenterVisible -and $_.Type -eq 'UILabel'}|Sort-Object Address|ForEach-Object {"$($_.Address):$($_.Text)"}) -join "`n")
 $digest=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))
 return "$($Snapshot.SceneRoot)/$($Button.Address)/$($Button.Panel)/$digest"
}
function Read-FgoEventConfig([string]$Path){
 $file=Get-Item -LiteralPath $Path
 if($file.PSIsContainer -or $file.Length -gt 65536){throw 'Event settings must be a JSON file of at most 64 KiB'}
 $c=Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8|ConvertFrom-Json -AsHashtable
 $required=@('schemaVersion','maxQuests','maxTurns','battleSeconds','timeoutSeconds','textWaitMilliseconds','choiceIndex','cardPriority','openingSkills','supportServant','supportEquipment')
 $allowed=$required+@('expectedQuest','expectedFrontline','autoChargeAndBuffSkills','clearUnclearedQuestsWhilePointLocked','farmBottomQuestWhilePointLocked','farmBestPointEfficiencyWhilePointLocked','pointEfficiency','expectedActors','expectedMasterSkill','waves','finishLastWaveWithNormalCards','expectedEvent','navigationType','pointMapNavigation','repeatCards','partyRouting','raidTarget','raidBattleProcedureReady','supportServantId','supportLevel','useOwnedAttacker')
 if($c -isnot [Collections.IDictionary]){throw 'Event settings must be an object'}
 foreach($key in $c.Keys){if($key -cnotin $allowed){throw "Unknown event setting: $key"}}
 foreach($key in $required){if(-not $c.Contains($key)){throw "Missing event setting: $key"}}
 if(-not $c.Contains('navigationType')){$c.navigationType='list'}
 if($c.navigationType -isnot [string] -or $c.navigationType -cnotin @('list','map')){throw 'navigationType must be list or map'}
 if($c.Contains('expectedEvent')){
  $event=$c.expectedEvent
  if($event -isnot [Collections.IDictionary] -or $event.Count -ne 3 -or -not $event.Contains('warId') -or -not $event.Contains('eventId') -or -not $event.Contains('name') -or
   ($event.warId -isnot [int] -and $event.warId -isnot [long]) -or $event.warId -lt 8000 -or ($event.eventId -isnot [int] -and $event.eventId -isnot [long]) -or $event.eventId -le 0 -or $event.name -isnot [string] -or [string]::IsNullOrWhiteSpace($event.name)){
   throw 'expectedEvent needs a limited-event warId, positive eventId and exact event name'
  }
 }
 if(-not $c.Contains('autoChargeAndBuffSkills')){$c.autoChargeAndBuffSkills=$true}
 if($c.autoChargeAndBuffSkills -isnot [bool]){throw 'autoChargeAndBuffSkills must be true or false'}
 if(-not $c.Contains('clearUnclearedQuestsWhilePointLocked')){$c.clearUnclearedQuestsWhilePointLocked=$true}
 if($c.clearUnclearedQuestsWhilePointLocked -isnot [bool]){throw 'clearUnclearedQuestsWhilePointLocked must be true or false'}
 if(-not $c.Contains('farmBottomQuestWhilePointLocked')){$c.farmBottomQuestWhilePointLocked=$false}
 if($c.farmBottomQuestWhilePointLocked -isnot [bool]){throw 'farmBottomQuestWhilePointLocked must be true or false'}
 if(-not $c.Contains('farmBestPointEfficiencyWhilePointLocked')){$c.farmBestPointEfficiencyWhilePointLocked=$false}
 if($c.farmBestPointEfficiencyWhilePointLocked -isnot [bool]){throw 'farmBestPointEfficiencyWhilePointLocked must be true or false'}
 Assert-FgoPointEfficiencySettings $c
 if($c.Contains('pointEfficiency') -and -not $c.farmBestPointEfficiencyWhilePointLocked){throw 'Point efficiency table requires efficiency farming'}
 if($c.navigationType -ceq 'map' -and (-not $c.expectedEvent -or $c.clearUnclearedQuestsWhilePointLocked -or $c.farmBottomQuestWhilePointLocked)){throw 'Map navigation requires expectedEvent and disables list point-farming options'}
 if($c.Contains('pointMapNavigation')){
  if($c.pointMapNavigation -isnot [bool]){throw 'pointMapNavigation must be true or false'}
  if($c.pointMapNavigation -and ($c.navigationType -cne 'list' -or $c.expectedEvent.warId -ne 9208 -or $c.expectedEvent.eventId -ne 80639 -or $c.expectedQuest -or $c.waves)){throw 'Point-map navigation requires the verified event80639 list policy'}
 }
 foreach($range in @(@('schemaVersion',1,1),@('maxQuests',1,500),@('maxTurns',1,200),@('battleSeconds',30,3600),@('timeoutSeconds',60,43200),@('textWaitMilliseconds',0,10000),@('choiceIndex',0,16))){
  $v=$c[$range[0]];if(($v -isnot [int] -and $v -isnot [long]) -or $v -lt $range[1] -or $v -gt $range[2]){throw "Invalid event setting: $($range[0])"}
 }
 if($c.cardPriority -isnot [array] -or $c.cardPriority.Count -ne 4 -or @($c.cardPriority|Sort-Object -Unique).Count -ne 4 -or @($c.cardPriority|Where-Object {$_ -cnotin @('NP','Buster','Arts','Quick')}).Count){throw 'cardPriority must contain NP, Buster, Arts and Quick once each'}
 if($c.openingSkills -isnot [array] -or $c.supportEquipment -isnot [array] -or $c.supportServant -isnot [string]){throw 'Invalid event skill/support settings'}
 if(($c.Contains('supportServantId') -or $c.Contains('supportLevel')) -and
    (-not ($c.raidTarget -and $c.supportServantId -eq 700600 -and $c.supportLevel -eq 120)) -and
    (-not ($c.expectedMasterSkill -and $c.expectedQuest.questId -eq 94164108 -and $c.supportServantId -eq 4000100 -and $c.supportLevel -eq 120))){throw 'Unsupported scoped support ID or level'}
 foreach($name in $c.supportEquipment){if($name -isnot [string] -or [string]::IsNullOrWhiteSpace($name)){throw 'Support equipment names must be non-empty strings'}}
 if($c.Contains('expectedQuest')){
  $expected=$c.expectedQuest
  if($expected -isnot [Collections.IDictionary] -or $expected.Count -ne 2 -or -not $expected.Contains('questId') -or -not $expected.Contains('phase') -or ($expected.questId -isnot [int] -and $expected.questId -isnot [long]) -or $expected.questId -le 0 -or ($expected.phase -isnot [int] -and $expected.phase -isnot [long]) -or $expected.phase -lt 0 -or $expected.phase -ge 100){throw 'expectedQuest needs a positive questId and a zero-based phase'}
 }
 if($c.Contains('expectedFrontline')){
  if(-not $c.Contains('expectedQuest') -or $c.expectedFrontline -isnot [array] -or $c.expectedFrontline.Count -ne 3 -or @($c.expectedFrontline|Where-Object {($_ -isnot [int] -and $_ -isnot [long]) -or $_ -le 0}).Count){throw 'expectedFrontline needs three servant IDs and an expectedQuest'}
 }
 . (Join-Path $PSScriptRoot 'FastRunConfig.ps1')
 $c.skillSteps=@((ConvertTo-FgoFastRunSettings $c.openingSkills @('LNP','LBuster','LBuster') 120).steps)
 Initialize-FgoWavePlan $c
 Initialize-FgoEventRepeatCards $c
 Initialize-FgoEventPartyRules $c
 Initialize-FgoKingRaidSettings $c
 if($c.Contains('finishLastWaveWithNormalCards') -and ($c.finishLastWaveWithNormalCards -isnot [bool] -or -not $c.waves)){throw 'Final wave cleanup requires a wave plan and a boolean setting'}
 return $c
}
function Assert-FgoEventExpectedQuest($Settings,$Quest){
 if($Settings.expectedQuest -and ($Quest.QuestId -ne $Settings.expectedQuest.questId -or $Quest.Phase -ne $Settings.expectedQuest.phase)){throw 'The configured battle strategy belongs to another quest phase'}
}
function Assert-FgoEventExpectedFrontline($Settings,$Battle){
 if(-not $Settings.expectedFrontline){return}
 for($i=0;$i -lt 3;$i++){
  $actor=@($Battle.members|Where-Object position -ceq @('left','center','right')[$i])
  if($actor.Count -ne 1 -or $actor[0].hp -le 0 -or $actor[0].servantId -ne $Settings.expectedFrontline[$i]){throw 'The frontline differs from the configured event strategy'}
 }
}
function Assert-FgoFixedFarmPreparedParty($Flow,$Settings,$Setup,$Before){
 $party=if($Settings.useOwnedAttacker){
  if($Flow.target.versionCode -ne 506 -or $Setup.QuestId -ne 94164108 -or $Setup.Phase -ne 1){throw 'Unsupported owned-attacker party scope'}
  $Flow.reader.ReadFixedFarmPreparedParty506()
 }else{$Flow.reader.ReadEventPartyRoute505([int]$Setup.QuestId,[int]$Setup.Phase)}
 $front=@($party.Members | Where-Object Position -lt 3 | Sort-Object Position)
 if($party.Root -ne $Setup.Root -or $party.Setup -ne $Setup.Setup -or $party.Owner -ne $Before.Owner -or
    $party.Restricted -or -not $party.Ready -or $party.PartyNumber -ne $party.CommittedPartyNumber -or $front.Count -ne 3){
  throw 'The prepared party does not match the owned ready quest deck'
 }
 if($Settings.useOwnedAttacker){
  if(@($party.Members | Where-Object Follower).Count -ne 1){throw 'The prepared party has no unique support'}
  foreach($id in $Settings.expectedActors.Values){
   if(@($front | Where-Object {$_.Entity -and -not $_.Follower -and $_.ServantId -eq $id}).Count -ne 1){throw "The prepared frontline does not have the owned servant $id"}
  }
  return
 }
 if(-not $front[0].Follower -or $front[1].Follower -or $front[1].ServantId -ne $Settings.expectedActors.center -or
    $front[2].Follower -or -not $front[2].Entity){
  throw 'The prepared frontline must have support U-Olga Marie on the left and Himiko & Iyo in the center'
 }
}
function Get-FgoEventNextQuest($Terminal,[int]$WarId,[switch]$MainTypeOnly){
 if(-not $Terminal.Terminal.InputEnabled -or $Terminal.WarId -ne $WarId -or $WarId -lt 8000 -or $Terminal.EventId -le 0){throw 'The selected event folder is not ready; open a limited-event quest list'}
 # Enum meanings: Atlas Academy's gameenums.py (QuestType/QuestAfterClearType).
 # Raids and super bosses require their own battle strategy.
 $candidates=@($Terminal.Quests|Where-Object {
  $_.WarId -eq $WarId -and $_.Type -in @(1,5) -and (-not $MainTypeOnly -or $_.Type -eq 1) -and $_.AfterClear -in @(1,5) -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and
  $_.Phase -lt $_.PhaseCount -and ($_.Flags -band 16396) -eq 0 -and $_.ConsumeType -in @(0,1) -and
  $_.Name -notmatch '高難易度|超高難易度|チャレンジ|おまけ|ボーナスクエスト'
 }|Sort-Object Chapter,Priority,QuestId)
 if(-not $candidates.Count){return $null}
 $first=$candidates[0]
 if(@($candidates|Where-Object QuestId -eq $first.QuestId).Count -ne 1){throw 'The next event quest is ambiguous'}
 return $first
}
function Test-FgoEventPointGate($Quest){
 $message=([string]$Quest.UnlockMessage -replace '\[[0-9a-fA-F]{6,8}\]|\[-\]','') -replace '\s+',''
 $knownDateGate=$Quest.QuestId -eq 94164009 -and $Quest.WarId -eq 9208 -and $Quest.Name -ceq '' -and $Quest.Phase -eq 0 -and $Quest.PhaseCount -eq 1 -and $Quest.Type -eq 1 -and $Quest.AfterClear -eq 1 -and $Quest.Flags -eq 2 -and $Quest.Cost -eq 0 -and $Quest.ConsumeType -eq 1 -and $message -ceq '11月14日18時00分に開放'
 return $Quest.TouchType -eq 0 -and $Quest.DisplayType -eq 2 -and $Quest.Phase -lt $Quest.PhaseCount -and
  ($knownDateGate -or $message -match '(?:ポイント[0-9０-９][0-9０-９,，]*|[0-9０-９][0-9０-９,，]*ポイント)以上.*(?:開放|解放)')
}
function Assert-FgoEventUnclearedProgress($Quest,$Progress,$Owner=$null){
 if($Progress.QuestId -ne $Quest.QuestId -or -not $Progress.Owner -or ($null -ne $Owner -and $Progress.Owner -ne $Owner) -or $Progress.Phase -ne $Quest.Phase -or $Progress.ClearCount -lt 0){throw 'Uncleared event quest progress identity changed'}
}
function Get-FgoEventBottomRepeatableQuest($Terminal){
 # Keep the actual list order; locked rows below the last playable quest are excluded.
 $rows=@($Terminal.Quests|Where-Object {
  $_.WarId -eq $Terminal.WarId -and $_.Type -in @(2,5) -and $_.AfterClear -eq 3 -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and
  $_.PhaseCount -eq 1 -and $_.Phase -in @(0,1) -and ($_.Flags -band 16396) -eq 0 -and $_.ConsumeType -in @(0,1) -and
  $_.Name -notmatch '高難易度|超高難易度|チャレンジ|おまけ|ボーナスクエスト'
 })
 if(-not $rows.Count){return $null}
 $quest=$rows[-1]
 if(@($Terminal.Quests|Where-Object QuestId -eq $quest.QuestId).Count -ne 1){throw 'The bottom event quest is ambiguous'}
 return $quest
}
function Assert-FgoEventRepeatProgress($Quest,$Progress,$Before){
 if(-not $Before -or $Quest.Type -notin @(2,5) -or $Quest.AfterClear -ne 3 -or $Quest.PhaseCount -ne 1 -or $Quest.Phase -ne 0 -or
  $Before.QuestId -ne $Quest.QuestId -or -not $Before.Owner -or $Before.ClearCount -lt 1 -or $Before.Phase -ne 1 -or
  $Progress.QuestId -ne $Before.QuestId -or $Progress.Owner -ne $Before.Owner -or $Progress.Phase -ne $Before.Phase -or $Progress.ClearCount -ne $Before.ClearCount){throw 'Repeated event quest progress identity changed'}
}
function Get-FgoEventQuestSelection($Terminal,[int]$WarId,$Settings,[scriptblock]$ReadProgress){
 if($Settings.farmMode){
  if(-not $Settings.expectedQuest -or -not $Terminal.Terminal.InputEnabled -or $Terminal.WarId -ne $WarId -or $Terminal.EventId -le 0){throw 'The fixed farming quest list is not ready'}
  $rows=@($Terminal.Quests|Where-Object QuestId -eq $Settings.expectedQuest.questId)
  if($rows.Count -ne 1){throw 'The specified farming quest is absent or ambiguous'}
  $row=$rows[0]
  $kingRaid=$Settings.raidTarget -and (Test-FgoKingRaidQuest $row)
  if(($Settings.raidTarget -and -not $kingRaid) -or $row.WarId -ne $WarId -or $row.Type -notin @(2,5) -or $row.AfterClear -ne 3 -or $row.PhaseCount -ne 1 -or $row.Phase -notin @(0,1) -or $row.TouchType -ne 1 -or $row.DisplayType -ne 1 -or ((($row.Flags -band 16396) -ne 0) -and -not $kingRaid) -or $row.ConsumeType -notin @(0,1)){throw 'The specified quest is not an available repeatable AP quest'}
  $before=& $ReadProgress $row.QuestId
  $copy=@{};foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost','Row','UnlockMessage')){$copy[$key]=$row.$key}
  $copy.Phase=0;$copy.RepeatProgress=$before;$quest=[pscustomobject]$copy
  Assert-FgoEventRepeatProgress $quest $before $before;Assert-FgoEventExpectedQuest $Settings $quest
  return @{kind='fixed-farm';quest=$quest;listQuest=$row;before=$before;pointGate=$null}
 }
 $main=Get-FgoEventNextQuest $Terminal $WarId -MainTypeOnly:($Settings.navigationType -ceq 'map')
 if($main){return @{kind='main';quest=$main;pointGate=$null;before=(& $ReadProgress $main.QuestId)}}
 $locked=@($Terminal.Quests|Where-Object {
  $_.WarId -eq $WarId -and $_.Type -in @(1,5) -and ($Settings.navigationType -cne 'map' -or $_.Type -eq 1) -and $_.AfterClear -in @(1,5) -and $_.TouchType -eq 0 -and $_.DisplayType -eq 2 -and
  $_.Phase -lt $_.PhaseCount -and ($_.Flags -band 16396) -eq 0 -and $_.ConsumeType -in @(0,1) -and
  $_.Name -notmatch '高難易度|超高難易度|チャレンジ|おまけ|ボーナスクエスト'
 }|Sort-Object Chapter,Priority,QuestId)
 $requirements=@($locked|Where-Object {-not [string]::IsNullOrWhiteSpace($_.UnlockMessage)}|ForEach-Object {@{questId=$_.QuestId;phase=$_.Phase;message=$_.UnlockMessage}})
 $result=@{kind='waiting';quest=$null;pointGate=$null;before=$null;unlockRequirements=$requirements;reason='No playable main quest in the current event list'}
 if($requirements.Count){$result.reason='Main quest unlock requirement: '+$requirements[0].message}
 if(((-not $Settings.clearUnclearedQuestsWhilePointLocked) -and (-not $Settings.farmBottomQuestWhilePointLocked) -and (-not $Settings.farmBestPointEfficiencyWhilePointLocked)) -or $Settings.expectedQuest){return $result}
 if(-not $locked.Count -or -not (Test-FgoEventPointGate $locked[0])){return $result}
 $gate=$locked[0]
 if(@($Terminal.Quests|Where-Object QuestId -eq $gate.QuestId).Count -ne 1){throw 'The point-locked main quest is ambiguous'}
 $gateProgress=& $ReadProgress $gate.QuestId;Assert-FgoEventUnclearedProgress $gate $gateProgress
 if($gateProgress.ClearCount -gt 0){return $result}
 $result.pointGate=$gate;$result.reason='The main quest is point-locked and no playable uncleared quest remains'
 $candidates=@($Terminal.Quests|Where-Object {
  $_.WarId -eq $WarId -and $_.Type -in @(1,2,5) -and $_.AfterClear -in @(1,2,3,5) -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and
  $_.Phase -lt $_.PhaseCount -and ($_.Flags -band 16396) -eq 0 -and $_.ConsumeType -in @(0,1) -and
  $_.Name -notmatch '高難易度|超高難易度|チャレンジ|おまけ|ボーナスクエスト'
 }|Sort-Object Chapter,Priority,QuestId)
 foreach($quest in $(if($Settings.clearUnclearedQuestsWhilePointLocked){$candidates}else{@()})){
  if(@($Terminal.Quests|Where-Object QuestId -eq $quest.QuestId).Count -ne 1){throw 'The uncleared event quest is ambiguous'}
  $progress=& $ReadProgress $quest.QuestId
  # Repeatable rows can reset their displayed phase after their first clear.
  if($progress.QuestId -ne $quest.QuestId -or $progress.Owner -ne $gateProgress.Owner -or $progress.ClearCount -lt 0){throw 'Uncleared event quest progress identity changed'}
  if($progress.ClearCount -gt 0){continue}
  Assert-FgoEventUnclearedProgress $quest $progress $gateProgress.Owner
  return @{kind='uncleared';quest=$quest;pointGate=$gate;before=$progress;gateBefore=$gateProgress}
 }
 if($Settings.farmBestPointEfficiencyWhilePointLocked){
  $plan=if($Terminal.PointFarmPlan){$Terminal.PointFarmPlan}else{Get-FgoPointEfficiencyChoice $Terminal.Quests $Settings $ReadProgress $gateProgress.Owner}
  if(-not $plan){return $result}
  $rows=@($Terminal.Quests|Where-Object QuestId -EQ $plan.questId)
  if($rows.Count -ne 1){$result.reason='The preferred point quest is on another board';return $result}
  $row=$rows[0]
  if($plan.kind -ceq 'uncleared'){throw 'Preferred uncleared point quest was not selected before farming'}
  $progress=& $ReadProgress $row.QuestId
  $copy=@{};foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost','Row','UnlockMessage')){$copy[$key]=$row.$key}
  $copy.Phase=0;$copy.RepeatProgress=$progress;$quest=[pscustomobject]$copy
  Assert-FgoEventRepeatProgress $quest $progress $progress
  if($progress.Owner -ne $gateProgress.Owner){throw 'Efficient event quest belongs to another owner'}
  return @{kind='point-farm';quest=$quest;listQuest=$row;pointGate=$gate;before=$progress;gateBefore=$gateProgress;pointEfficiency=$plan;pointEfficiencySettings=$Settings}
 }
 if($Settings.farmBottomQuestWhilePointLocked){
  $bottom=Get-FgoEventBottomRepeatableQuest $Terminal
  if($bottom){
   $progress=& $ReadProgress $bottom.QuestId
   if($progress.ClearCount -gt 0){
    $copy=@{};foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost','Row','UnlockMessage')){$copy[$key]=$bottom.$key}
    $copy.Phase=0;$copy.RepeatProgress=$progress
    $quest=[pscustomobject]$copy;Assert-FgoEventRepeatProgress $quest $progress $progress
    if($progress.Owner -ne $gateProgress.Owner){throw 'Repeated event quest belongs to another progress owner'}
    return @{kind='point-farm';quest=$quest;listQuest=$bottom;pointGate=$gate;before=$progress;gateBefore=$gateProgress}
   }
  }
 }
 return $result
}
function Assert-FgoEventUnclearedSelection($Terminal,$Selection,[scriptblock]$ReadProgress){
 if($Selection.kind -ceq 'fixed-farm'){
  if(-not $Terminal.Terminal.InputEnabled -or $Terminal.WarId -ne $Selection.quest.WarId){throw 'Fixed farming folder changed'}
  $rows=@($Terminal.Quests|Where-Object QuestId -eq $Selection.quest.QuestId)
  if($rows.Count -ne 1){throw 'Fixed farming quest changed'}
  Assert-FgoEventQuestSame $rows[0] $Selection.listQuest -AllowViewRebuild
  $progress=& $ReadProgress $Selection.quest.QuestId
  Assert-FgoEventRepeatProgress $Selection.quest $progress $Selection.before
  if($progress.ChallengeCount -ne $Selection.before.ChallengeCount){throw 'Fixed farming quest was already started'}
  return
 }
 if($Selection.kind -cnotin @('uncleared','point-farm')){return}
 if(Get-FgoEventNextQuest $Terminal $Selection.quest.WarId){throw 'A main quest unlocked before the uncleared quest input'}
 $gates=@($Terminal.Quests|Where-Object QuestId -eq $Selection.pointGate.QuestId)
 if($gates.Count -ne 1 -or -not (Test-FgoEventPointGate $gates[0]) -or $gates[0].Phase -ne $Selection.pointGate.Phase -or $gates[0].UnlockMessage -cne $Selection.pointGate.UnlockMessage){throw 'The main quest point gate changed before input'}
 $progress=& $ReadProgress $Selection.quest.QuestId
 if($Selection.kind -ceq 'point-farm'){
  if($Selection.pointEfficiency){
   $plan=if($Terminal.PointFarmPlan){$Terminal.PointFarmPlan}else{Get-FgoPointEfficiencyChoice $Terminal.Quests $Selection.pointEfficiencySettings $ReadProgress $Selection.before.Owner}
   if(-not $plan -or $plan.kind -cne 'point-farm' -or $plan.questId -ne $Selection.quest.QuestId){throw 'The best point/AP quest changed before input'}
   Assert-FgoPointEfficiencyPlanSame $plan $Selection.pointEfficiency
  }else{
   $bottom=Get-FgoEventBottomRepeatableQuest $Terminal
   if(-not $bottom -or $bottom.QuestId -ne $Selection.quest.QuestId){throw 'The bottom playable event quest changed before input'}
  }
  Assert-FgoEventRepeatProgress $Selection.quest $progress $Selection.before
  if($progress.ChallengeCount -ne $Selection.before.ChallengeCount){throw 'The repeated event quest was started before input'}
  $gateProgress=& $ReadProgress $Selection.pointGate.QuestId
  Assert-FgoEventUnclearedProgress $gates[0] $gateProgress $Selection.gateBefore.Owner
  if($gateProgress.ClearCount -ne $Selection.gateBefore.ClearCount -or $gateProgress.ChallengeCount -ne $Selection.gateBefore.ChallengeCount){throw 'The main quest progressed before farming input'}
  return
 }
 Assert-FgoEventUnclearedProgress $Selection.quest $progress $Selection.before.Owner
 if($progress.ClearCount -ne 0 -or $progress.ChallengeCount -ne $Selection.before.ChallengeCount){throw 'The selected event quest was already cleared or started before input'}
}
function Get-FgoEventCardOrder($Battle,[string[]]$Priority,[string[]]$ConfirmedPrefix=@(),[ValidateSet('display','left-to-right')][string]$NpOrder='display'){
 if($Battle.cardsStatus -ne 'matched' -or $Battle.battlePhase -ne 'Tactical_Command' -or $Battle.cardSelectionLimit -ne 3 -or $ConfirmedPrefix.Count -gt 2 -or -not (Test-FgoCardPrefix @($Battle.selectedCards) $ConfirmedPrefix)){throw 'A fresh hand or an exactly confirmed partial hand is required'}
 $ranks=@{};for($i=0;$i -lt $Priority.Count;$i++){$ranks[$Priority[$i]]=$i}
 if(@($Battle.cards.key|Sort-Object -Unique).Count -ne $Battle.cards.Count){throw 'Duplicate event cards'}
 foreach($key in $ConfirmedPrefix){$c=@($Battle.cards|Where-Object key -ceq $key);if($c.Count -ne 1 -or -not $c[0].selected){throw 'Confirmed card is no longer selected'}}
 $npCount=@($Battle.cards|Where-Object {$_.key -cin $ConfirmedPrefix -and $_.kind -ceq 'np'}).Count
 if($npCount -gt 1){throw 'The confirmed event hand already exceeds one NP per turn'}
 $cards=@($Battle.cards|Where-Object {$_.canSelect -and -not $_.selected -and ($_.kind -eq 'normal' -or $_.kind -eq 'np')})
 foreach($card in $cards){$type=if($card.kind -eq 'np'){'NP'}else{$card.type};if(-not $ranks.ContainsKey($type)){throw 'Unknown event card type'}}
 $ordered=@($ConfirmedPrefix)
 if($NpOrder -ceq 'left-to-right' -and @($cards|Where-Object {$_.kind -ceq 'np' -and $_.ownerPosition -cnotin @('left','center','right')}).Count){throw 'NP has no verified frontline position'}
 foreach($card in @($cards|Sort-Object @{Expression={$ranks[$(if($_.kind -eq 'np'){'NP'}else{$_.type})]}},@{Expression={if($NpOrder -ceq 'left-to-right' -and $_.kind -ceq 'np'){@{left=0;center=1;right=2}[$_.ownerPosition]}else{0}}},index)){
  if($card.kind -ceq 'np'){
   if($npCount -ge 1){continue};$npCount++
  }
  $ordered+=@($card.key);if($ordered.Count -eq 3){break}
 }
 if($ordered.Count -lt 3){
  # Sealed/stunned normal cards remain selectable; use them only to fill a short hand.
  $fill=@($Battle.cards|Where-Object {$_.kind -eq 'normal' -and $_.canSelectInactiveNormal -and -not $_.selected -and $_.key -cnotin $ordered}|Sort-Object index|Select-Object -First (3-$ordered.Count) -ExpandProperty key)
  $ordered+= $fill
 }
 if($ordered.Count -ne 3 -or @($ordered|Sort-Object -Unique).Count -ne 3){throw 'Insufficient or duplicate selectable cards'}
 return ,([string[]]$ordered)
}
function Get-FgoEventAttackPlan($Battle,[string[]]$Order){
 $copy=@{status=$Battle.status;battlePhase=$Battle.battlePhase;cardsStatus=$Battle.cardsStatus;cardSelectionLimit=$Battle.cardSelectionLimit;selectedCards=@();cards=@()}
 $copy.cards=@(foreach($c in $Battle.cards){@{key=$c.key;index=$c.index;kind=$c.kind;type=$c.type;ownerPosition=$c.ownerPosition;ownerUniqueId=$c.ownerUniqueId;servantId=$c.servantId;treasureDeviceId=$c.treasureDeviceId;selected=$false;canSelect=($c.canSelect -or ($c.kind -eq 'normal' -and $c.canSelectInactiveNormal))}})
 return ,(Get-FgoAttackPlan $copy $Order)
}
function Set-FgoEventVisibleSkillAvailability($Battle,$Snapshot){
 if($Snapshot.Status -cne 'matched' -or $Snapshot.Scene -cne 'BattleRootComponent' -or $Snapshot.SceneChanging){throw 'Event skill availability requires a stable battle screen'}
 $columns=@{left=@(80,175,267);center=@(395,489,583);right=@(707,802,895)}
 foreach($actor in $Battle.members){
  if(-not $columns.ContainsKey([string]$actor.position)){continue}
  foreach($skill in $actor.skills){
   if($skill.number -notin @(1,2,3)){continue}
   $x=$columns[$actor.position][$skill.number-1]
   if(@($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UISprite' -and $_.Text -cin @('icon_sealact_skill','icon_sealact_seal') -and $_.CenterVisible -and $_.GeometrySupportsInput -ne $false -and $_.Left -lt $x -and $_.Right -gt $x -and $_.Top -lt 581 -and $_.Bottom -gt 581}).Count){$skill.canExecute=$false}
  }
 }
 return $Battle
}
function Assert-FgoEventResumeHand($Battle,$Control,$Resume){
 if(-not $Resume -or $Battle.battlePhase -ne 'Tactical_Command' -or $Resume.environment -cne $Control.Environment -or $Resume.turn -ne $Control.Turn -or $Resume.wave -ne $Control.Wave -or @($Resume.prefix).Count -notin @(0,1,2) -or -not (Test-FgoCardPrefix @($Battle.selectedCards) @($Resume.prefix))){throw 'The confirmed partial event hand changed'}
}
function Test-FgoEventProgressAdvanced($Before,$After){
 if($Before.QuestId -ne $After.QuestId -or $Before.Owner -ne $After.Owner -or -not $After.Owner){throw 'Event progress identity changed'}
 return $After.Phase -gt $Before.Phase -or $After.ClearCount -gt $Before.ClearCount
}
function Assert-FgoEventBattleOwner($Current,$Before){
 foreach($key in @('Environment','DataAddress','LogicAddress','PerformanceAddress')){if($Current.$key -cne $Before.$key){throw "Event battle owner changed: $key"}}
}
function Assert-FgoEventTurn($Current,$Before){
 Assert-FgoEventBattleOwner $Current $Before
 if($Current.Turn -ne $Before.Turn -or $Current.Wave -ne $Before.Wave){throw 'Event battle turn or wave changed before input'}
}
