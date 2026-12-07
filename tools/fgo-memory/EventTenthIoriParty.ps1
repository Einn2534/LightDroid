# The tenth act uses an event-only deck and a generated confirmation dialog.
. (Join-Path $PSScriptRoot 'EventTwelfthIoriParty.ps1')
function Test-FgoTenthIoriScope($Expected,$Quest){
 return $Expected.warId -eq 9206 -and $Expected.eventId -eq 80632 -and $Quest.WarId -eq 9206 -and $Quest.QuestId -eq 94162310 -and $Quest.Phase -eq 3 -and $Quest.PhaseCount -eq 5 -and $Quest.Type -eq 1 -and $Quest.AfterClear -eq 1
}
function Read-FgoEventIoriPartyGate($Flow,$Expected,$Quest){
 if(Test-FgoTenthIoriScope $Expected $Quest){return $Flow.reader.ReadTenthIoriParty()}
 if(Test-FgoTwelfthIoriScope $Expected $Quest){return $Flow.reader.ReadTwelfthIoriParty()}
 return $Flow.reader.ReadEventMapIoriParty([int]$Quest.QuestId,[int]($Quest.Phase+1),[int]$Expected.eventId)
}
function Assert-FgoTenthIoriPreparedOwner($Expected,$Quest,$Before,$Party,$Setup){
 if(-not (Test-FgoTenthIoriScope $Expected $Quest)){return}
 Assert-FgoTenthIoriBaseline $Before;Assert-FgoTenthIoriParty $Party
 if(-not $Party.Ready -or $Party.Owner -ne $Before.Owner -or $Party.Root -ne $Setup.Root -or $Party.Setup -ne $Setup.Setup -or $Setup.QuestId -ne 94162310 -or $Setup.Phase -ne 4){throw 'Tenth Iori prepared party does not match the saved owner and current setup'}
}
function Assert-FgoTenthIoriBaseline($Before){
 if($Before.QuestId -ne 94162310 -or -not $Before.Owner -or -not $Before.Entity -or $Before.Phase -ne 3 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 3 -or $Before.Status -ne 0){throw 'Tenth Iori has no unchanged third-section baseline'}
}
function Assert-FgoTenthIoriParty($Party){
 if($Party.QuestId -ne 94162310 -or $Party.Phase -ne 4 -or $Party.EventId -ne 80632 -or $Party.MenuKind -ne 7 -or $Party.DeckId -ne 80632 -or -not $Party.Owner -or $Party.Cost -lt 0 -or $Party.MaxCost -lt 1 -or $Party.MaxCost -gt 500 -or @($Party.Members).Count -ne 6){throw 'Invalid tenth Iori event party'}
 foreach($key in @('Root','Setup','Restriction','Rule','Party')){if(-not $Party.$key){throw 'Incomplete tenth Iori event party'}}
 $followers=@($Party.Members|Where-Object Follower);$iori=@($Party.Members|Where-Object {$_.Position -lt 3 -and -not $_.Follower -and $_.Entity -and $_.UserServantId -and $_.ServantId -eq 106000})
 if($followers.Count -ne 1 -or [bool]$Party.Ready -ne ($Party.Cost -le $Party.MaxCost -and $iori.Count -gt 0)){throw 'Tenth Iori readiness disagrees with owned frontline or cost'}
}
function Read-FgoTenthIoriContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={}){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;Assert-FgoTenthIoriBaseline $Before
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632){throw 'Tenth Iori event changed'}
 Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9206,80632)) $Expected
 $p=$Flow.reader.ReadEventProgress(94162310);Assert-FgoTenthIoriBaseline $p
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.$key -ne $p.$key){throw 'Tenth Iori progress changed'}}
 $inventory=$Flow.reader.ReadSilverApInventory();if($inventory.Owner -ne $Before.Owner){throw 'Tenth Iori protected inventory owner changed'}
 return @{progress=$p;inventory=$inventory}
}
function Assert-FgoTenthIoriContextSame($Before,$After){
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.progress.$key -ne $After.progress.$key){throw 'Tenth Iori progress changed'}}
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone','MaxAp','CarryAp','RecoverAt')){if($Before.inventory.$key -ne $After.inventory.$key){throw 'Tenth Iori protected resources changed'}}
}
function Assert-FgoTenthIoriConfirmSame($Before,$After){
 Assert-FgoTenthIoriParty $Before.Party;Assert-FgoTenthIoriParty $After.Party
 Assert-FgoEventMapIoriPartySame $Before.Party $After.Party
 foreach($key in @('Menu','Dialog','Control','ClickEvent','CloseCallback','MenuCallback','Title','Message')){if($Before.$key -cne $After.$key){throw 'Tenth Iori generated dialog changed'}}
 foreach($key in @('Address','Panel','Text','Type','X','Y','Left','Right','Top','Bottom')){if($Before.Button.$key -cne $After.Button.$key){throw 'Tenth Iori execute control changed'}}
}
function Assert-FgoTenthIoriIntent($Saved){
 Assert-FgoTenthIoriBaseline $Saved.before;Assert-FgoTenthIoriParty $Saved.confirm.Party
 if($Saved.kind -cne 'tenth-iori-auto' -or $Saved.confirm.Party.Ready -or $Saved.confirm.Party.Owner -ne $Saved.before.Owner -or $Saved.confirm.Title -cne '自動編成の実行確認' -or $Saved.confirm.Button.Text -cne '自動編成する'){throw 'Invalid tenth Iori auto intent'}
 foreach($key in @('Menu','Dialog','Control','ClickEvent','CloseCallback','MenuCallback')){if(-not $Saved.confirm.$key){throw 'Incomplete tenth Iori generated dialog'}}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if(-not $Saved.target.$key){throw 'Incomplete tenth Iori session'}}
 if($Saved.target.versionCode -ne 503 -or $Saved.context.inventory.Owner -ne $Saved.before.Owner){throw 'Invalid tenth Iori saved owner'}
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Saved.context.progress.$key -ne $Saved.before.$key){throw 'Tenth Iori intent baseline mismatch'}}
}
function Find-FgoTenthIoriAutoConfirm($Flow){
 $class=$Flow.reader.ReadTenthIoriAutoDialogClass();$matches=@()
 foreach($address in [FgoRuntimeDiscovery]::SupportManagers($Flow.target.hostPid,$Flow.root,$class)){
  try{$null=$Flow.reader.ReadScene();$candidate=$Flow.reader.ReadTenthIoriAutoConfirm($address)}catch{continue}
  $matches+=,$candidate
 }
 if($matches.Count -ne 1){throw "Tenth Iori generated dialog is missing or ambiguous ($($matches.Count))"}
 return $matches[0]
}
function Complete-FgoTenthIoriAuto($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 Assert-FgoTenthIoriIntent $Saved
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Tenth Iori input belongs to another session; no retry'}}
 $source=$Saved.confirm.Party;$until=[DateTimeOffset]::UtcNow.AddSeconds(45);$previous=$null;$stable=0
 do{
  $current=Read-FgoTenthIoriContext $Flow $Expected $Saved.before $CheckLimit;Assert-FgoTenthIoriContextSame $Saved.context $current
  $scene=$Flow.reader.ReadScene()
  if(-not $scene.SceneChanging -and $scene.Scene -ceq 'PartyOrganizationRootComponent' -and $scene.SceneState -ceq 'WaitOrganizationSwap' -and $scene.SceneRoot -eq $source.Root){
   $formation=$Flow.reader.ReadEventFormation();$party=$Flow.reader.ReadTenthIoriParty();Assert-FgoTenthIoriParty $party
   Assert-FgoEventMapIoriPartySame $source $party -AllowFormationChange
   if($formation.Root -ne $source.Root -or $formation.Setup -ne $source.Setup -or $formation.QuestId -ne 94162310 -or $formation.Phase -ne 4 -or -not $party.Ready){throw 'Tenth Iori generated formation is foreign or unready'}
   if(-not $Flow.reader.ReadTenthIoriAutoDialogClosed([ulong]$source.Root,[ulong]$source.Setup,[ulong]$Saved.confirm.Dialog)){throw 'Tenth Iori generated dialog is still open'}
   if($previous){Assert-FgoEventMapIoriPartySame $previous $party};$previous=$party;$stable++
   if($stable -ge 2){& $Record 'tenth-iori-auto-confirmed' @{questId=94162310;phase=4;party=$party;dialog=$Saved.confirm.Dialog;proof='owned-event-deck-generated-with-frontline-Iori-valid-cost-unchanged-resources-twice';inputSent=0};return}
  }else{$previous=$null;$stable=0}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Tenth Iori automatic formation is unconfirmed; no retry'
}
function Invoke-FgoTenthIoriAuto($Flow,$Expected,$Quest,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if(-not (Test-FgoTenthIoriScope $Expected $Quest)){throw 'Tenth Iori auto has another quest scope'}
 $context=Read-FgoTenthIoriContext $Flow $Expected $Before $CheckLimit;$confirm=Find-FgoTenthIoriAutoConfirm $Flow
 $current=Read-FgoTenthIoriContext $Flow $Expected $Before $CheckLimit;Assert-FgoTenthIoriContextSame $context $current
 $fresh=$Flow.reader.ReadTenthIoriAutoConfirm([ulong]$confirm.Dialog);Assert-FgoTenthIoriConfirmSame $confirm $fresh
 if($fresh.Party.Owner -ne $Before.Owner){throw 'Tenth Iori auto belongs to another owner'}
 $ui=$Flow.reader.Read()
 if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'PartyOrganizationRootComponent' -or $ui.SceneState -cne 'WaitQuest' -or $ui.SceneRoot -ne $fresh.Party.Root){throw 'Tenth Iori auto scene changed'}
 $button=Get-FgoMemoryButton $ui '自動編成する' -RequiredText '自動編成の実行確認'
 foreach($key in @('Address','Panel','Type','Text','X','Y','Left','Right','Top','Bottom')){if($button.$key -cne $fresh.Button.$key){throw 'Tenth Iori final execute control changed'}}
 Assert-FgoWidgetUncovered $ui $button;Assert-FgoFlowInputTarget $Flow;$point=Get-FgoButtonTouchPoint $button
 $target=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$key]=$Flow.target.$key}
 $saved=@{kind='tenth-iori-auto';before=$Before;context=$current;confirm=$fresh;target=$target};Assert-FgoTenthIoriIntent $saved
 if($Preview){return @{saved=$saved;point=$point;inputSent=0}}
 & $CheckLimit;& $Record 'tenth-iori-auto-input-attempt' $saved;Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoTenthIoriAuto $Flow $Expected $saved $CheckLimit $Record
}
function Assert-FgoTenthIoriJournal($State,$Settings,[string]$Name,$Data){
 if($Settings.navigationType -cne 'map' -or -not (Test-FgoTenthIoriScope $Settings.expectedEvent $State.activeQuest) -or $State.activeQuestKind -cne 'main' -or $State.pending -or $State.battleCompleted -or $State.battleEnded){throw 'Tenth Iori auto has no unique prepared quest'}
 $held=if($Name -ceq 'tenth-iori-auto-input-attempt'){$Data}else{$State.tenthIoriAutoPending};Assert-FgoTenthIoriIntent $held
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($held.before.$key -ne $State.before.$key){throw 'Tenth Iori journal baseline changed'}}
 $allowed=if($Name -ceq 'tenth-iori-auto-confirmed'){'tenthIoriAutoPending'}else{''}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $key -cne $allowed -and $null -ne $State[$key]){throw 'Another pending action prevents tenth Iori auto'}}
 if($Name -ceq 'tenth-iori-auto-confirmed'){
  Assert-FgoTenthIoriParty $Data.party;Assert-FgoEventMapIoriPartySame $held.confirm.Party $Data.party -AllowFormationChange
  if($Data.questId -ne 94162310 -or $Data.phase -ne 4 -or $Data.dialog -ne $held.confirm.Dialog -or -not $Data.party.Ready -or $Data.inputSent -ne 0 -or $Data.proof -cne 'owned-event-deck-generated-with-frontline-Iori-valid-cost-unchanged-resources-twice'){throw 'Tenth Iori confirmation has no matching input'}
 }elseif($Name -cne 'tenth-iori-auto-input-attempt'){throw 'Unknown tenth Iori journal action'}
}
