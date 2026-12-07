# Paging of the map event's owned reward tutorial; list events are unchanged.
function Assert-FgoEventMapTutorialSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Map tutorial disappeared before input'}
 foreach($key in @('Root','Common','Dialog','Callback','BasePanel','Page','EventId','FlagId','Index','PageCount','ImageId','MissionId','ActionManager','Owner','ImageAsset','ActionIds')){
  if($Before.$key -ne $After.$key){throw "Map tutorial $key changed before input"}
 }
 foreach($key in @('Address','Panel','Type','Text','PanelDepth')){if($Before.Button.$key -cne $After.Button.$key){throw 'Map tutorial button changed before input'}}
 if([Math]::Abs($Before.Button.X-$After.Button.X) -gt 0.5 -or [Math]::Abs($Before.Button.Y-$After.Button.Y) -gt 0.5){throw 'Map tutorial button moved before input'}
}
function Test-FgoEventMapTutorialAdvanced($Before,$After){
 if(-not $After){return $Before.Index -eq $Before.PageCount-1}
 foreach($key in @('Root','Common','Dialog','Callback','BasePanel','EventId','FlagId','PageCount')){if($Before.$key -ne $After.$key){throw 'Map tutorial owner changed after input; no retry'}}
 if($After.Index -eq $Before.Index){return $false}
 if($After.Index -ne $Before.Index+1 -or $After.Page -eq $Before.Page -or $After.ImageId -eq $Before.ImageId){throw 'Map tutorial advanced to an unexpected page; no retry'}
 return $true
}
function Read-FgoEventMapTutorial($Context,$Expected,[scriptblock]$CheckLimit){
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30)
 do{
  & $CheckLimit
  try{
   try{return $Context.reader.ReadEventMapTutorial([int]$Expected.warId,[int]$Expected.eventId,(Resolve-FgoFlowCommonUiClass $Context))}catch{
    if($_.Exception.GetBaseException().Message -cne 'Foreign event map tutorial'){throw}
    return $Context.reader.ReadEventMapTutorial([int]$Expected.warId,[int]$Expected.eventId,(Resolve-FgoFlowCommonUiClass $Context),$true)
   }
  }catch{
   if($_.Exception.GetBaseException().Message -notin @('Event map tutorial is not ready','Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 250
  }
 }while($true)
}
function Invoke-FgoEventMapRewardTutorial {
 param($Context,$Expected,[scriptblock]$CheckLimit,[scriptblock]$Record)
 Assert-FgoEventMapRuntime $Context
 $seen=[Collections.Generic.HashSet[string]]::new()
 for($step=0;$step -lt 32;$step++){
  & $CheckLimit;$tutorialOwner=Read-FgoEventMapTutorial $Context $Expected $CheckLimit
  if(-not $tutorialOwner){return}
  $identity="$($tutorialOwner.Root)/$($tutorialOwner.Dialog)/$($tutorialOwner.FlagId)/$($tutorialOwner.Index)/$($tutorialOwner.ImageId)"
  if(-not $seen.Add($identity)){throw 'A submitted map tutorial page returned; no retry'}
  $minimumY=if($tutorialOwner.Button.Type -ceq 'UISprite'){58}else{1}
  $receipt=Invoke-FgoMemoryButton $Context $tutorialOwner.Button.Text -Type $tutorialOwner.Button.Type -MinimumY $minimumY -SnapshotValidator {
   param($v)& $CheckLimit
   if($v.Scene -cne 'EventRewardRootComponent' -or $v.SceneRoot -ne $tutorialOwner.Root){throw 'Map tutorial scene changed before input'}
   $fresh=Read-FgoEventMapTutorial $Context $Expected $CheckLimit;Assert-FgoEventMapTutorialSame $tutorialOwner $fresh
   return (Get-FgoMemoryButton $v $tutorialOwner.Button.Text -Type $tutorialOwner.Button.Type).Address -eq $fresh.Button.Address
  } -BeforeSend {
   & $CheckLimit;& $Record 'input-attempt' @{kind='map-tutorial';identity=$identity;eventId=$tutorialOwner.EventId;flagId=$tutorialOwner.FlagId;page=$tutorialOwner.Index;pageCount=$tutorialOwner.PageCount;imageId=$tutorialOwner.ImageId;owner=$tutorialOwner}
  }
  $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$stable=0
  do{
   & $CheckLimit;Start-Sleep -Milliseconds 250;$after=Read-FgoEventMapTutorial $Context $Expected $CheckLimit
   if(Test-FgoEventMapTutorialAdvanced $tutorialOwner $after){$stable++}else{$stable=0}
   if($stable -ge 2){
    if($tutorialOwner.ActionManager){& $Record 'mission-actions-pending' @{missionId=$tutorialOwner.MissionId;eventId=$tutorialOwner.EventId;owner=$tutorialOwner.Owner;manager=$tutorialOwner.ActionManager;identity=$identity}}
    & $Record 'input-confirmed' @{kind='map-tutorial';identity=$identity;page=$tutorialOwner.Index;proof='same-event-owned-tutorial-page-advanced';receipt=$receipt};break
   }
   if([DateTimeOffset]::UtcNow -ge $until){throw 'Map tutorial did not confirm page advancement; no retry'}
  }while($true)
  if($tutorialOwner.ActionManager){
   # Closing the image continues mission notices, voice and automatic map
   # transitions. Wait without touching the reward screen underneath.
   $actionUntil=[DateTimeOffset]::UtcNow.AddSeconds(90);$idleReads=0
   do{
    & $CheckLimit;Start-Sleep -Milliseconds 300
    if($Context.reader.EventMissionActionsSettled([ulong]$tutorialOwner.ActionManager,[int]$tutorialOwner.MissionId)){$idleReads++}else{$idleReads=0}
    if($idleReads -ge 2){& $Record 'mission-actions-confirmed' @{missionId=$tutorialOwner.MissionId;proof='same-mission-action-queue-settled-twice'};break}
    $actionScene=$Context.reader.ReadScene()
    if($actionScene.Scene -ceq 'EventRewardRootComponent' -and -not $actionScene.SceneChanging){
     $nextTutorial=Read-FgoEventMapTutorial $Context $Expected $CheckLimit
     if($nextTutorial){break}
    }
    if([DateTimeOffset]::UtcNow -ge $actionUntil){throw 'Mission actions did not settle after tutorial; no underlying input sent'}
   }while($true)
   $actionScene=$Context.reader.ReadScene()
   if($actionScene.Scene -ceq 'TerminalSceneComponent'){return}
  }
 }
 throw 'Map tutorial exceeded its page limit'
}
function Confirm-FgoEventMapTutorialPending {
 param($Context,$Expected,$Pending,[scriptblock]$CheckLimit,[scriptblock]$Record)
 Assert-FgoEventMapRuntime $Context
 $data=$Pending.data
 if($data.kind -cne 'map-tutorial' -or $data.eventId -ne $Expected.eventId -or $data.page -ge $data.pageCount-1){throw 'Map tutorial pending input cannot be safely reconciled; no retry'}
 $parts=@($data.identity -split '/')
 if($parts.Count -ne 5 -or $parts[2] -ne [string]$data.flagId -or $parts[3] -ne [string]$data.page -or $parts[4] -ne [string]$data.imageId){throw 'Invalid map tutorial pending identity'}
 $current=Read-FgoEventMapTutorial $Context $Expected $CheckLimit
 if(-not $current -or [string]$current.Root -cne $parts[0] -or [string]$current.Dialog -cne $parts[1] -or $current.FlagId -ne $data.flagId -or
  $current.PageCount -ne $data.pageCount -or $current.Index -ne $data.page+1 -or $current.ImageId -eq $data.imageId){throw 'Pending map tutorial page has not confirmed the exact successor; no retry'}
 if($data.owner -and -not (Test-FgoEventMapTutorialAdvanced $data.owner $current)){throw 'Pending tutorial owner did not advance'}
 & $CheckLimit;Start-Sleep -Milliseconds 500
 Assert-FgoEventMapTutorialSame $current (Read-FgoEventMapTutorial $Context $Expected $CheckLimit)
 & $Record 'input-confirmed' @{kind='map-tutorial';identity=$data.identity;page=$data.page;proof='reconciled-same-event-owned-exact-successor-page';inputSent=0}
}

