#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent;$repo=Split-Path (Split-Path $lib -Parent) -Parent
. (Join-Path $lib 'EventPolicy.ps1');. (Join-Path $lib 'EventAutoSkills.ps1')
$script:checks=0
function Check($x,$why){if(-not $x){throw "FAIL: $why"};$script:checks++}
function Reject([scriptblock]$b){try{& $b}catch{$script:checks++;return};throw 'Expected rejection'}
function Clone($v){$v|ConvertTo-Json -Depth 12|ConvertFrom-Json -AsHashtable}
$s=Read-FgoEventConfig (Join-Path $repo 'presets/fgo-event/punipuni-wars.json');Check ($s.partyRouting.normal.partyNumber -eq 2 -and $s.partyRouting.restricted.partyNumber -eq 3) 'actual requested party numbers'
foreach($change in @({param($x)$x.partyRouting.normal.partyNumber=0},{param($x)$x.partyRouting.restricted.autoFormation=$false},{param($x)$x.autoChargeAndBuffSkills=$true},{param($x)$x.openingSkills=@('LS1')},{param($x)$x.partyRouting.normal.npOrder='random'},{param($x)$x.partyRouting.normal.openingSkills[0].servantId=0})){$bad=Clone $s;& $change $bad;Reject {Initialize-FgoEventPartyRules $bad}}
foreach($change in @({param($x)$x.partyRouting.normal.partyNumber=1},{param($x)$x.partyRouting.restricted.partyNumber=4})){$bad=Clone $s;& $change $bad;Reject {Initialize-FgoEventPartyRules $bad}}
$q=@{QuestId=94164105;Phase=0};$before=@{Owner=42};$receipt=@{questId=94164105;phase=1;owner=42;processIdentity='p';restricted=$false;partyNumber=2;proof='same-owned-selected-party-and-unchanged-quest-resources-twice'}
$normal=Get-FgoRoutedBattleSettings $s $q $before $receipt 'p';Check (-not $normal.autoChargeAndBuffSkills -and $normal.npOrder -ceq 'left-to-right' -and $normal.openingActorSkills.Count -eq 2) 'normal party exact skill and NP policy'
$restricted=Clone $receipt;$restricted.restricted=$true;$restricted.partyNumber=3;$restricted.autoFormationVerified=$true;$auto=Get-FgoRoutedBattleSettings $s $q $before $restricted 'p';Check ($auto.autoChargeAndBuffSkills -and $auto.autoSkillUsage -ceq 'many' -and -not $auto.openingActorSkills.Count) 'restricted party broad skill use without fixed actions'
foreach($change in @({param($x)$x.partyNumber=1},{param($x)$x.owner=43},{param($x)$x.questId++},{param($x)$x.phase++},{param($x)$x.processIdentity='old'},{param($x)$x.autoFormationVerified=$false})){$bad=Clone $restricted;& $change $bad;Reject {Get-FgoRoutedBattleSettings $s $q $before $bad 'p'}}
$b=@{members=@(@{position='right';servantId=2300500;uniqueId=3;hp=100;skills=@(@{number=2;skillId=1002})},@{position='left';servantId=4000100;uniqueId=1;hp=100;skills=@(@{number=2;skillId=2002})})}
$steps=Resolve-FgoRoutedOpeningSkills $normal $b;Check (($steps.token -join ',') -ceq 'RS2,LS2' -and @($steps|Where-Object {-not $_.explicit}).Count -eq 0) 'Arcueid then Olga independent of position'
$bad=Clone $b;$bad.members[1].servantId=1;Reject {Resolve-FgoRoutedOpeningSkills $normal $bad}
$source=@{QuestId=94164105;Phase=1;Owner=42;Ready=$true;PartyNumber=2;Restricted=$false;Members=@(@{Position=1;ServantId=2300500;Follower=$false},@{Position=2;ServantId=4000100;Follower=$false})}
Check ((Assert-FgoRoutedPartyRule $s $source $q $before) -ceq 'normal') 'ready owned party2 with requested frontline'
foreach($change in @({param($x)$x.PartyNumber=3},{param($x)$x.Owner=43},{param($x)$x.Ready=$false},{param($x)$x.Members[1].Position=4},{param($x)$x.Members[0].Follower=$true},{param($x)$x.Restricted=$true})){$bad=Clone $source;& $change $bad;Reject {Assert-FgoRoutedPartyRule $s $bad $q $before}}
$src=Clone $source;foreach($k in @('Root','Setup','Restriction','Menu','Manager','Indicator','DeckId')){$src[$k]=100};$src.Cost=100;$src.MaxCost=117
$pending=@{kind='party-route-switch';questId=94164105;phase=1;processIdentity='p';source=@{Party=$src;Direction=1}}
$after=Clone $src;$after.PartyNumber=3
Check (Assert-FgoRoutedSwitchDestination $pending $after $q $before 'p') 'verified adjacent destination'
Check (-not (Assert-FgoRoutedSwitchDestination $pending $src $q $before 'p')) 'unchanged selection never confirms input'
foreach($change in @({param($x)$x.PartyNumber=4},{param($x)$x.Owner++},{param($x)$x.Root++},{param($x)$x.Restricted=$true})){$bad=Clone $after;& $change $bad;Reject {Assert-FgoRoutedSwitchDestination $pending $bad $q $before 'p'}}
Reject {Assert-FgoRoutedSwitchDestination $pending $after $q $before 'old-process'}
$after.Restricted=$true;$autoProof=@{proof='same-owned-generated-party3-and-requirement-twice';partyNumber=3;party=(Clone $after);before=(Clone $before);processIdentity='p'}
Check (Test-FgoRoutedAutoReceipt $autoProof $after $q $before 'p') 'generated party3 matches prepared selected deck'
foreach($change in @({param($x)$x.party.DeckId++},{param($x)$x.party.Cost++},{param($x)$x.party.Members[0].ServantId++},{param($x)$x.before.Owner++},{param($x)$x.partyNumber=2},{param($x)$x.processIdentity='old'})){$bad=Clone $autoProof;& $change $bad;Check (-not (Test-FgoRoutedAutoReceipt $bad $after $q $before 'p')) 'reject stale or different auto formation'}
$hand=@{cardsStatus='matched';battlePhase='Tactical_Command';cardSelectionLimit=3;selectedCards=@();cards=@()}
foreach($item in @(@('np-right','right',0),@('np-center','center',1),@('np-left','left',2))){$hand.cards+=@{key=$item[0];kind='np';type='Buster';ownerPosition=$item[1];index=$item[2];canSelect=$true;selected=$false}}
foreach($i in 1..5){$hand.cards+=@{key=[string]$i;kind='normal';type='Buster';ownerPosition='left';index=(10+$i);canSelect=$true;selected=$false;canSelectInactiveNormal=$true}}
Check ((Get-FgoEventCardOrder $hand @('NP','Buster','Arts','Quick') -NpOrder 'left-to-right')[0] -ceq 'np-left') 'NP order follows frontline rather than display index'
$hand.cards[2].canSelect=$false;Check ((Get-FgoEventCardOrder $hand @('NP','Buster','Arts','Quick') -NpOrder 'left-to-right')[0] -ceq 'np-center') 'unavailable left NP skipped'
$hand.cards[1].canSelect=$false;$keys=Get-FgoEventCardOrder $hand @('NP','Buster','Arts','Quick') -NpOrder 'left-to-right';Check ($keys[0] -ceq 'np-right' -and @($keys|Where-Object {$_ -clike 'np-*'}).Count -eq 1) 'one NP per turn'
$battle=@{battlePhase='Faze_Tactical';turn=1;wave=0;members=@(@{position='left';uniqueId=1;hp=100;npPercent=0;slot=0;skills=@(@{number=1;skillId=1;canExecute=$true;cooldown=0;sealedTurns=0})})};$used=[Collections.Generic.HashSet[string]]::new();$effects=@{1=@{id=1;functions=@(@{funcType='gainHp';target='self';buffs=@()})}}
Check ($null -eq (Get-FgoEventAutomaticSkillPlan $battle $used $effects)) 'legacy planner unchanged for utility-only skills'
Check ((Get-FgoEventAutomaticSkillPlan $battle $used $effects 'many').token -ceq 'LS1') 'many planner includes healing'
$effects[1].functions=@(@{funcType='addState';target='self';buffs=@(@{type='upDef'})});Check ((Get-FgoEventAutomaticSkillPlan $battle $used $effects 'many').token -ceq 'LS1') 'many planner includes defense'
$effects[1].functions=@(@{funcType='instantDeath';target='self';buffs=@()});Check ($null -eq (Get-FgoEventAutomaticSkillPlan $battle $used $effects 'many')) 'unknown/destructive effect not guessed'
function Assert-FgoPointMapRuntime($flow,$settings){if($settings.expectedEvent.eventId -ne 80639){throw 'Foreign event'}}
Assert-FgoRoutedPartyRuntime @{target=@{versionCode=505}} $null $null
Check $true 'legacy party routing is still available on 505'
Assert-FgoRoutedPartyRuntime @{target=@{versionCode=506}} $s @{WarId=9208}
Check $true '506 routing requires the supported point event'
Reject {Assert-FgoRoutedPartyRuntime @{target=@{versionCode=507}} $s @{WarId=9208}}
Reject {Assert-FgoRoutedPartyRuntime @{target=@{versionCode=506}} $s @{WarId=9207}}
Reject {Assert-FgoRoutedPartyRuntime @{target=@{versionCode=506}} $null @{WarId=9208}}
$foreign=Clone $s;$foreign.expectedEvent.eventId=80632
Reject {Assert-FgoRoutedPartyRuntime @{target=@{versionCode=506}} $foreign @{WarId=9208}}
"PASS: $script:checks party-rule checks; no game inputs"
