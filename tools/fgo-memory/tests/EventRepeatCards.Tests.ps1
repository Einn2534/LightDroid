#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent;$repo=Split-Path (Split-Path $lib -Parent) -Parent
. (Join-Path $lib 'EventPolicy.ps1')
$script:checks=0
function Check($x,$why){if(-not $x){throw "FAIL: $why"};$script:checks++}
function Reject([scriptblock]$b){try{& $b}catch{$script:checks++;return};throw 'Expected rejection'}
function Clone($v){$v|ConvertTo-Json -Depth 12|ConvertFrom-Json -AsHashtable}
$settings=Read-FgoEventConfig (Join-Path $PSScriptRoot 'fixtures/olga-bb-bab.json')
Check (($settings.skillSteps.token -join ',') -ceq 'LS2,LS3,LS1,CS3') 'exact requested opening order'
Check (@($settings.skillSteps|Where-Object {-not $_.explicit}).Count -eq 0 -and -not $settings.autoChargeAndBuffSkills) 'no automatic skill additions or NP charge skipping'
Check (($settings.repeatCards -join ',') -ceq 'LBuster,LArts,LBuster') 'exact requested card recipe'
foreach($change in @({param($s)$s.autoChargeAndBuffSkills=$true},{param($s)$s.waves=@(@{wave=1})},{param($s)$s.repeatCards=@('LBuster','LArts')},{param($s)$s.repeatCards=@('LBuster','LNP','LBuster')},{param($s)$s.expectedActors=@{left=0}},{param($s)$s.expectedActors=@{left=4000100}},{param($s)$s.repeatCards=@('LBuster','RArts','LBuster')})){$bad=Clone $settings;& $change $bad;Reject {Initialize-FgoEventRepeatCards $bad}}
$hand=@{battlePhase='Tactical_Command';cardsStatus='matched';cardSelectionLimit=3;selectedCards=@();turn=1;wave=0;members=@(@{position='left';servantId=4000100;hp=100},@{position='center';servantId=2300200;hp=100});cards=@()}
foreach($v in @(@('1','left','Buster'),@('2','left','Arts'),@('3','left','Buster'),@('4','right','Buster'),@('5','center','Arts'),@('np-left','left','NP'))){$hand.cards+=@{key=$v[0];ownerPosition=$v[1];type=$v[2];kind=$(if($v[2] -ceq 'NP'){'np'}else{'normal'});canSelect=$true;selected=$false;index=$hand.cards.Count}}
$keys=Resolve-FgoEventRepeatCards $settings $hand;Check (($keys -join ',') -ceq '1,2,3' -and $keys.Count -eq 3) 'BAB uses three distinct Olga normal cards'
$hand.turn=2;$hand.wave=0;Check (((Resolve-FgoEventRepeatCards $settings $hand) -join ',') -ceq '1,2,3') 'same recipe repeats when wave does not advance'
$hand.wave=2;Check (((Resolve-FgoEventRepeatCards $settings $hand) -join ',') -ceq '1,2,3') 'same recipe applies on later waves'
foreach($change in @({param($h)$h.members[0].servantId=123},{param($h)$h.members[1].hp=0},{param($h)$h.cards[1].ownerPosition='right'},{param($h)$h.cards[2].canSelect=$false},{param($h)$h.cardsStatus='unavailable'})){$bad=Clone $hand;& $change $bad;Reject {Resolve-FgoEventRepeatCards $settings $bad}}
$prefix=Clone $hand;$prefix.selectedCards=@('1');$prefix.cards[0].selected=$true;$prefix.cards[0].canSelect=$false;Check (((Resolve-FgoEventRepeatCards $settings $prefix @('1')) -join ',') -ceq '1,2,3') 'confirmed card prefix preserves ordered recipe'
$bad=Clone $prefix;$bad.selectedCards=@('4');Reject {Resolve-FgoEventRepeatCards $settings $bad @('1')}
foreach($file in @('tools/fgo-memory/EventPolicy.ps1','tools/fgo-memory/EventBattle.ps1','tools/fgo-memory/EventRepeatCards.ps1')){$e=$null;$null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $repo $file),[ref]$null,[ref]$e);Check (-not $e) "parse $file"}
"PASS: $script:checks repeated-card checks; game inputs0"
