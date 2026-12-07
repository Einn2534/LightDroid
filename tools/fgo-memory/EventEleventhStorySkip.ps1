# Act eleven reuses its skip controls after an owned choice advances the
# script. Retain a durable, per-script-position input history for this family.
function Test-FgoEleventhStorySkipProfile($Quest){
 return $Quest.QuestId -eq 94162311 -and $Quest.WarId -eq 9206 -and $Quest.Type -eq 1 -and $Quest.AfterClear -eq 1 -and $Quest.PhaseCount -eq 3 -and $Quest.Phase -ge 0 -and $Quest.Phase -lt 3 -and $Quest.Flags -eq 2 -and $Quest.Cost -eq 0 -and $Quest.ConsumeType -eq 1
}
function Get-FgoEleventhStorySkipScope($Source){
 $t=$Source.target;$s=$Source.story
 return "$($t.deviceId)/$($t.hostPid)/$(([DateTimeOffset]$t.hostStartedAt).UtcDateTime.Ticks)/$($t.guestPid)/$($t.guestStartTicks)/$($t.versionCode)/$($Source.before.Owner)/$($Source.quest.QuestId)/$($Source.quest.Phase)/$($s.Manager)/$($s.Callback)/$($s.SceneRoot)"
}
function Assert-FgoEleventhStorySkipSource($Source){
 $s=$Source.story;$b=$Source.button;$p=$Source.before
 if($Source.kind -cne 'eleventh-story-skip' -or $Source.target.versionCode -ne 503 -or -not (Test-FgoEleventhStorySkipProfile $Source.quest) -or $b.Text -cnotin @('btn_skip','はい') -or -not $b.Address -or -not $b.Panel -or -not $s.Active -or -not $s.WaitingForText -or $s.Choosing -or $s.State -ne 4 -or $s.Index -lt 0 -or -not $s.Manager -or -not $s.Callback -or -not $s.SceneRoot -or $s.QuestId -ne 94162311 -or $s.Phase -ne $Source.quest.Phase+1 -or $p.QuestId -ne 94162311 -or -not $p.Owner -or -not $p.Entity -or $p.Phase -ne $Source.quest.Phase -or $p.ClearCount -ne 0 -or $p.ChallengeCount -ne $p.Phase -or $p.Status -ne 16){throw 'Invalid eleventh story skip source'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if(-not $Source.target.$key){throw 'Eleventh skip lost its session'}}
 if($Source.scope -cne (Get-FgoEleventhStorySkipScope $Source) -or $Source.key -cne "$($Source.scope)/$($s.Index)/$($b.Text)"){throw 'Eleventh skip generation key changed'}
}
function Assert-FgoEleventhStorySkipHistory($History,$Source){
 Assert-FgoEleventhStorySkipSource $Source
 if($null -eq $History){return}
 foreach($entry in @($History)){
  Assert-FgoEleventhStorySkipSource $entry
  if($entry.key -ceq $Source.key){throw 'Eleventh skip at this script position was already submitted; no retry'}
  if($entry.scope -ceq $Source.scope -and $entry.story.Index -gt $Source.story.Index){throw 'Eleventh script moved backwards; no skip retry'}
 }
}
function Get-FgoEleventhStorySkipSource($Flow,$Expected,$Quest,$Before,$Story,$Widget,$Frame,[ulong]$ScriptClass){
 Assert-FgoEventMapRuntime $Flow
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or -not (Test-FgoEleventhStorySkipProfile $Quest)){throw 'Unsupported eleventh skip context'}
 Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9206,80632)) $Expected
 $live=$Flow.reader.ReadEventStory($ScriptClass)
 foreach($key in @('Active','WaitingForText','Choosing','Manager','Message','Callback','SceneRoot','Dialog','Panel','TouchSurface','QuestId','Phase','Index','State','PanelDepth')){if($live.$key -cne $Story.$key){throw 'Eleventh story changed before skip input'}}
 if($Frame.Status -cne 'matched' -or $Frame.SceneChanging -or $Frame.Scene -cne 'BattleScriptRootComponent' -or $Frame.SceneRoot -ne $live.SceneRoot){throw 'Eleventh skip scene changed'}
 $drawn=@($Frame.Widgets|Where-Object {$_.Address -eq $Widget.Address -and $_.Panel -eq $Widget.Panel -and $_.Type -ceq $Widget.Type -and $_.Text -ceq $Widget.Text -and $_.CenterVisible -and $_.GeometrySupportsInput})
 if($drawn.Count -ne 1){throw 'Eleventh skip is not uniquely drawn in its current scene'}
 foreach($key in @('X','Y','Left','Top','Right','Bottom')){if($drawn[0].$key -cne $Widget.$key){throw 'Eleventh skip geometry changed'}}
 $owned=$Flow.reader.ReadEventSkipConfirmation($ScriptClass)
 if($Widget.Text -ceq 'btn_skip'){
  if($Widget.Type -cne 'UISprite' -or $owned){throw 'Eleventh skip confirmation is already open'}
 }elseif($Widget.Text -ceq 'はい'){
  if(-not $owned){throw 'Eleventh skip confirmation is not owned'}
  foreach($key in @('Address','Panel','Type','Text','X','Y','Left','Top','Right','Bottom')){if($owned.$key -cne $Widget.$key){throw 'Eleventh skip confirmation changed'}}
 }else{throw 'Unknown eleventh skip control'}
 $progress=$Flow.reader.ReadEventProgress(94162311)
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($progress.$key -ne $Before.$key){throw 'Eleventh skip quest progress changed'}}
 # These are the final raw reads after the other native source checks. A
 # changed script, new overlay or changed input target must stop before intent.
 $finalStory=$Flow.reader.ReadEventStory($ScriptClass)
 foreach($key in @('Active','WaitingForText','Choosing','Manager','Message','Callback','SceneRoot','Dialog','Panel','TouchSurface','QuestId','Phase','Index','State','PanelDepth')){if($finalStory.$key -cne $live.$key){throw 'Eleventh story changed during final source validation'}}
 $finalFrame=$Flow.reader.Read()
 foreach($key in @('Status','Scene','SceneRoot','SceneState','SceneChanging')){if($finalFrame.$key -cne $Frame.$key){throw 'Eleventh skip final scene changed'}}
 $finalButton=Get-FgoMemoryButton $finalFrame $Widget.Text -Type $Widget.Type -OwnedAddress $Widget.Address -OwnedPanel $Widget.Panel
 foreach($key in @('Address','Panel','Type','Text','X','Y','Left','Top','Right','Bottom')){if($finalButton.$key -cne $Widget.$key){throw 'Eleventh skip final control changed'}}
 $point=Get-FgoButtonTouchPoint $finalButton;$oldPoint=Get-FgoButtonTouchPoint $Widget
 $minimum=if($Widget.Text -ceq 'btn_skip'){58}else{1};$touchY=[Math]::Max($minimum,$point.Y);$oldTouchY=[Math]::Max($minimum,$oldPoint.Y)
 if($point.X -ne $oldPoint.X -or $touchY -ne $oldTouchY -or $touchY -le $finalButton.Top+2 -or $touchY -ge $finalButton.Bottom-2){throw 'Eleventh skip final touch point changed'}
 if(@($finalFrame.Widgets|Where-Object {$_.PanelDepth -gt $finalButton.PanelDepth -and $_.Left -lt $point.X -and $_.Right -gt $point.X -and $_.Top -lt $touchY -and $_.Bottom -gt $touchY -and -not (Test-FgoNonBlockingDecoration $finalFrame $_)}).Count){throw 'Eleventh skip final touch point is covered'}
 Assert-FgoFlowInputTarget $Flow
 $target=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$key]=$Flow.target.$key}
 $source=@{kind='eleventh-story-skip';quest=@{};before=$progress;story=$finalStory;button=@{Address=$Widget.Address;Panel=$Widget.Panel;Text=$Widget.Text};target=$target}
 foreach($key in @('QuestId','WarId','Type','AfterClear','Phase','PhaseCount','Flags','ConsumeType','Cost')){$source.quest[$key]=$Quest.$key}
 $source.scope=Get-FgoEleventhStorySkipScope $source;$source.key="$($source.scope)/$($live.Index)/$($Widget.Text)"
 Assert-FgoEleventhStorySkipSource $source;return $source
}
function Assert-FgoEleventhStorySkipJournal($State,$Settings,$Name,$Data,$Flow){
 $source=if($Name -ceq 'input-attempt'){$Data.eleventhSkip}else{$State.pending.data.eleventhSkip}
 Assert-FgoEleventhStorySkipSource $source
 if($Settings.navigationType -cne 'map' -or $Settings.expectedEvent.warId -ne 9206 -or $Settings.expectedEvent.eventId -ne 80632 -or $State.activeQuestKind -cne 'main' -or -not (Test-FgoEleventhStorySkipProfile $State.activeQuest) -or $State.activeQuest.Phase -ne $source.quest.Phase){throw 'Eleventh skip journal has no active story'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$source.target.$key -cne [string]$Flow.target.$key){throw 'Eleventh skip belongs to another session'}}
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($source.before.$key -ne $State.before.$key){throw 'Eleventh skip journal progress changed'}}
 if($Name -ceq 'input-attempt'){
  if($State.pending -or $Data.kind -cne 'button' -or $Data.questId -ne 94162311 -or $Data.text -cne $source.button.Text){throw 'Eleventh skip overlaps another input'}
  foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $null -ne $State[$key] -and -not ($key -ceq 'mapStorySkipPending' -and $Data.text -ceq 'はい')){throw 'Another pending action prevents eleventh skip'}}
  if($Data.text -ceq 'はい'){
   $saved=$State.mapStorySkipPending
   if(-not $saved -or $saved.questId -ne 94162311 -or $saved.phase -ne $source.quest.Phase -or $saved.story.Index -ne $source.story.Index -or $saved.story.Callback -ne $source.story.Callback -or $saved.story.Manager -ne $source.story.Manager -or $saved.button.Address -ne $source.button.Address -or $saved.button.Panel -ne $source.button.Panel){throw 'Eleventh skip confirmation has no saved owned plan'}
  }
  Assert-FgoEleventhStorySkipHistory $State.eleventhStorySkipHistory $source
 }elseif($Name -ceq 'input-confirmed'){
  if(@($State.eleventhStorySkipHistory|Where-Object key -ceq $source.key).Count -ne 1){throw 'Eleventh skip receipt lost its original history'}
  if($Data.kind -ceq 'map-story-skip'){
   $saved=$State.mapStorySkipPending
   if($source.button.Text -cne 'はい' -or $Data.questId -ne 94162311 -or $Data.phase -ne $source.quest.Phase -or $Data.inputSent -ne 0 -or $Data.proof -cnotin @('owned-script-callback-detached','same-owned-story-advanced-to-choices') -or -not $saved -or $saved.story.Index -ne $source.story.Index -or $saved.story.Manager -ne $source.story.Manager -or $saved.story.Callback -ne $source.story.Callback -or $saved.story.SceneRoot -ne $source.story.SceneRoot -or $saved.button.Address -ne $source.button.Address){throw 'Eleventh skip has no matching native completion proof'}
  }elseif($Data.text -cne $source.button.Text -or $Data.address -ne $source.button.Address -or $Data.panel -ne $source.button.Panel){throw 'Eleventh skip delivery receipt lost its original intent'}
 }else{throw 'Unknown eleventh skip journal action'}
}
