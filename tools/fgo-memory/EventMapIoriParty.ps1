function Test-FgoPointEighthPartyScope($Expected,$Quest){
 return $Expected.warId -eq 9208 -and $Expected.eventId -eq 80639 -and $Quest.WarId -eq 9208 -and $Quest.QuestId -eq 94164008 -and $Quest.Phase -eq 1 -and $Quest.PhaseCount -eq 2 -and $Quest.Type -eq 1 -and $Quest.AfterClear -eq 1 -and $Quest.Cost -eq 5 -and $Quest.Flags -eq 562949953421312 -and $Quest.Name -ceq '第８話 ある晴れた空から突然に'
}
function Assert-FgoOwnedStartingRuntime($Flow,$Expected,$Quest){
 if(Test-FgoPointEighthPartyScope $Expected $Quest){
  if($Flow.target.versionCode -ne 505){throw 'Eighth-main party requires build505'}
  Assert-FgoFlowReadTarget $Flow
  Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9208,80639)) $Expected
 }else{Assert-FgoEventMapRuntime $Flow}
}
function Add-FgoOwnedStartingIntent($Flow,$Expected,$Quest,$Intent){
 if(Test-FgoPointEighthPartyScope $Expected $Quest){$Intent.processIdentity=Get-FgoEventStoryProcessIdentity $Flow.target;$Intent.inventory=$Flow.reader.ReadSilverApInventory()}
}
function Assert-FgoOwnedStartingUnstarted($Flow,$Expected,$Quest,$Intent){
 if(-not (Test-FgoPointEighthPartyScope $Expected $Quest)){return}
 Assert-FgoOwnedStartingRuntime $Flow $Expected $Quest
 if($Intent.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Flow.target) -or -not $Intent.inventory){throw 'Eighth-main preparation intent changed process or lacks resources; no retry'}
 $p=$Flow.reader.ReadEventProgress(94164008);$inv=$Flow.reader.ReadSilverApInventory()
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($p.$key -ne $Intent.before.$key){throw 'Eighth-main progressed during preparation'}}
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone','MaxAp','CarryAp','RecoverAt')){if($inv.$key -ne $Intent.inventory.$key){throw 'Eighth-main resources changed during preparation'}}
 if($p.Owner -ne $inv.Owner){throw 'Eighth-main resource owner differs'}
}
function Assert-FgoPointEighthPrepared($Flow,$Expected,$Quest,$Before,$Setup){
 if(-not (Test-FgoPointEighthPartyScope $Expected $Quest)){throw 'Unsupported eighth-main preparation scope'}
 Assert-FgoOwnedStartingRuntime $Flow $Expected $Quest
 $party=$Flow.reader.ReadEventMapIoriParty(94164008,2,80639)
 if(-not $party.Ready -or $party.Owner -ne $Before.Owner -or $party.Root -ne $Setup.Root -or $party.Setup -ne $Setup.Setup -or $Setup.QuestId -ne 94164008 -or $Setup.Phase -ne 2){throw 'Eighth-main lacks the same owned frontline Matsunaga and valid cost'}
 return $party
}
function Assert-FgoEventMapIoriPartySame($Before,$After,[switch]$AllowFormationChange){
 if(-not $Before -or -not $After){throw 'Required Iori party disappeared'}
 foreach($key in @('Root','Setup','Restriction','Rule','Owner','DeckId','QuestId','Phase','EventId','MaxCost')){if($Before.$key -cne $After.$key){throw "Iori party changed: $key"}}
 if(-not $AllowFormationChange){
  foreach($key in @('Party','Cost','Ready')){if($Before.$key -cne $After.$key){throw 'Iori party model changed before input'}}
  $beforeMembers=@($Before.Members|Select-Object Position,Entity,UserServantId,ServantId,Follower)|ConvertTo-Json -Compress
  $afterMembers=@($After.Members|Select-Object Position,Entity,UserServantId,ServantId,Follower)|ConvertTo-Json -Compress
  if($beforeMembers -cne $afterMembers){throw 'Iori party members changed before input'}
 }
}
function Assert-FgoEventMapIoriWarningSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Iori rejection disappeared before close'}
 Assert-FgoEventMapIoriPartySame $Before.Party $After.Party
 foreach($key in @('Dialog','Callback','CloseEvent','Title','Message')){if($Before.$key -cne $After.$key){throw 'Iori rejection owner changed'}}
 foreach($key in @('Address','Panel','Text')){if($Before.Button.$key -cne $After.Button.$key){throw 'Iori rejection close button changed'}}
}
function Confirm-FgoEventMapIoriStartRejected($Flow,$Expected,$Quest,$Before,$Warning,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 if($Warning.Party.QuestId -ne $Quest.QuestId -or $Warning.Party.Phase -ne ($Quest.Phase+1) -or $Warning.Party.EventId -ne $Expected.eventId -or $Warning.Party.Owner -ne $Before.Owner -or $Warning.Party.Ready){throw 'Iori rejection has no matching unready quest context'}
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit
  $fresh=$Flow.reader.ReadEventMapIoriWarning([int]$Quest.QuestId,[int]($Quest.Phase+1),[int]$Expected.eventId)
  Assert-FgoEventMapIoriWarningSame $Warning $fresh
  $progress=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
  foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount','Status')){if($Before.$key -ne $progress.$key){throw 'Quest progressed after rejected party start'}}
  Start-Sleep -Milliseconds 250
 }
 & $Record 'map-party-start-rejected' @{questId=$Quest.QuestId;phase=($Quest.Phase+1);root=$Warning.Party.Root;setup=$Warning.Party.Setup;owner=$Before.Owner;proof='owned-Iori-rejection-and-unchanged-quest-twice';inputSent=0}
}
function Complete-FgoEventMapIoriWarningClose {
 param($Flow,$Expected,$Quest,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record)
 $warning=$Pending.warning;$party=$warning.Party
 if($Pending.kind -cne 'iori-warning-close' -or $party.EventId -ne $Expected.eventId -or $party.QuestId -ne $Quest.QuestId -or $party.Phase -ne ($Quest.Phase+1)){throw 'Saved Iori rejection close belongs to another quest'}
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$stable=0
 do{
  & $CheckLimit
  Assert-FgoOwnedStartingUnstarted $Flow $Expected $Quest $Pending
  $progress=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
  foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount','Status')){if($Pending.before.$key -ne $progress.$key){throw 'Quest progressed during Iori rejection close'}}
  if($Flow.reader.ReadEventMapIoriWarningClosed([int]$Quest.QuestId,[int]($Quest.Phase+1),[int]$Expected.eventId,[ulong]$party.Root,[ulong]$party.Setup,[ulong]$warning.Dialog)){$stable++}else{$stable=0}
  if($stable -ge 2){& $Record 'map-iori-warning-closed' @{questId=$Quest.QuestId;phase=($Quest.Phase+1);proof='same-owned-party-rejection-closed-and-progress-unchanged-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Iori rejection close is unconfirmed; no retry'
}
function Invoke-FgoEventMapIoriWarningClose {
 param($Flow,$Expected,$Quest,$Before,$Warning,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview)
 Assert-FgoOwnedStartingRuntime $Flow $Expected $Quest
 $ioriWarningOwner=$Warning
 if(-not $Preview){Confirm-FgoEventMapIoriStartRejected $Flow $Expected $Quest $Before $ioriWarningOwner $CheckLimit $Record}
 $intent=@{kind='iori-warning-close';warning=$ioriWarningOwner;before=$Before}
 Add-FgoOwnedStartingIntent $Flow $Expected $Quest $intent
 $receipt=Invoke-FgoMemoryButton $Flow '閉じる' -RequiredText $ioriWarningOwner.Title -Preview:$Preview -SnapshotValidator {
  param($ui)& $CheckLimit
  Assert-FgoOwnedStartingUnstarted $Flow $Expected $Quest $intent
  Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $fresh=$Flow.reader.ReadEventMapIoriWarning([int]$Quest.QuestId,[int]($Quest.Phase+1),[int]$Expected.eventId)
  Assert-FgoEventMapIoriWarningSame $ioriWarningOwner $fresh
  return $ui.SceneRoot -eq $ioriWarningOwner.Party.Root -and (Get-FgoMemoryButton $ui '閉じる' -RequiredText $ioriWarningOwner.Title).Address -eq $ioriWarningOwner.Button.Address
 } -BeforeSend {& $CheckLimit;& $Record 'map-iori-warning-close-attempt' $intent}
 if($Preview){return @{receipt=$receipt;inputSent=0}}
 Complete-FgoEventMapIoriWarningClose $Flow $Expected $Quest $intent $CheckLimit $Record
}
function Complete-FgoEventMapIoriAutoOpen($Flow,$Expected,$Quest,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 $party=$Pending.entry.Party
 if($Pending.kind -cne 'iori-auto-open' -or $party.QuestId -ne $Quest.QuestId -or $party.Phase -ne ($Quest.Phase+1) -or $party.EventId -ne $Expected.eventId){throw 'Saved Iori auto-formation entry belongs to another quest'}
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$last=0;$stable=0
 do{
  & $CheckLimit
  Assert-FgoOwnedStartingUnstarted $Flow $Expected $Quest $Pending
  $progress=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
  foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount','Status')){if($Pending.before.$key -ne $progress.$key){throw 'Quest progressed while opening Iori auto-formation'}}
  $dialog=$Flow.reader.ReadEventMapIoriAutoDialogOpened([int]$Quest.QuestId,[int]($Quest.Phase+1),[int]$Expected.eventId,[ulong]$party.Root,[ulong]$party.Setup)
  if($dialog){if($dialog -eq $last){$stable++}else{$stable=1};$last=$dialog}else{$stable=0;$last=0}
  if($stable -ge 2){& $Record 'map-iori-auto-opened' @{questId=$Quest.QuestId;phase=($Quest.Phase+1);dialog=$dialog;proof='same-owned-auto-formation-dialog-and-unchanged-quest-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Iori automatic formation opening is unconfirmed; no retry'
}
function Invoke-FgoEventMapIoriAutoOpen {
 param($Flow,$Expected,$Quest,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview,[switch]$Force)
 Assert-FgoOwnedStartingRuntime $Flow $Expected $Quest;& $CheckLimit
 $entry=$Flow.reader.ReadEventMapIoriAutoEntry([int]$Quest.QuestId,[int]($Quest.Phase+1),[int]$Expected.eventId,[bool]$Force)
 Assert-FgoFlowInputTarget $Flow
 $fresh=$Flow.reader.ReadEventMapIoriAutoEntry([int]$Quest.QuestId,[int]($Quest.Phase+1),[int]$Expected.eventId,[bool]$Force)
 Assert-FgoEventMapIoriPartySame $entry.Party $fresh.Party
 foreach($key in @('Menu','Control','ClickEvent')){if($entry.$key -ne $fresh.$key){throw 'Iori auto-formation controller changed'}}
 foreach($key in @('Address','Panel','Text')){if($entry.Button.$key -cne $fresh.Button.$key){throw 'Iori auto-formation button changed'}}
 if([Math]::Abs($entry.Button.X-$fresh.Button.X) -gt 0.5 -or [Math]::Abs($entry.Button.Y-$fresh.Button.Y) -gt 0.5){throw 'Iori auto-formation button moved'}
 $ui=Read-FgoFlowSnapshot $Flow
 if($ui.SceneChanging -or $ui.Scene -cne 'PartyOrganizationRootComponent' -or $ui.SceneState -cne 'WaitQuest' -or $ui.SceneRoot -ne $fresh.Party.Root){throw 'Iori auto-formation scene changed'}
 $visible=@($ui.Widgets|Where-Object Address -eq $fresh.Button.Address)
 if($visible.Count -ne 1 -or -not $visible[0].CenterVisible -or -not $visible[0].FullyVisible -or -not $visible[0].GeometrySupportsInput){throw 'Iori auto-formation button is not visible in the final frame'}
 foreach($key in @('Panel','Text','Type')){if($visible[0].$key -cne $fresh.Button.$key){throw 'Iori auto-formation button changed in the final frame'}}
 $point=Get-FgoButtonTouchPoint $fresh.Button;$finalPoint=Get-FgoButtonTouchPoint $visible[0]
 if([Math]::Abs($visible[0].X-$fresh.Button.X) -gt 0.5 -or [Math]::Abs($visible[0].Y-$fresh.Button.Y) -gt 0.5 -or $point.X -ne $finalPoint.X -or $point.Y -ne $finalPoint.Y){throw 'Iori auto-formation button moved in the final frame'}
 Assert-FgoWidgetUncovered $ui $visible[0]
 $progress=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
 foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount','Status')){if($Before.$key -ne $progress.$key){throw 'Quest progressed before Iori auto-formation input'}}
 Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 if($Preview){return @{entry=$fresh;point=$point;inputSent=0}}
 $pending=@{kind='iori-auto-open';entry=$fresh;before=$Before}
 Add-FgoOwnedStartingIntent $Flow $Expected $Quest $pending
 Assert-FgoOwnedStartingUnstarted $Flow $Expected $Quest $pending
 & $CheckLimit;& $Record 'map-iori-auto-open-attempt' $pending
 Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoEventMapIoriAutoOpen $Flow $Expected $Quest $pending $CheckLimit $Record
}
function Assert-FgoEventMapIoriAutoConfirmSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Iori automatic formation confirmation disappeared'}
 Assert-FgoEventMapIoriPartySame $Before.Party $After.Party
 foreach($key in @('Menu','Dialog','Control','ClickEvent','CloseCallback','MenuCallback','Title')){if($Before.$key -cne $After.$key){throw 'Iori automatic formation confirmation owner changed'}}
 foreach($key in @('Address','Panel','Text')){if($Before.Button.$key -cne $After.Button.$key){throw 'Iori automatic formation confirmation button changed'}}
}
function Complete-FgoEventMapIoriAutoConfirm($Flow,$Expected,$Quest,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 $source=$Pending.confirm.Party
 if($Pending.kind -cne 'iori-auto-confirm' -or $source.EventId -ne $Expected.eventId -or $source.QuestId -ne $Quest.QuestId -or $source.Phase -ne ($Quest.Phase+1)){throw 'Saved Iori automatic formation execution belongs to another quest'}
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$stable=0;$previous=$null
 do{
  & $CheckLimit
  Assert-FgoOwnedStartingUnstarted $Flow $Expected $Quest $Pending
  $progress=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
  foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount','Status')){if($Pending.before.$key -ne $progress.$key){throw 'Quest progressed during Iori automatic formation'}}
  $scene=Read-FgoFlowSnapshot $Flow
  if(-not $scene.SceneChanging -and $scene.Scene -ceq 'PartyOrganizationRootComponent' -and $scene.SceneRoot -eq $source.Root -and $scene.SceneState -ceq 'WaitOrganizationSwap'){
   $formation=$Flow.reader.ReadEventFormation()
   if($formation.Root -ne $source.Root -or $formation.Setup -ne $source.Setup -or $formation.QuestId -ne $Quest.QuestId -or $formation.Phase -ne ($Quest.Phase+1)){throw 'Iori generated formation belongs to another quest'}
   $party=$Flow.reader.ReadEventMapIoriParty([int]$Quest.QuestId,[int]($Quest.Phase+1),[int]$Expected.eventId)
   Assert-FgoEventMapIoriPartySame $source $party -AllowFormationChange
   if(-not $party.Ready){throw 'Generated formation lacks owned frontline Iori or exceeds party cost'}
   if($previous){Assert-FgoEventMapIoriPartySame $previous $party};$previous=$party;$stable++
   if($stable -ge 2){& $Record 'map-iori-auto-confirmed' @{questId=$Quest.QuestId;phase=($Quest.Phase+1);party=$party;proof='same-owned-generated-formation-with-frontline-Iori-and-valid-cost-twice';inputSent=0};return}
  }else{$stable=0;$previous=$null}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Iori automatic formation execution is unconfirmed; no retry'
}
function Invoke-FgoEventMapIoriAutoConfirm {
 param($Flow,$Expected,$Quest,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview)
 Assert-FgoOwnedStartingRuntime $Flow $Expected $Quest
 $ioriConfirmOwner=$Flow.reader.ReadEventMapIoriAutoConfirm([int]$Quest.QuestId,[int]($Quest.Phase+1),[int]$Expected.eventId)
 if(-not $ioriConfirmOwner){throw 'Iori automatic formation confirmation is absent'}
 $ioriConfirmBaseline=$Before
 $intent=@{kind='iori-auto-confirm';confirm=$ioriConfirmOwner;before=$ioriConfirmBaseline}
 Add-FgoOwnedStartingIntent $Flow $Expected $Quest $intent
 $receipt=Invoke-FgoMemoryButton $Flow '自動編成する' -RequiredText '自動編成' -Preview:$Preview -SnapshotValidator {
  param($ui)& $CheckLimit
  Assert-FgoOwnedStartingUnstarted $Flow $Expected $Quest $intent
  Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $fresh=$Flow.reader.ReadEventMapIoriAutoConfirm([int]$Quest.QuestId,[int]($Quest.Phase+1),[int]$Expected.eventId)
  Assert-FgoEventMapIoriAutoConfirmSame $ioriConfirmOwner $fresh
  $progress=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
  foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount','Status')){if($ioriConfirmBaseline.$key -ne $progress.$key){throw 'Quest progressed before Iori automatic formation'}}
  return -not $ui.SceneChanging -and $ui.Scene -ceq 'PartyOrganizationRootComponent' -and $ui.SceneState -ceq 'WaitQuest' -and $ui.SceneRoot -eq $ioriConfirmOwner.Party.Root -and (Get-FgoMemoryButton $ui '自動編成する' -RequiredText '自動編成').Address -eq $ioriConfirmOwner.Button.Address
 } -BeforeSend {& $CheckLimit;& $Record 'map-iori-auto-confirm-attempt' $intent}
 if($Preview){return @{receipt=$receipt;inputSent=0}}
 Complete-FgoEventMapIoriAutoConfirm $Flow $Expected $Quest $intent $CheckLimit $Record
}
