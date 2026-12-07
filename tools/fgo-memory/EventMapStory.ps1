# A confirmed map-story skip can animate while its old waiting/skip UI remains.
# Keep its own durable intent until the script detaches or reaches owned choices.
function Complete-FgoEventMapStorySkip {
 param($Flow,$Expected,$Quest,[ulong]$ScriptClass,$Saved,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,180)][int]$Seconds=180)
 Assert-FgoEventMapRuntime $Flow
 $before=$Saved.story
 if($Saved.questId -ne $Quest.QuestId -or $Saved.phase -ne $Quest.Phase -or $Quest.WarId -ne $Expected.warId -or -not $before.Active -or -not $before.Callback -or -not $before.Manager -or
  $before.QuestId -ne $Quest.QuestId -or $before.Phase -ne ($Quest.Phase+1) -or -not $Saved.button.Text -or -not $Saved.button.Address){throw 'Saved map story skip belongs to another story'}
 if($Pending -and ($Pending.action -cne 'input-attempt' -or $Pending.data.kind -cne 'button' -or $Pending.data.questId -ne $Quest.QuestId -or $Pending.data.text -cne $Saved.button.Text)){throw 'Another uncertain input prevents map skip reconciliation'}
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$previous=$null;$stable=0
 do{
  & $CheckLimit
  Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $live=Read-FgoEventStory $Flow $ScriptClass $CheckLimit
  if($live.Manager -ne $before.Manager){throw 'Map story manager changed after skip'}
  $proof=$null;$key=$null
  if(-not $live.Active -and -not $live.Callback){
   $ui=Read-FgoEventSnapshot $Flow $CheckLimit
   if(-not $ui.SceneChanging -and $ui.SceneRoot -and $ui.SceneRoot -eq $live.SceneRoot){$proof='owned-script-callback-detached';$key="$proof/$($ui.SceneRoot)/$($ui.Scene)"}
  }elseif($live.Active){
   if($live.QuestId -ne $Quest.QuestId -or $live.Phase -ne ($Quest.Phase+1) -or $live.Callback -ne $before.Callback -or $live.SceneRoot -ne $before.SceneRoot){throw 'Map story owner changed before skip completion'}
   if($live.Choosing -and $live.Index -gt $before.Index){
    $choices=@($Flow.reader.ReadEventChoices($ScriptClass))
    if($choices.Count -gt 0){$proof='same-owned-story-advanced-to-choices';$key="$proof/$($live.SceneRoot)/$($live.Index)/"+(@($choices|ForEach-Object {"$($_.Manager)/$($_.Row)/$($_.View)/$($_.Text)"}) -join ',')}
   }
  }
  if($key -and $key -ceq $previous){$stable++}elseif($key){$stable=1}else{$stable=0}
  $previous=$key
  if($stable -ge 2){
   & $Record 'input-confirmed' @{kind='map-story-skip';questId=$Quest.QuestId;phase=$Quest.Phase;proof=$proof;inputSent=0}
   & $Record 'map-story-skip-confirmed' @{questId=$Quest.QuestId;phase=$Quest.Phase;proof=$proof;inputSent=0}
   return
  }
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Confirmed map story skip has not detached or reached owned choices; no retry'
}
function Test-FgoEventMapStoryStatusProfile($Quest){
 if($Quest.WarId -ne 9206 -or $Quest.Type -ne 1 -or $Quest.AfterClear -ne 1 -or $Quest.RepeatProgress){return $false}
 # Counts from the owned build503/event80632 map source. Only the known
 # challenged bit is accepted, after exact owned-story confirmation twice.
 $phaseCounts=@{
  94162301=3;94162302=6;94162303=2;94162304=6;94162305=2
  94162306=4;94162307=2;94162308=4;94162309=3;94162310=5
  94162311=3;94162313=1;94162318=1
  94162400=1;94162401=1;94162402=1;94162403=1;94162404=2;94162405=1;94162406=1
 }
 return $phaseCounts.ContainsKey([int]$Quest.QuestId) -and $Quest.PhaseCount -eq $phaseCounts[[int]$Quest.QuestId] -and $Quest.Phase -ge 0 -and $Quest.Phase -lt $Quest.PhaseCount
}
function Get-FgoEventMapStoryEntryProgressMode($Flow,$Expected,$Quest,$Before,$After){
 foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount')){if($After.$key -ne $Before.$key){throw 'Map quest progressed before story entry confirmation'}}
 if($After.Status -eq $Before.Status){return 'unchanged'}
 # Build503 UserQuestEntity.StatusFlag.CHALLENGED_NEWEST_PHASE == 16.
 # This records entry into a typed event story, never a clear or counter gain.
 if($Flow.target.versionCode -eq 503 -and $Expected.eventId -eq 80632 -and $Expected.warId -eq 9206 -and (Test-FgoEventMapStoryStatusProfile $Quest) -and $Before.Owner -gt 0 -and $Before.QuestId -eq $Quest.QuestId -and $Before.Phase -eq $Quest.Phase -and $Before.Status -eq 0 -and $After.Status -eq 16){return 'newest-phase-challenged'}
 throw 'Unsupported map story entry status change'
}
function Confirm-FgoEventMapQuestStoryPending {
 param($Flow,$Expected,$Quest,$Before,$Pending,[ulong]$ScriptClass,[scriptblock]$CheckLimit={})
 Assert-FgoEventMapRuntime $Flow
 if($Pending.action -cne 'input-attempt' -or $Pending.data.kind -cne 'quest' -or $Pending.data.questId -ne $Quest.QuestId -or $Pending.data.phase -ne $Quest.Phase -or $Before.QuestId -ne $Quest.QuestId -or $Quest.WarId -ne $Expected.warId -or -not $Before.Owner -or $Before.Phase -ne $Quest.Phase -or $Quest.RepeatProgress){throw 'Saved quest input does not match this map story'}
 $previous=$null;$previousMode=$null;$snapshotUntil=[DateTimeOffset]::UtcNow.AddSeconds(30)
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit
  Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'BattleScriptRootComponent' -or -not $ui.SceneRoot){throw 'Map quest has not reached its owned stable story; no retry'}
  try{$story=$Flow.reader.ReadEventStory($ScriptClass)}catch{
   # Only a torn read of the same live scene is eligible for another read.
   # Re-enter the entire proof pass, including UI, owner and progress checks.
   if($_.Exception.GetBaseException().Message -notin @('Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $snapshotUntil){throw}
   Start-Sleep -Milliseconds 250;$pass--;continue
  }
  if(-not $story.Active -or -not $story.Manager -or -not $story.Callback -or $story.SceneRoot -ne $ui.SceneRoot -or $story.QuestId -ne $Quest.QuestId -or $story.Phase -ne ($Quest.Phase+1)){throw 'Map quest story belongs to another entry'}
  $progress=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
  $mode=Get-FgoEventMapStoryEntryProgressMode $Flow $Expected $Quest $Before $progress
  if($previousMode -and $mode -cne $previousMode){throw 'Map story entry status changed during confirmation'};$previousMode=$mode
  if($previous){foreach($key in @('Manager','Callback','SceneRoot','QuestId','Phase')){if($previous.$key -ne $story.$key){throw 'Map quest story owner changed during confirmation'}}}
  $previous=$story;if($pass -eq 0){Start-Sleep -Milliseconds 250}
 }
 return @{kind='quest';questId=$Quest.QuestId;phase=$Quest.Phase;story=$story;progressMode=$mode;before=$Before;after=$progress;proof=$(if($mode -ceq 'unchanged'){'same-owned-map-story-and-unchanged-progress-twice'}else{'same-owned-story-and-only-newest-phase-challenged-flag-twice'});inputSent=0}
}
