# Point-event NPC preparation. Each input has a durable, non-replayed intent.
function Find-FgoPointNpcAutoDialog($Flow){
 $direct=$Flow.reader.ReadPointNpcAutoDialog505();if($direct){return $direct}
 $ui=$Flow.reader.Read()
 if(-not @($ui.Widgets|Where-Object {$_.Type -ceq 'UILabel' -and $_.CenterVisible -and $_.Text -ceq '自動編成の実行確認'}).Count){return $null}
 $class=$Flow.reader.ReadPointNpcAutoDialogClass505();$matches=@();$errors=@()
 foreach($address in [FgoRuntimeDiscovery]::SupportManagers($Flow.target.hostPid,$Flow.root,$class)){
  try{$candidate=$Flow.reader.ReadPointNpcAutoDialog505([ulong]$address)}catch{$errors+=,$_.Exception.GetBaseException().Message;continue}
  $matches+=,$candidate
 }
 if($matches.Count -ne 1){throw "Point NPC generated auto dialog is missing or ambiguous ($($matches.Count)): $($errors -join '; ')"}
 return $matches[0]
}
function Assert-FgoPointNpcScope($Flow,$Settings,$Quest,$Before){
 Assert-FgoPointMapRuntime $Flow $Settings
 if($Quest.QuestId -ne 94164003 -or $Quest.WarId -ne 9208 -or $Quest.Phase -ne 0 -or $Quest.PhaseCount -ne 1 -or $Quest.Type -ne 1 -or $Quest.AfterClear -ne 1 -or
  $Before.QuestId -ne 94164003 -or -not $Before.Owner -or $Before.Phase -ne 0 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 0 -or $Before.Status -ne 0){throw 'Unsupported point NPC preparation scope'}
}
function Assert-FgoPointNpcStartSource($Source,$Quest,$Before,$Setup,$Widget){
 if($Source.Kind -cne 'quest-start' -or -not $Source.Party.Ready -or $Source.Party.Owner -ne $Before.Owner -or $Source.Party.QuestId -ne $Quest.QuestId -or $Source.Party.Phase -ne ($Quest.Phase+1) -or $Source.Party.EventId -ne 80639 -or $Source.Party.Root -ne $Setup.Root -or $Source.Party.Setup -ne $Setup.Setup){throw 'Point NPC start lacks the same owned ready deck'}
 foreach($key in @('Address','Panel','Text','Type')){if($Source.Button.$key -cne $Widget.$key){throw 'Point NPC start widget differs from owned control'}}
 foreach($key in @('X','Y')){if([Math]::Abs($Source.Button.$key-$Widget.$key) -gt 0.5){throw 'Point NPC start widget moved'}}
 foreach($key in @('Callback','Control','ClickEvent')){if(-not $Source.$key){throw 'Point NPC start control has no owner'}}
}
function Assert-FgoPointNpcPartySame($Before,$After,[switch]$AllowFormationChange){
 if(-not $Before -or -not $After){throw 'Point NPC party source disappeared'}
 foreach($key in @('Root','Setup','EventSetup','BattleEventSetup','Restriction','Menu','Manager','Owner','DeckId','FixedRule','NpcRule','CountRule','QuestId','Phase','EventId','MaxCost')){if($Before.$key -cne $After.$key){throw "Point NPC party owner changed: $key"}}
 if(-not $AllowFormationChange){
  foreach($key in @('Party','Cost','Ready')){if($Before.$key -cne $After.$key){throw 'Point NPC party model changed'}}
  $fields=@('Row','Entity','Follower','Base','UserServantId','NpcMasterId','Leader','NpcUser','Position','ServantId','IsFollower','IsFixNpc','Recognized')
  $a=@($Before.Members|Select-Object $fields)|ConvertTo-Json -Compress;$b=@($After.Members|Select-Object $fields)|ConvertTo-Json -Compress
  if($a -cne $b){throw 'Point NPC party members changed'}
 }
}
function Assert-FgoPointNpcControlSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Point NPC control disappeared'}
 Assert-FgoPointNpcPartySame $Before.Party $After.Party
 foreach($key in @('Dialog','Callback','Control','ClickEvent','MessageLabel','MenuCallback','Title','Message','Kind','Generated','Details')){if($Before.$key -cne $After.$key){throw "Point NPC control owner changed: $key"}}
 foreach($key in @('Address','Panel','Text','Type','PanelDepth')){if($Before.Button.$key -cne $After.Button.$key){throw 'Point NPC button changed'}}
 foreach($key in @('X','Y','Left','Top','Right','Bottom')){if([Math]::Abs($Before.Button.$key-$After.Button.$key) -gt 0.5){throw 'Point NPC button moved'}}
}
function Assert-FgoPointNpcUnstarted($Flow,$Before,$Inventory,[scriptblock]$CheckLimit={}){
 $progress=Read-FgoEventProgress $Flow 94164003 $CheckLimit
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($progress.$key -ne $Before.$key){throw 'Point NPC quest progressed during preparation'}}
 $now=$Flow.reader.ReadSilverApInventory()
 if($now.Owner -ne $Before.Owner -or $now.Owner -ne $Inventory.Owner){throw 'Point NPC resource owner changed'}
 foreach($key in @('Silver','Gold','Bronze','BlueBronze','Stone')){if($now.$key -lt $Inventory.$key){throw 'Protected resource decreased during point NPC preparation'}}
 foreach($key in @('MaxAp','CarryAp','RecoverAt')){if($now.$key -ne $Inventory.$key){throw 'AP changed during point NPC preparation'}}
}
function Assert-FgoPointNpcIntent($Flow,$Settings,$Quest,$Before,$Saved){
 Assert-FgoPointNpcScope $Flow $Settings $Quest $Before
 if($Saved.kind -cnotin @('notice-close','auto-open','auto-execute','proposal-accept') -or $Saved.source.Kind -cne $Saved.kind -or $Saved.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Flow.target) -or
  $Saved.source.Party.QuestId -ne 94164003 -or $Saved.source.Party.Phase -ne 1 -or $Saved.source.Party.EventId -ne 80639 -or $Saved.source.Party.Owner -ne $Before.Owner -or
  -not $Saved.source.Button.Address -or -not $Saved.source.Button.Panel){throw 'Saved point NPC preparation belongs to another input or process; no retry'}
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Saved.before.$key -ne $Before.$key){throw 'Saved point NPC baseline changed'}}
 if($Saved.kind -ceq 'auto-execute'){
  foreach($key in @('Dialog','Callback','MenuCallback','Control','ClickEvent')){if(-not $Saved.source.$key){throw 'Saved point NPC auto source is incomplete'}}
  if($Saved.source.Button.Text -cne '自動編成する' -or $Saved.source.Title -cnotin @('自動編成','自動編成の実行確認') -or $Saved.source.Details -cne "サーヴァント 概念礼装`n★5 ★4 ★3 ★2 ★1`n6騎`n主要な敵に有利に編成"){throw 'Saved point NPC auto settings changed'}
 }
}
function Complete-FgoPointNpcPending {
 param($Flow,$Settings,$Quest,$Before,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,60)][int]$Seconds=30)
 Assert-FgoPointNpcIntent $Flow $Settings $Quest $Before $Saved
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$last=$null;$stable=0
 do{
  & $CheckLimit;Assert-FgoPointNpcScope $Flow $Settings $Quest $Before
  try{
   $ready=$false;$party=$null;$key=$null
   if($Saved.kind -ceq 'notice-close'){
    $ready=$Flow.reader.ReadPointNpcNoticeClosed505([ulong]$Saved.source.Party.Root,[ulong]$Saved.source.Party.Setup,[ulong]$Saved.source.Dialog)
    if($ready){$party=$Flow.reader.ReadPointNpcParty505();$key="$($party.Root)/$($Saved.source.Dialog)/closed"}
    else{
     $nextNotice=$Flow.reader.ReadPointNpcNotice505()
     if($nextNotice -and $Saved.source.Message -ceq "所持している松永久秀を`nスターティングメンバーに設定してください。" -and $nextNotice.Message -ceq "沖田総司〔オルタ〕(セイバー)を`nスターティングメンバーに設定してください。"){
      # The dialog rebinds its continuation for the next requirement. The
      # native reader validates that replacement callback's root ownership.
      foreach($field in @('Dialog','Control','ClickEvent','MessageLabel','Title','Kind')){if($Saved.source.$field -cne $nextNotice.$field){throw 'Point NPC sequential notice owner changed'}}
      $ready=$true;$party=$nextNotice.Party;$key="$($party.Root)/$($nextNotice.Dialog)/next-required-servant"
     }
    }
   }elseif($Saved.kind -ceq 'auto-open'){
    $dialog=Find-FgoPointNpcAutoDialog $Flow;$ready=[bool]$dialog
    if($ready){$party=$dialog.Party;$key="$($party.Root)/$($dialog.Dialog)/$($dialog.Control)/$($dialog.Callback)"}
   }elseif($Saved.kind -ceq 'auto-execute'){
    $scene=$Flow.reader.ReadScene()
    if(-not $scene.SceneChanging -and $scene.Scene -ceq 'PartyOrganizationRootComponent' -and $scene.SceneRoot -eq $Saved.source.Party.Root -and $scene.SceneState -ceq 'WaitOrganizationSwap'){
     $party=$Flow.reader.ReadPointNpcParty505();$formation=$Flow.reader.ReadEventFormation()
     if($formation.Root -ne $party.Root -or $formation.Setup -ne $party.Setup -or $formation.QuestId -ne 94164003 -or $formation.Phase -ne 1){throw 'Point NPC auto proposal belongs to another quest'}
     $ready=$Flow.reader.ReadPointNpcAutoDialogClosed505([ulong]$party.Root,[ulong]$party.Setup,[ulong]$Saved.source.Dialog)
     if($ready){$key="$($party.Root)/$($party.Party)/proposal/"+(@($party.Members)|ConvertTo-Json -Depth 4 -Compress)}
    }
   }elseif($Saved.kind -ceq 'proposal-accept'){
    $scene=$Flow.reader.ReadScene()
    if(-not $scene.SceneChanging -and $scene.Scene -ceq 'PartyOrganizationRootComponent' -and $scene.SceneRoot -eq $Saved.source.Party.Root -and $scene.SceneState -ceq 'WaitQuest'){
     $party=$Flow.reader.ReadPointNpcParty505();$ready=[bool]$party.Ready
     if($ready){
      $fields=@('Position','Entity','Follower','Base','UserServantId','NpcMasterId','Leader','NpcUser','ServantId','IsFollower','IsFixNpc','Recognized')
      $a=@($Saved.source.Party.Members|Select-Object $fields)|ConvertTo-Json -Compress;$b=@($party.Members|Select-Object $fields)|ConvertTo-Json -Compress
      if($a -cne $b -or $Saved.source.Party.Cost -ne $party.Cost){throw 'Accepted point NPC deck differs from verified proposal'}
      $key="$($party.Root)/$($party.Party)/accepted/$b"
     }
    }
   }
   if($ready){Assert-FgoPointNpcPartySame $Saved.source.Party $party -AllowFormationChange:($Saved.kind -cin @('auto-execute','proposal-accept'));Assert-FgoPointNpcUnstarted $Flow $Before $Saved.inventory $CheckLimit}
  }catch{
   if($_.Exception.GetBaseException().Message -cnotin @('Scene is changing','Event party scene is changing','Flow state changed during read','Flow changed before snapshot validation','Pointer outside supported user address space')){throw}
   $ready=$false
  }
  if($ready -and $key -ceq $last){$stable++}elseif($ready){$stable=1}else{$stable=0};$last=if($ready){$key}else{$null}
  if($stable -ge 2){& $Record 'point-npc-party-input-confirmed' @{kind=$Saved.kind;questId=94164003;phase=0;proof='same-owned-point-npc-destination-and-unchanged-progress-resources-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Point NPC preparation destination is unconfirmed; no retry'
}
function Invoke-FgoPointNpcPreparation {
 param($Flow,$Settings,$Quest,$Before,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record)
 Assert-FgoPointNpcScope $Flow $Settings $Quest $Before
 if($Saved){Complete-FgoPointNpcPending $Flow $Settings $Quest $Before $Saved $CheckLimit $Record;return $true}
 $party=$Flow.reader.ReadPointNpcParty505();if($party.Owner -ne $Before.Owner){throw 'Point NPC prepared user changed'}
 $source=$null
 if($Flow.reader.ReadScene().SceneState -ceq 'WaitOrganizationSwap'){$source=$Flow.reader.ReadPointNpcFormation505()}
 elseif($party.Ready){return $false}
 else{$source=$Flow.reader.ReadPointNpcNotice505()}
 if(-not $source){
  $dialog=Find-FgoPointNpcAutoDialog $Flow
  if($dialog){$source=$dialog}else{$source=$Flow.reader.ReadPointNpcAutoEntry505()}
 }
 $inventory=$Flow.reader.ReadSilverApInventory();Assert-FgoPointNpcUnstarted $Flow $Before $inventory $CheckLimit
 $intent=@{kind=$source.Kind;source=$source;before=$Before;inventory=$inventory;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target)}
 Assert-FgoPointNpcIntent $Flow $Settings $Quest $Before $intent
 $npcFlow=$Flow;$npcSettings=$Settings;$npcQuest=$Quest;$npcBefore=$Before;$npcSource=$source;$npcInventory=$inventory;$npcIntent=$intent;$npcLimit=$CheckLimit;$npcRecord=$Record
 $null=Invoke-FgoMemoryButton $Flow $source.Button.Text -Type $source.Button.Type -RequiredText $source.Title -OwnedAddress $source.Button.Address -OwnedPanel $source.Button.Panel -SnapshotValidator {
  param($ui)& $npcLimit;Assert-FgoPointNpcScope $npcFlow $npcSettings $npcQuest $npcBefore
  $npcFresh=switch -Exact ($npcSource.Kind){'notice-close'{$npcFlow.reader.ReadPointNpcNotice505()};'auto-execute'{$npcFlow.reader.ReadPointNpcAutoDialog505([ulong]$npcSource.Dialog)};'proposal-accept'{$npcFlow.reader.ReadPointNpcFormation505()};default{$npcFlow.reader.ReadPointNpcAutoEntry505()}}
  Assert-FgoPointNpcControlSame $npcSource $npcFresh;Assert-FgoPointNpcUnstarted $npcFlow $npcBefore $npcInventory $npcLimit
  $npcExpectedState=if($npcSource.Kind -ceq 'proposal-accept'){'WaitOrganizationSwap'}else{'WaitQuest'}
  return -not $ui.SceneChanging -and $ui.SceneRoot -eq $npcFresh.Party.Root -and $ui.Scene -ceq 'PartyOrganizationRootComponent' -and $ui.SceneState -ceq $npcExpectedState
 } -BeforeSend {& $npcLimit;& $npcRecord 'point-npc-party-input-attempt' $npcIntent}
 Complete-FgoPointNpcPending $Flow $Settings $Quest $Before $intent $CheckLimit $Record
 return $true
}
