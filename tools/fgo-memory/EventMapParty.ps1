# Additional map-event party instructions; existing list-event restriction rules remain separate.
function Get-FgoEventMapPartyConditionScreen($Snapshot){
 if($Snapshot.Status -cne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -cne 'PartyOrganizationRootComponent' -or $Snapshot.SceneState -cne 'WaitQuest'){return $null}
 $titles=@($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UILabel' -and $_.CenterVisible -and $_.Text -cmatch '^(?:\[FCF050\])?編成条件$'})
 if($titles.Count -ne 1){return $null}
 $close=@($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UILabel' -and $_.CenterVisible -and $_.Text -ceq '閉じる' -and $_.Panel -eq $titles[0].Panel})
 if($close.Count -eq 1){return @{title=$titles[0];button=$close[0]}}
 return $null
}
function Assert-FgoEventMapPartyConditionSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Map party condition disappeared before close'}
 foreach($key in @('Root','Setup','Dialog','Callback','Restriction','CloseEvent','QuestId','Phase','EventId','Title','Message')){if($Before.$key -cne $After.$key){throw "Map party condition changed: $key"}}
 foreach($key in @('Address','Panel','Text')){if($Before.Button.$key -cne $After.Button.$key){throw 'Map party condition close control changed'}}
}
function Complete-FgoEventMapPartyConditionClose {
 param($Flow,$Expected,$Quest,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,30)][int]$Seconds=30)
 Assert-FgoEventMapRuntime $Flow
 $condition=$Pending.data.condition
 if($Pending.action -cne 'input-attempt' -or $Pending.data.kind -cne 'map-party-condition-close' -or $Pending.data.questId -ne $Quest.QuestId -or $Pending.data.phase -ne $Quest.Phase -or
  $condition.QuestId -ne $Quest.QuestId -or $condition.Phase -ne ($Quest.Phase+1) -or $condition.EventId -ne $Expected.eventId -or $Quest.WarId -ne $Expected.warId -or -not $condition.Root -or -not $condition.Setup -or -not $condition.Dialog){throw 'Saved map condition close does not match this quest'}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0
 do{
  & $CheckLimit
  Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $closed=$Flow.reader.ReadEventMapPartyConditionClosed([int]$condition.QuestId,[int]$condition.Phase,[int]$condition.EventId,[ulong]$condition.Root,[ulong]$condition.Setup,[ulong]$condition.Dialog)
  if($closed){$stable++}else{$stable=0}
  if($stable -ge 2){
   & $Record 'input-confirmed' @{kind='map-party-condition-close';questId=$Quest.QuestId;phase=$Quest.Phase;proof='same-owned-prepared-party-and-condition-closed-twice'}
   & $Record 'map-party-condition-closed' @{questId=$Quest.QuestId;phase=($Quest.Phase+1);dialog=$condition.Dialog;inputSent=0;proof='same-owned-prepared-party-and-condition-closed-twice'}
   return
  }
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Map party condition close remains unconfirmed; no retry'
}
function Invoke-FgoEventMapPartyConditionClose {
 param($Flow,$Expected,$Quest,$Condition,[scriptblock]$CheckLimit={},[scriptblock]$Record)
 Assert-FgoEventMapRuntime $Flow
 $intent=@{action='input-attempt';data=@{kind='map-party-condition-close';questId=$Quest.QuestId;phase=$Quest.Phase;condition=$Condition}}
 $null=Invoke-FgoMemoryButton $Flow '閉じる' -RequiredText $Condition.Title -SnapshotValidator {
  param($v)& $CheckLimit
  Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $fresh=$Flow.reader.ReadEventMapPartyCondition([int]$Quest.QuestId,[int]($Quest.Phase+1),[int]$Expected.eventId)
  Assert-FgoEventMapPartyConditionSame $Condition $fresh
  return $v.SceneRoot -eq $fresh.Root -and (Get-FgoMemoryButton $v '閉じる' -RequiredText $Condition.Title).Address -eq $fresh.Button.Address
 } -BeforeSend {& $CheckLimit;& $Record $intent.action $intent.data}
 Complete-FgoEventMapPartyConditionClose $Flow $Expected $Quest $intent $CheckLimit $Record
}
function Confirm-FgoEventMapQuestPartyPending {
 param($Flow,$Quest,$Before,$Pending,[scriptblock]$CheckLimit={})
 Assert-FgoEventMapRuntime $Flow
 if($Pending.data.kind -cne 'quest' -or $Pending.action -cne 'input-attempt' -or $Pending.data.questId -ne $Quest.QuestId -or $Pending.data.phase -ne $Quest.Phase -or $Before.QuestId -ne $Quest.QuestId -or -not $Before.Owner){throw 'Saved quest input does not match this map party'}
 if($Quest.RepeatProgress){Assert-FgoEventRepeatProgress $Quest $Before $Quest.RepeatProgress}
 elseif($Before.Phase -ne $Quest.Phase){throw 'Saved quest input phase does not match this map party'}
 $previous=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;$ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'PartyOrganizationRootComponent' -or $ui.SceneState -cne 'WaitQuest'){throw 'Map quest did not reach a stable party screen'}
  $setup=$Flow.reader.ReadEventSetup()
  if(-not $setup.Setup -or -not $setup.Root -or $setup.Root -ne $ui.SceneRoot -or $setup.QuestId -ne $Quest.QuestId -or $setup.Phase -ne ($Quest.Phase+1)){throw 'Saved quest belongs to another prepared party'}
  $progress=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Before.$key -ne $progress.$key){throw 'Map quest progress changed before party confirmation'}}
  if($previous){foreach($key in @('Root','Setup','QuestId','Phase')){if($previous.$key -ne $setup.$key){throw 'Prepared map party changed during confirmation'}}}
  $previous=$setup;if($pass -eq 0){Start-Sleep -Milliseconds 250}
 }
 return @{kind='quest';questId=$Quest.QuestId;phase=$Quest.Phase;party=$setup;proof='same-owned-prepared-map-party-and-unchanged-progress-twice';inputSent=0}
}
