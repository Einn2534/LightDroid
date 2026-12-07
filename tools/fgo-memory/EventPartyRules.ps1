function Initialize-FgoEventPartyRules($Settings){
 if(-not $Settings.Contains('partyRouting')){return}
 $r=$Settings.partyRouting
 $kingParty4=$Settings.raidTarget -ceq 'kinmega-nebaneba' -and $r.normal.partyNumber -eq 4
 if($r -isnot [Collections.IDictionary] -or $r.Count -ne 2 -or -not $r.Contains('normal') -or -not $r.Contains('restricted') -or ($Settings.waves -and -not $kingParty4) -or $Settings.repeatCards -or $Settings.openingSkills.Count -or $Settings.autoChargeAndBuffSkills){throw 'Party routing requires exclusive per-party battle rules'}
 foreach($role in @('normal','restricted')){$p=$r[$role];if($p -isnot [Collections.IDictionary] -or $p.Count -ne 3 -or ($p.partyNumber -isnot [int] -and $p.partyNumber -isnot [long]) -or $p.partyNumber -lt 1 -or $p.partyNumber -gt 10){throw 'Invalid routed party number'}}
 if(($r.normal.partyNumber -ne 2 -and -not $kingParty4) -or $r.restricted.partyNumber -ne 3){throw 'This routed policy requires normal party2 or scoped king party4 and restricted party3'}
 if($r.normal.npOrder -cne 'left-to-right' -or $r.normal.openingSkills -isnot [array] -or $r.normal.openingSkills.Count -gt 9 -or $r.restricted.autoFormation -isnot [bool] -or -not $r.restricted.autoFormation -or $r.restricted.skillUsage -cne 'many'){throw 'Unsupported routed battle behavior'}
 foreach($s in $r.normal.openingSkills){if($s -isnot [Collections.IDictionary] -or $s.Count -ne 2 -or ($s.servantId -isnot [int] -and $s.servantId -isnot [long]) -or $s.servantId -le 0 -or ($s.skill -isnot [int] -and $s.skill -isnot [long]) -or $s.skill -notin @(1,2,3)){throw 'Invalid routed opening skill'}}
}
function Get-FgoRoutedBattleSettings($Settings,$Quest,$Before,$Receipt,$ProcessIdentity){
 if(-not $Settings.partyRouting){return $Settings}
 if(-not $Receipt -or $Receipt.questId -ne $Quest.QuestId -or $Receipt.phase -ne ($Quest.Phase+1) -or $Receipt.owner -ne $Before.Owner -or $Receipt.processIdentity -cne $ProcessIdentity -or $Receipt.proof -cne 'same-owned-selected-party-and-unchanged-quest-resources-twice'){throw 'Battle has no verified routed party receipt'}
 $role=if($Receipt.restricted){'restricted'}else{'normal'};$rule=$Settings.partyRouting[$role]
 if($Receipt.partyNumber -ne $rule.partyNumber -or ($Receipt.restricted -and -not $Receipt.autoFormationVerified)){throw 'Routed party does not match its battle rule'}
 $copy=$Settings.Clone();$copy.skillSteps=@();$copy.routedRole=$role
 if($role -ceq 'normal'){$copy.autoChargeAndBuffSkills=$false;$copy.openingActorSkills=$rule.openingSkills;$copy.npOrder='left-to-right'}
 else{$copy.autoChargeAndBuffSkills=$true;$copy.autoSkillUsage='many';$copy.openingActorSkills=@();$copy.npOrder='display'}
 return $copy
}
function Resolve-FgoRoutedOpeningSkills($Settings,$Battle){
 $steps=@()
 foreach($requested in $Settings.openingActorSkills){
  $a=@($Battle.members|Where-Object {$_.servantId -eq $requested.servantId -and $_.position -cin @('left','center','right') -and $_.hp -gt 0})
  if($a.Count -ne 1){throw 'Routed opening servant is absent or ambiguous'}
  $skill=@($a[0].skills|Where-Object number -eq $requested.skill);if($skill.Count -ne 1){throw 'Routed opening skill is ambiguous'}
  $letter=@{left='L';center='C';right='R'}[$a[0].position]
  $steps+=@{token=($letter+'S'+$requested.skill);position=$a[0].position;number=$requested.skill;skillId=$skill[0].skillId;uniqueId=$a[0].uniqueId;target='';explicit=$true}
 }
 return ,$steps
}
function Assert-FgoRoutedPartyRule($Settings,$Source,$Quest,$Before){
 if(-not $Source -or $Source.QuestId -ne $Quest.QuestId -or $Source.Phase -ne ($Quest.Phase+1) -or $Source.Owner -ne $Before.Owner -or -not $Source.Ready){throw 'Routed party is not the ready owned quest'}
 $role=if($Source.Restricted){'restricted'}else{'normal'};$rule=$Settings.partyRouting[$role]
 if($Source.PartyNumber -ne $rule.partyNumber){throw 'Unsupported routed party selection: the required party is not selected; stopped before sortie'}
 if(-not $Source.Restricted){foreach($skill in $rule.openingSkills){if(@($Source.Members|Where-Object {$_.Position -lt 3 -and -not $_.Follower -and $_.ServantId -eq $skill.servantId}).Count -ne 1){throw 'Requested opening servant is absent or ambiguous in prepared frontline'}}}
 return $role
}
function Test-FgoRoutedAutoReceipt($Receipt,$Source,$Quest,$Before,[string]$ProcessIdentity){
 if(-not $Receipt -or $Receipt.proof -cne 'same-owned-generated-party3-and-requirement-twice' -or $Receipt.partyNumber -ne 3 -or $Receipt.processIdentity -cne $ProcessIdentity -or -not $Source.Restricted -or -not $Source.Ready){return $false}
 foreach($key in @('Root','Setup','Owner','DeckId','QuestId','Phase','Cost','MaxCost')){if($Receipt.party.$key -ne $Source.$key){return $false}}
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Receipt.before.$key -ne $Before.$key){return $false}}
 if($Source.QuestId -ne $Quest.QuestId -or $Source.Phase -ne ($Quest.Phase+1) -or $Source.Owner -ne $Before.Owner){return $false}
 $a=@($Receipt.party.Members|Select-Object Position,UserServantId,ServantId,Follower)|ConvertTo-Json -Compress
 $b=@($Source.Members|Select-Object Position,UserServantId,ServantId,Follower)|ConvertTo-Json -Compress
 return $a -ceq $b
}
function Assert-FgoRoutedPartyRuntime($Flow,$Settings,$Quest){
 if($Flow.target.versionCode -eq 505){return}
 if($Flow.target.versionCode -ne 506 -or $Quest.WarId -ne 9208 -or -not $Settings.partyRouting){throw 'Unsupported routed party runtime'}
 Assert-FgoPointMapRuntime $Flow $Settings
}
function Confirm-FgoRoutedParty($Flow,$Settings,$Quest,$Before,[scriptblock]$CheckLimit={},$AutoReceipt=$null){
 Assert-FgoRoutedPartyRuntime $Flow $Settings $Quest
 $inventory=$Flow.reader.ReadSilverApInventory();$last=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoFlowReadTarget $Flow
  $source=Read-FgoPointMapObservation {$Flow.reader.ReadEventPartyRoute505([int]$Quest.QuestId,[int]($Quest.Phase+1))} $CheckLimit
  $role=Assert-FgoRoutedPartyRule $Settings $source $Quest $Before
  $p=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) $CheckLimit
  foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount','Status')){if($p.$key -ne $Before.$key){throw 'Quest progressed during routed party verification'}}
  Assert-FgoSilverApInventorySame $inventory ($Flow.reader.ReadSilverApInventory())
  $serialized=$source|ConvertTo-Json -Depth 6 -Compress
  if($last -and $last -cne $serialized){throw 'Routed party changed between observations'};$last=$serialized
 }
 $process=Get-FgoEventStoryProcessIdentity $Flow.target
 $autoVerified=Test-FgoRoutedAutoReceipt $AutoReceipt $source $Quest $Before $process
 if($source.Restricted -and -not $autoVerified){throw 'Restricted party auto-formation has no verified routing receipt; stopped before sortie'}
 return @{questId=$Quest.QuestId;phase=($Quest.Phase+1);owner=$Before.Owner;processIdentity=$process;proof='same-owned-selected-party-and-unchanged-quest-resources-twice';partyNumber=$source.PartyNumber;restricted=$source.Restricted;autoFormationVerified=$autoVerified;source=$source;before=$Before;inventory=$inventory;at=[DateTimeOffset]::UtcNow.ToString('o')}
}
function Assert-FgoRoutedPreparationUnstarted($Flow,$Quest,$Before,$Inventory){
 Assert-FgoFlowReadTarget $Flow
 $p=$Flow.reader.ReadEventProgress([int]$Quest.QuestId)
 foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount','Status')){if($p.$key -ne $Before.$key){throw 'Quest progressed during party switch'}}
 if($Inventory.Owner -ne $Before.Owner){throw 'Party switch resource owner changed'}
 Assert-FgoSilverApInventorySame $Inventory ($Flow.reader.ReadSilverApInventory())
}
function Assert-FgoRoutedSwitchDestination($Pending,$After,$Quest,$Before,[string]$ProcessIdentity){
 if($Pending.kind -cne 'party-route-switch' -or $Pending.processIdentity -cne $ProcessIdentity -or $Pending.questId -ne $Quest.QuestId -or $Pending.phase -ne ($Quest.Phase+1) -or $Pending.source.Party.Owner -ne $Before.Owner -or $Pending.source.Direction -notin @(-1,1)){throw 'Foreign saved routed party switch; no retry'}
 foreach($key in @('Root','Setup','Restriction','Menu','Manager','Indicator','Owner','QuestId','Phase','Restricted')){if($Pending.source.Party.$key -cne $After.$key){throw 'Party switch changed its quest or owner'}}
 if($After.PartyNumber -eq $Pending.source.Party.PartyNumber){return $false}
 if($After.PartyNumber -ne ($Pending.source.Party.PartyNumber+$Pending.source.Direction)){throw 'Party switch reached an unexpected number; no retry'}
 return $true
}
function Complete-FgoRoutedPartySwitch($Flow,$Quest,$Before,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$stable=0;$last=$null
 do{
  & $CheckLimit
  Assert-FgoRoutedPreparationUnstarted $Flow $Quest $Before $Pending.inventory
  try{$source=Read-FgoPointMapObservation {$Flow.reader.ReadEventPartyRoute505([int]$Quest.QuestId,[int]($Quest.Phase+1))} $CheckLimit}catch{
   if([DateTimeOffset]::UtcNow -ge $until){throw};Start-Sleep -Milliseconds 250;continue
  }
  if(Assert-FgoRoutedSwitchDestination $Pending $source $Quest $Before (Get-FgoEventStoryProcessIdentity $Flow.target)){
   $json=$source|ConvertTo-Json -Depth 6 -Compress
   if($last -ceq $json){$stable++}else{$stable=1};$last=$json
   if($stable -ge 2){& $Record 'party-route-switch-confirmed' @{proof='same-owned-next-party-and-unchanged-quest-resources-twice';questId=$Quest.QuestId;phase=($Quest.Phase+1);processIdentity=$Pending.processIdentity;source=$source;inputSent=0};return}
  }else{$stable=0;$last=$null}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Party switch is unconfirmed; no retry'
}
function Invoke-FgoRoutedPartySwitch($Flow,$Quest,$Before,[int]$Direction,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview,$Settings){
 Assert-FgoRoutedPartyRuntime $Flow $Settings $Quest
 $a=Read-FgoPointMapObservation {$Flow.reader.ReadEventPartyRouteArrow505([int]$Quest.QuestId,[int]($Quest.Phase+1),$Direction)} $CheckLimit
 $pending=@{kind='party-route-switch';questId=$Quest.QuestId;phase=($Quest.Phase+1);source=$a;inventory=$Flow.reader.ReadSilverApInventory();processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target)}
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit
  Assert-FgoRoutedPreparationUnstarted $Flow $Quest $Before $pending.inventory
  $fresh=Read-FgoPointMapObservation {$Flow.reader.ReadEventPartyRouteArrow505([int]$Quest.QuestId,[int]($Quest.Phase+1),$Direction)} $CheckLimit
  Assert-FgoRoutedArrowSame $a $fresh
 }
 $ui=Read-FgoEventSnapshot $Flow $CheckLimit
 if($ui.SceneChanging -or $ui.SceneRoot -ne $a.Party.Root -or $ui.SceneState -cne 'WaitQuest'){throw 'Owned party arrow scene changed before input'}
 Assert-FgoWidgetUncovered $ui $fresh.Button
 $point=Get-FgoButtonTouchPoint $fresh.Button
 if($Preview){return @{source=$fresh;point=$point;inputSent=0}}
 Assert-FgoFlowInputTarget $Flow
 $final=Read-FgoPointMapObservation {$Flow.reader.ReadEventPartyRouteArrow505([int]$Quest.QuestId,[int]($Quest.Phase+1),$Direction)} $CheckLimit;Assert-FgoRoutedArrowSame $fresh $final
 Assert-FgoRoutedPreparationUnstarted $Flow $Quest $Before $pending.inventory
 & $CheckLimit;& $Record 'party-route-switch-attempt' $pending
 Send-FgoFlowTap $Flow $point.X $point.Y
 Complete-FgoRoutedPartySwitch $Flow $Quest $Before $pending $CheckLimit $Record
}
function Assert-FgoRoutedArrowSame($Before,$After){
 foreach($key in @('Direction','Control','ClickEvent','Transform','ChildTransform','Sprite')){if($Before.$key -cne $After.$key){throw 'Owned party arrow controller changed'}}
 if(($Before.Party|ConvertTo-Json -Depth 6 -Compress) -cne ($After.Party|ConvertTo-Json -Depth 6 -Compress)){throw 'Owned party model changed before switch'}
 foreach($key in @('Address','Panel','Type','Text','Width','Height')){if($Before.Button.$key -cne $After.Button.$key){throw 'Owned party arrow geometry owner changed'}}
 foreach($key in @('X','Y','Left','Top','Right','Bottom')){if([Math]::Abs($Before.Button.$key-$After.Button.$key) -gt 0.5){throw 'Owned party arrow collider moved'}}
}
function Assert-FgoRoutedPartyStart($Flow,$Settings,$Quest,$Before,$Receipt){
 $null=Get-FgoRoutedBattleSettings $Settings $Quest $Before $Receipt (Get-FgoEventStoryProcessIdentity $Flow.target)
 $source=$Flow.reader.ReadEventPartyRoute505([int]$Quest.QuestId,[int]($Quest.Phase+1));$null=Assert-FgoRoutedPartyRule $Settings $source $Quest $Before
 if(($source|ConvertTo-Json -Depth 6 -Compress) -cne ($Receipt.source|ConvertTo-Json -Depth 6 -Compress)){throw 'Routed party changed before sortie'}
 Assert-FgoSilverApInventorySame $Receipt.inventory ($Flow.reader.ReadSilverApInventory())
}
