# The twelfth act uses an event-only deck and a generated confirmation dialog.
function Test-FgoTwelfthIoriScope($Expected,$Quest){
 return $Expected.warId -eq 9206 -and $Expected.eventId -eq 80632 -and $Quest.WarId -eq 9206 -and $Quest.QuestId -eq 94162313 -and $Quest.Phase -eq 0 -and $Quest.PhaseCount -eq 1 -and $Quest.Type -eq 1 -and $Quest.AfterClear -eq 1 -and $Quest.Cost -eq 5 -and $Quest.ConsumeType -eq 1 -and $Quest.Flags -eq 0
}
function Assert-FgoTwelfthIoriPreparedOwner($Expected,$Quest,$Before,$Party,$Setup){
 if(-not (Test-FgoTwelfthIoriScope $Expected $Quest)){return}
 Assert-FgoTwelfthIoriBaseline $Before;Assert-FgoTwelfthIoriParty $Party
 if(-not $Party.Ready -or $Party.Owner -ne $Before.Owner -or $Party.Root -ne $Setup.Root -or $Party.Setup -ne $Setup.Setup -or $Setup.QuestId -ne 94162313 -or $Setup.Phase -ne 1){throw 'Twelfth Iori prepared party does not match the saved owner and current setup'}
}
function Assert-FgoTwelfthIoriBaseline($Before){
 if($Before.QuestId -ne 94162313 -or -not $Before.Owner -or $Before.Entity -ne 0 -or $Before.Phase -ne 0 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 0 -or $Before.Status -ne 0){throw 'Twelfth Iori has no unchanged unstarted baseline'}
}
function Assert-FgoTwelfthIoriParty($Party){
 if($Party.QuestId -ne 94162313 -or $Party.Phase -ne 1 -or $Party.EventId -ne 80632 -or $Party.MenuKind -ne 7 -or $Party.DeckId -ne 80632 -or -not $Party.Owner -or $Party.Cost -lt 0 -or $Party.MaxCost -lt 1 -or $Party.MaxCost -gt 500 -or @($Party.Members).Count -ne 6){throw 'Invalid twelfth Iori event party'}
 foreach($key in @('Root','Setup','Restriction','Rule','Party')){if(-not $Party.$key){throw 'Incomplete twelfth Iori event party'}}
 $followers=@($Party.Members|Where-Object Follower);$iori=@($Party.Members|Where-Object {$_.Position -lt 3 -and -not $_.Follower -and $_.Entity -and $_.UserServantId -and $_.ServantId -eq 106000})
 if($followers.Count -ne 1 -or [bool]$Party.Ready -ne ($Party.Cost -le $Party.MaxCost -and $iori.Count -gt 0)){throw 'Twelfth Iori readiness disagrees with owned frontline or cost'}
}
function Read-FgoTwelfthIoriContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={}){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;Assert-FgoTwelfthIoriBaseline $Before
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632){throw 'Twelfth Iori event changed'}
 Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9206,80632)) $Expected
 $p=$Flow.reader.ReadEventProgress(94162313);Assert-FgoTwelfthIoriBaseline $p
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.$key -ne $p.$key){throw 'Twelfth Iori progress changed'}}
 $inventory=$Flow.reader.ReadSilverApInventory();if($inventory.Owner -ne $Before.Owner){throw 'Twelfth Iori protected inventory owner changed'}
 return @{progress=$p;inventory=$inventory}
}
function Assert-FgoTwelfthIoriContextSame($Before,$After){
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.progress.$key -ne $After.progress.$key){throw 'Twelfth Iori progress changed'}}
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone','MaxAp','CarryAp','RecoverAt')){if($Before.inventory.$key -ne $After.inventory.$key){throw 'Twelfth Iori protected resources changed'}}
}
function Assert-FgoTwelfthIoriConfirmSame($Before,$After){
 Assert-FgoTwelfthIoriParty $Before.Party;Assert-FgoTwelfthIoriParty $After.Party
 Assert-FgoEventMapIoriPartySame $Before.Party $After.Party
 foreach($key in @('Menu','Dialog','Control','ClickEvent','CloseCallback','MenuCallback','Title','Message')){if($Before.$key -cne $After.$key){throw 'Twelfth Iori generated dialog changed'}}
 foreach($key in @('Address','Panel','Text','Type','X','Y','Left','Right','Top','Bottom')){if($Before.Button.$key -cne $After.Button.$key){throw 'Twelfth Iori execute control changed'}}
}
function Assert-FgoTwelfthIoriIntent($Saved){
 Assert-FgoTwelfthIoriBaseline $Saved.before;Assert-FgoTwelfthIoriParty $Saved.confirm.Party
 if($Saved.kind -cne 'twelfth-iori-auto' -or $Saved.confirm.Party.Ready -or $Saved.confirm.Party.Owner -ne $Saved.before.Owner -or $Saved.confirm.Title -cne '自動編成の実行確認' -or $Saved.confirm.Button.Text -cne '自動編成する'){throw 'Invalid twelfth Iori auto intent'}
 foreach($key in @('Menu','Dialog','Control','ClickEvent','CloseCallback','MenuCallback')){if(-not $Saved.confirm.$key){throw 'Incomplete twelfth Iori generated dialog'}}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if(-not $Saved.target.$key){throw 'Incomplete twelfth Iori session'}}
 if($Saved.target.versionCode -ne 503 -or $Saved.context.inventory.Owner -ne $Saved.before.Owner){throw 'Invalid twelfth Iori saved owner'}
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Saved.context.progress.$key -ne $Saved.before.$key){throw 'Twelfth Iori intent baseline mismatch'}}
}
function Find-FgoTwelfthIoriAutoConfirm($Flow){
 $class=$Flow.reader.ReadTwelfthIoriAutoDialogClass();$matches=@()
 foreach($address in [FgoRuntimeDiscovery]::SupportManagers($Flow.target.hostPid,$Flow.root,$class)){
  try{$null=$Flow.reader.ReadScene();$candidate=$Flow.reader.ReadTwelfthIoriAutoConfirm($address)}catch{continue}
  $matches+=,$candidate
 }
 if($matches.Count -ne 1){throw "Twelfth Iori generated dialog is missing or ambiguous ($($matches.Count))"}
 return $matches[0]
}
function Complete-FgoTwelfthIoriAuto($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 Assert-FgoTwelfthIoriIntent $Saved
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Twelfth Iori input belongs to another session; no retry'}}
 $source=$Saved.confirm.Party;$until=[DateTimeOffset]::UtcNow.AddSeconds(45);$previous=$null;$stable=0
 do{
  $current=Read-FgoTwelfthIoriContext $Flow $Expected $Saved.before $CheckLimit;Assert-FgoTwelfthIoriContextSame $Saved.context $current
  $scene=$Flow.reader.ReadScene()
  if(-not $scene.SceneChanging -and $scene.Scene -ceq 'PartyOrganizationRootComponent' -and $scene.SceneState -ceq 'WaitOrganizationSwap' -and $scene.SceneRoot -eq $source.Root){
   $formation=$Flow.reader.ReadEventFormation();$party=$Flow.reader.ReadTwelfthIoriParty();Assert-FgoTwelfthIoriParty $party
   Assert-FgoEventMapIoriPartySame $source $party -AllowFormationChange
   if($formation.Root -ne $source.Root -or $formation.Setup -ne $source.Setup -or $formation.QuestId -ne 94162313 -or $formation.Phase -ne 1 -or -not $party.Ready){throw 'Twelfth Iori generated formation is foreign or unready'}
   if($Flow.reader.ReadTwelfthIoriAutoDialogClosed([ulong]$source.Root,[ulong]$source.Setup,[ulong]$Saved.confirm.Dialog)){
    if($previous){Assert-FgoEventMapIoriPartySame $previous $party};$previous=$party;$stable++
    if($stable -ge 2){& $Record 'twelfth-iori-auto-confirmed' @{questId=94162313;phase=1;party=$party;dialog=$Saved.confirm.Dialog;proof='owned-event-deck-generated-with-frontline-Iori-valid-cost-unchanged-resources-twice';inputSent=0};return}
   }else{$previous=$null;$stable=0}
  }else{$previous=$null;$stable=0}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Twelfth Iori automatic formation is unconfirmed; no retry'
}
function Invoke-FgoTwelfthIoriAuto($Flow,$Expected,$Quest,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if(-not (Test-FgoTwelfthIoriScope $Expected $Quest)){throw 'Twelfth Iori auto has another quest scope'}
 $context=Read-FgoTwelfthIoriContext $Flow $Expected $Before $CheckLimit;$confirm=Find-FgoTwelfthIoriAutoConfirm $Flow
 $current=Read-FgoTwelfthIoriContext $Flow $Expected $Before $CheckLimit;Assert-FgoTwelfthIoriContextSame $context $current
 $fresh=$Flow.reader.ReadTwelfthIoriAutoConfirm([ulong]$confirm.Dialog);Assert-FgoTwelfthIoriConfirmSame $confirm $fresh
 if($fresh.Party.Owner -ne $Before.Owner){throw 'Twelfth Iori auto belongs to another owner'}
 $ui=$Flow.reader.Read()
 if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'PartyOrganizationRootComponent' -or $ui.SceneState -cne 'WaitQuest' -or $ui.SceneRoot -ne $fresh.Party.Root){throw 'Twelfth Iori auto scene changed'}
 $button=Get-FgoMemoryButton $ui '自動編成する' -RequiredText '自動編成の実行確認'
 foreach($key in @('Address','Panel','Type','Text','X','Y','Left','Right','Top','Bottom')){if($button.$key -cne $fresh.Button.$key){throw 'Twelfth Iori final execute control changed'}}
 Assert-FgoWidgetUncovered $ui $button;Assert-FgoFlowInputTarget $Flow;$point=Get-FgoButtonTouchPoint $button
 $target=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$key]=$Flow.target.$key}
 $saved=@{kind='twelfth-iori-auto';before=$Before;context=$current;confirm=$fresh;target=$target};Assert-FgoTwelfthIoriIntent $saved
 if($Preview){return @{saved=$saved;point=$point;inputSent=0}}
 & $CheckLimit;& $Record 'twelfth-iori-auto-input-attempt' $saved;Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoTwelfthIoriAuto $Flow $Expected $saved $CheckLimit $Record
}
function Assert-FgoTwelfthIoriJournal($State,$Settings,[string]$Name,$Data){
 if($Settings.navigationType -cne 'map' -or -not (Test-FgoTwelfthIoriScope $Settings.expectedEvent $State.activeQuest) -or $State.activeQuestKind -cne 'main' -or $State.pending -or $State.battleCompleted -or $State.battleEnded){throw 'Twelfth Iori auto has no unique prepared quest'}
 $held=if($Name -ceq 'twelfth-iori-auto-input-attempt'){$Data}else{$State.twelfthIoriAutoPending};Assert-FgoTwelfthIoriIntent $held
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($held.before.$key -ne $State.before.$key){throw 'Twelfth Iori journal baseline changed'}}
 $allowed=if($Name -ceq 'twelfth-iori-auto-confirmed'){'twelfthIoriAutoPending'}else{''}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $key -cne $allowed -and $null -ne $State[$key]){throw 'Another pending action prevents twelfth Iori auto'}}
 if($Name -ceq 'twelfth-iori-auto-confirmed'){
  Assert-FgoTwelfthIoriParty $Data.party;Assert-FgoEventMapIoriPartySame $held.confirm.Party $Data.party -AllowFormationChange
  if($Data.questId -ne 94162313 -or $Data.phase -ne 1 -or $Data.dialog -ne $held.confirm.Dialog -or -not $Data.party.Ready -or $Data.inputSent -ne 0 -or $Data.proof -cne 'owned-event-deck-generated-with-frontline-Iori-valid-cost-unchanged-resources-twice'){throw 'Twelfth Iori confirmation has no matching input'}
 }elseif($Name -cne 'twelfth-iori-auto-input-attempt'){throw 'Unknown twelfth Iori journal action'}
}

function Assert-FgoEventIoriPreparedOwner($Expected,$Quest,$Before,$Party,$Setup){
 if(Test-FgoTwelfthIoriScope $Expected $Quest){Assert-FgoTwelfthIoriPreparedOwner $Expected $Quest $Before $Party $Setup;return}
 Assert-FgoTenthIoriPreparedOwner $Expected $Quest $Before $Party $Setup
}
