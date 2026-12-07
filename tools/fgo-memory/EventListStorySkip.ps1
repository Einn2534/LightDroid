# List stories can stop at another message/choice without changing quest phase.
# The skip widget is reused there, so its address alone is not an input identity.
function Get-FgoEventStoryInputIdentity($Story){
 if(-not $Story.Active -or -not $Story.Manager -or -not $Story.Callback -or -not $Story.SceneRoot -or $Story.QuestId -le 0 -or $Story.Phase -lt 1 -or $null -eq $Story.Index -or $Story.Index -lt 0){throw 'Story input has no owned execution position'}
 return "$($Story.Manager)/$($Story.Callback)/$($Story.SceneRoot)/$($Story.QuestId)/$($Story.Phase)/$($Story.Index)"
}
function Assert-FgoEventStoryInputSame($Current,$Before){
 if((Get-FgoEventStoryInputIdentity $Current) -cne (Get-FgoEventStoryInputIdentity $Before)){throw 'Story execution position changed before input'}
}
function Get-FgoEventStoryProcessIdentity($Target){
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if(-not $Target.$key){throw 'Story input has no verified process identity'}}
 return "$($Target.deviceId)/$($Target.hostPid)/$(([DateTimeOffset]$Target.hostStartedAt).UtcDateTime.Ticks)/$($Target.guestPid)/$($Target.guestStartTicks)/$($Target.versionCode)"
}
function Assert-FgoEventListStorySkipIntent($Saved,$Quest,$Before,$Target){
 $null=Get-FgoEventStoryInputIdentity $Saved.story
 if($Saved.questId -ne $Quest.QuestId -or $Saved.phase -ne $Quest.Phase -or $Saved.warId -ne $Quest.WarId -or
  $Saved.story.QuestId -ne $Quest.QuestId -or $Saved.story.Phase -ne ($Quest.Phase+1) -or
  -not $Saved.button.Address -or -not $Saved.button.Panel -or $Saved.button.Text -cne 'はい' -or
  -not $Before.Owner -or $Before.QuestId -ne $Quest.QuestId -or $Before.Phase -ne $Quest.Phase){throw 'Saved list story skip belongs to another quest'}
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Saved.before.$key -ne $Before.$key){throw 'Saved list story skip baseline changed'}}
 if($Saved.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Target)){throw 'List story skip process changed; no retry'}
}
function Complete-FgoEventListStorySkip {
 param($Flow,$Expected,$Quest,$Before,[ulong]$ScriptClass,$Saved,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,180)][int]$Seconds=60)
 Assert-FgoEventListStorySkipIntent $Saved $Quest $Before $Flow.target
 if($Pending -and ($Pending.action -cne 'input-attempt' -or $Pending.data.kind -cne 'button' -or $Pending.data.questId -ne $Quest.QuestId -or $Pending.data.text -cne $Saved.button.Text)){throw 'Another uncertain input prevents list skip reconciliation'}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$previous=$null;$stable=0
 do{
  & $CheckLimit
  if($Saved.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Flow.target)){throw 'List story skip process changed; no retry'}
  try{
  if($Expected){Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected}
  $live=Read-FgoEventStory $Flow $ScriptClass $CheckLimit
  if($live.Manager -ne $Saved.story.Manager){throw 'List story manager changed after skip'}
  $key=$null;$proof=$null
  if($live.Active){
   foreach($field in @('Callback','SceneRoot','QuestId','Phase')){if($live.$field -ne $Saved.story.$field){throw 'List story owner changed after skip'}}
   if($live.Index -lt $Saved.story.Index){throw 'List story execution position regressed after skip'}
   if($live.Index -gt $Saved.story.Index -and ($live.Choosing -or $live.WaitingForText)){
    $confirm=$Flow.reader.ReadEventSkipConfirmation($ScriptClass)
    if(-not $confirm -or -not $confirm.CenterVisible){
     $proof='same-owned-story-advanced-to-input'
     $key="$(Get-FgoEventStoryInputIdentity $live)/$($live.Choosing)/$($live.WaitingForText)"
    }
   }
  }elseif(-not $live.Callback){
   $ui=Read-FgoEventSnapshot $Flow $CheckLimit
   if($ui.Status -ceq 'matched' -and -not $ui.SceneChanging -and $ui.SceneRoot -and $ui.SceneRoot -eq $live.SceneRoot){$proof='owned-script-callback-detached';$key="$proof/$($ui.SceneRoot)/$($ui.Scene)"}
  }
  $progress=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
  if($progress.Owner -ne $Before.Owner -or $progress.QuestId -ne $Quest.QuestId -or $progress.Phase -lt $Before.Phase -or $progress.ClearCount -lt $Before.ClearCount -or $progress.ChallengeCount -lt $Before.ChallengeCount){throw 'List story progress owner or counters changed after skip'}
  }catch{
   # Only input-free scene observations retry, within the original deadline.
   if($_.Exception.GetBaseException().Message -cnotin @('Story scene is changing','Scene is changing','Flow state changed during read','Flow changed before snapshot validation','Pointer outside supported user address space') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   $previous=$null;$stable=0;Start-Sleep -Milliseconds 250;continue
  }
  if($key -and $key -ceq $previous){$stable++}elseif($key){$stable=1}else{$stable=0}
  $previous=$key
  if($stable -ge 2){
   & $Record 'input-confirmed' @{kind='list-story-skip';questId=$Quest.QuestId;phase=$Quest.Phase;proof=$proof;inputSent=0}
   & $Record 'list-story-skip-confirmed' @{questId=$Quest.QuestId;phase=$Quest.Phase;beforeIndex=$Saved.story.Index;afterIndex=$live.Index;proof=$proof;inputSent=0}
   return
  }
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Submitted list story skip has not advanced to input or detached; no retry'
}
