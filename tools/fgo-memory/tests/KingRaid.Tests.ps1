#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent;$repo=Split-Path (Split-Path $lib -Parent) -Parent
Add-Type -Path @(Get-ChildItem $lib -Filter '*.cs' -File|Select-Object -ExpandProperty FullName)
foreach($f in @('EventPolicy.ps1','EventListStorySkip.ps1','SilverAp.ps1')){. (Join-Path $lib $f)}
$checks=0
function Check($x){if(-not $x){throw 'FAIL'};$script:checks++}
function Reject([scriptblock]$b,[string]$pattern=''){try{& $b}catch{if($pattern -and $_.Exception.GetBaseException().Message -notmatch $pattern){throw};$script:checks++;return};throw 'Expected rejection'}
function Clone($x){$x|ConvertTo-Json -Depth 12|ConvertFrom-Json -AsHashtable}
$settings=Read-FgoEventConfig (Join-Path $repo 'presets/fgo-event/punipuni-king-raid.json');Check ($settings.raidTarget -ceq 'kinmega-nebaneba' -and $settings.partyRouting.normal.partyNumber -eq 4 -and $settings.supportServantId -eq 700600 -and $settings.supportLevel -eq 120)
foreach($change in @({param($x)$x.expectedQuest.questId=94164233},{param($x)$x.pointMapNavigation=$true},{param($x)$x.raidTarget='other'},{param($x)$x.farmBestPointEfficiencyWhilePointLocked=$true})){$bad=Clone $settings;& $change $bad;Reject {Initialize-FgoKingRaidSettings $bad}}
$q=@{QuestId=94164234;WarId=9208;Name='キンメガスラノッブ ぷにぷに戦〔ねばねば級〕';Phase=1;PhaseCount=1;Type=5;AfterClear=3;TouchType=1;DisplayType=1;Flags=33554444;Cost=40;ConsumeType=1;Row=@{}}
function NativeQuest($x){$n=[FgoFlowReader+EventQuest]::new();foreach($k in $x.Keys){if($k -ne 'Row'){$n.$k=$x[$k]}};return $n}
Check (Test-FgoKingRaidQuest $q);[FgoFlowReader]::ValidateKingRaidQuest505((NativeQuest $q));Check $true
foreach($change in @({param($x)$x.QuestId--},{param($x)$x.WarId++},{param($x)$x.Name='別のボス'},{param($x)$x.Phase=2},{param($x)$x.PhaseCount=2},{param($x)$x.Type=1},{param($x)$x.AfterClear=1},{param($x)$x.TouchType=0},{param($x)$x.DisplayType=2},{param($x)$x.Flags=549755813888},{param($x)$x.Cost=20},{param($x)$x.ConsumeType=0})){$bad=Clone $q;& $change $bad;Check (-not (Test-FgoKingRaidQuest $bad));Reject {[FgoFlowReader]::ValidateKingRaidQuest505((NativeQuest $bad))}}
$before=@{QuestId=94164234;Owner=42;Phase=1;ClearCount=1;ChallengeCount=2;Status=0};$terminal=@{Terminal=@{InputEnabled=$true;Root=1};WarId=9208;EventId=80639;Quests=@($q)};$settings.farmMode=$true
$selection=Get-FgoEventQuestSelection $terminal 9208 $settings {param($id)$before};Check ($selection.kind -ceq 'fixed-farm' -and $selection.quest.Phase -eq 0)
$ordinary=Clone $settings;$ordinary.Remove('raidTarget');Reject {Get-FgoEventQuestSelection $terminal 9208 $ordinary {param($id)$before}} 'not an available repeatable'
$script:status=@{Owner=42;Remaining=100;DefeatedAt=0;StartedAt=1;EndedAt=[long]::MaxValue};$script:ap=39;$script:reads=0;$script:inv=@{Owner=42;Silver=9;Gold=173;Bronze=30;BlueBronze=1;Stone=278;MaxAp=150;CarryAp=0;RecoverAt=1000}
$reader=[pscustomobject]@{};$reader|Add-Member ScriptMethod ReadKingRaidStatus505 {return $script:status};$reader|Add-Member ScriptMethod ReadKingRaidSource505 {return @{Owner=42;Quest=$q;Terminal=$terminal}};$reader|Add-Member ScriptMethod ReadSilverApInventory {return $script:inv}
$flow=@{reader=$reader;target=@{deviceId='test';hostPid=1;hostStartedAt='2026-11-15T00:00:00Z';guestPid=2;guestStartTicks=3;versionCode=505}}
function Assert-FgoKingRaidRuntime{}
function Read-FgoPointMapObservation($Read,$CheckLimit){return & $Read}
function Start-Sleep{}
function Read-FgoEventSnapshot{$script:reads++;return @{Scene='TerminalSceneComponent';SceneState='Idle';SceneRoot=1;SceneChanging=$false;Widgets=@(@{Type='UILabel';CenterVisible=$true;Text="$script:ap/150"})}}
Reject {Read-FgoKingRaidTerminal $flow $settings} 'AP is insufficient';Check ($flow.kingRaidApStopProof.observations.Count -eq 2 -and $script:reads -eq 4)
$flow.kingRaidApStopProof=$null;$script:ap=40;$script:reads=0;$t=Read-FgoKingRaidTerminal $flow $settings;Check ($t.WarId -eq 9208 -and -not $flow.kingRaidApStopProof -and $script:reads -eq 2)
$script:status.Remaining=0;Reject {Read-FgoKingRaidTerminal $flow $settings} 'raid has ended';Check (-not $flow.kingRaidApStopProof)
$script:status.Remaining=1;$script:status.Owner=99;Reject {Read-FgoKingRaidTerminal $flow $settings} 'source does not match'
$script:status.Owner=42;$script:status.EndedAt=1;Reject {Read-FgoKingRaidTerminal $flow $settings} 'outside its opening'
$script:status.EndedAt=[long]::MaxValue;$script:ap=39;$script:reads=0
$budget=@{enabled=$true;epoch=('a'*32);owner=42;limit=100;used=0};$flow.kingRaidApStopProof=$null
Check (Test-FgoKingRaidGoldBudget $budget $script:inv)
$goldTerminal=Read-FgoKingRaidTerminal $flow $settings {} $budget;Check ($goldTerminal.WarId -eq 9208 -and $script:reads -eq 4 -and -not $flow.kingRaidApStopProof -and $flow.kingRaidLowApRecoveryProof.policy.limit -eq 100)
$budget.used=100;Reject {Read-FgoKingRaidTerminal $flow $settings {} $budget} 'AP is insufficient';Check ($flow.kingRaidApStopProof.observations.Count -eq 2)
$budget.used=99;Check (Test-FgoKingRaidGoldBudget $budget $script:inv)
foreach($change in @({param($x)$x.used=101},{param($x)$x.used=-1},{param($x)$x.limit=101},{param($x)$x.limit=0},{param($x)$x.owner++},{param($x)$x.epoch='invalid'},{param($x)$x.enabled=$false})){$bad=Clone $budget;$bad.used=[int]$bad.used;$bad.limit=[int]$bad.limit;& $change $bad;Reject {Test-FgoKingRaidGoldBudget $bad $script:inv}}
$empty=Clone $script:inv;$empty.Gold=0;Check (-not(Test-FgoKingRaidGoldBudget $budget $empty))
$after=Clone $script:inv;$after.Gold--;$after.CarryAp=39;Check (Test-FgoAppleApConsumed $script:inv $after 100)
$bad=Clone $after;$bad.Silver--;Reject {Test-FgoAppleApConsumed $script:inv $bad 100}
$bad=Clone $after;$bad.Gold--;Reject {Test-FgoAppleApConsumed $script:inv $bad 100}
$bad=Clone $after;$bad.CarryAp=0;Reject {Test-FgoAppleApConsumed $script:inv $bad 100}
$goldConfirmation=@{Root=1;Dialog=2;ItemId=100;ItemName='黄金の果実';UseCount=1;MaxCount=$script:inv.Gold;CurrentAp=39;MaxAp=150;DialogKind='common-gold';Owner=42;QuestCost=40;Button=@{CenterVisible=$true}}
Assert-FgoAppleApConfirmation $goldConfirmation $script:inv 40 100 -GoldOnly;Check $true
foreach($change in @({param($x)$x.ItemId=101},{param($x)$x.Owner++},{param($x)$x.UseCount=2},{param($x)$x.MaxCount--},{param($x)$x.CurrentAp=40},{param($x)$x.QuestCost=20})){$bad=Clone $goldConfirmation;& $change $bad;Reject {Assert-FgoAppleApConfirmation $bad $script:inv 40 100 -GoldOnly}}
$apUi=@{Widgets=@(@{Type='UILabel';CenterVisible=$true;Text='[ffb505]182[-]/150'})};$over=Clone $script:inv;$over.CarryAp=32
Check ((Get-FgoKingRaidAp $apUi $over) -eq 182)
$over.CarryAp=31;Reject {Get-FgoKingRaidAp $apUi $over} 'carry-over'
$over.CarryAp=0;$apUi.Widgets[0].Text='[FFb505FF]40[-]/150';Check ((Get-FgoKingRaidAp $apUi $over) -eq 40)
$over.CarryAp=1;Reject {Get-FgoKingRaidAp $apUi $over} 'carry-over'
$over.CarryAp=0;$apUi.Widgets+=Clone $apUi.Widgets[0];Reject {Get-FgoKingRaidAp $apUi $over} 'ambiguous'
$plan=Clone $settings;$plan.expectedActors=@{left=202400;center=2800100;right=700600};$plan.waves=@(@{wave=1;skills=@('LS1','CS1','CS3-R','RS1','RS2');cards=@('RNP','RBuster','RBuster')});$plan.raidBattleProcedureReady=$true
Initialize-FgoWavePlan $plan;Initialize-FgoKingRaidSettings $plan;Check ($plan.waves[0].steps[2].expectedServantId -eq 2800100 -and $plan.waves[0].steps[2].expectedTargetServantId -eq 700600)
foreach($change in @({param($x)$x.expectedActors.right=1},{param($x)$x.waves[0].skills[2]='CS3-L'},{param($x)$x.waves[0].cards[0]='LNP'},{param($x)$x.waves[0].cards[2]='AnyNormal'},{param($x)$x.autoChargeAndBuffSkills=$true},{param($x)$x.partyRouting.normal.partyNumber=2},{param($x)$x.supportLevel=119})){$bad=Clone $plan;& $change $bad;Reject {Initialize-FgoKingRaidSettings $bad}}
$any=Clone $plan;$any.waves[0].cards=@('RNP','AnyBuster','AnyBuster');Initialize-FgoKingRaidSettings $any;Check $true
$battle=@{cardsStatus='matched';battlePhase='Tactical_Command';cardSelectionLimit=3;selectedCards=@();cards=@(
 @{key='np-right';kind='np';type='Buster';ownerPosition='right';servantId=700600;index=0;canSelect=$true;selected=$false},
 @{key='1';kind='normal';type='Buster';ownerPosition='left';servantId=202400;index=1;canSelect=$true;selected=$false},
 @{key='2';kind='normal';type='Buster';ownerPosition='right';servantId=700600;index=2;canSelect=$true;selected=$false},
 @{key='3';kind='normal';type='Buster';ownerPosition='right';servantId=700600;index=3;canSelect=$true;selected=$false})}
Check (((Resolve-FgoWaveCards $battle $plan.waves[0]) -join ',') -ceq 'np-right,2,3')
Check (((Resolve-FgoWaveCards $battle $any.waves[0]) -join ',') -ceq 'np-right,1,2')
$badHand=Clone $battle;$badHand.cards[3].type='Arts';Reject {Resolve-FgoWaveCards $badHand $plan.waves[0]} 'Specified card is unavailable'
$badHand=Clone $battle;$badHand.cards[0].servantId=1;Reject {Resolve-FgoWaveCards $badHand $plan.waves[0]} 'Specified card is unavailable'
$battle.cards[0].selected=$true;$battle.selectedCards=@('np-right');Check (((Resolve-FgoWaveCards $battle $plan.waves[0] @('np-right')) -join ',') -ceq 'np-right,2,3')
$fallback=Clone $any;$fallback.waves[0].cards=@('RNP','AnyNormal','AnyNormal');$fallback.waves[0].skills+=@('MS2');$fallback.waves[0].steps+=@{token='MS2';position='master';number=2;skillId=980005;target='';explicit=$true};Initialize-FgoKingRaidSettings $fallback
$one=Clone $battle;$one.selectedCards=@();$one.cards[0].selected=$false;$one.cards[1].type='Arts';$one.cards[3].type='Quick'
Check (((Resolve-FgoWaveCards $one $fallback.waves[0]) -join ',') -ceq 'np-right,2,1')
$zero=Clone $one;$zero.cards[2].type='Arts';Check (((Resolve-FgoWaveCards $zero $fallback.waves[0]) -join ',') -ceq 'np-right,1,2')
$bad=Clone $one;$bad.cards[0].canSelect=$false;Reject {Resolve-FgoWaveCards $bad $fallback.waves[0]} 'Specified card is unavailable'
$one.cards[0].selected=$true;$one.selectedCards=@('np-right');Check (((Resolve-FgoWaveCards $one $fallback.waves[0] @('np-right')) -join ',') -ceq 'np-right,2,1')
$resumeBattle=@{members=@();masterSkills=@(@{number=2;skillId=980005;cooldown=0;canExecute=$true})}
$uid=0;foreach($pos in @('left','center','right')){$uid++;$resumeBattle.members+=@{position=$pos;uniqueId=$uid;servantId=$fallback.expectedActors[$pos];hp=100;skills=@(foreach($j in 1..3){@{number=$j;skillId=(1000*$uid+$j);cooldown=5}})}}
$control=@{Environment='env';DataAddress='data';Turn=1;Wave=0;BattlePhase='Tactical_Command'};$progress=@{QuestId=94164234;Owner=42;Phase=1;ClearCount=4;ChallengeCount=6;Status=0};$quest=@{QuestId=94164234;Phase=0}
$resume=@{proof='same-owned-king-hand-and-five-confirmed-skills-twice';processIdentity='process';environment='env';dataAddress='data';questId=94164234;phase=1;turn=1;wave=0;usedSkills=@('LS1','CS1','CS3-R','RS1','RS2');progress=$progress;members=(Clone $resumeBattle.members)}
foreach($member in $resume.members){$member.skills=@($member.skills|ForEach-Object {@{Number=$_.number;SkillId=$_.skillId;Cooldown=$_.cooldown}})}
$resume=Clone $resume
$remaining=Get-FgoKingRaidResumeSteps $fallback $fallback.waves[0] $resume $control $resumeBattle $quest 'process' $progress;Check ($remaining.Count -eq 1 -and $remaining[0].token -ceq 'MS2')
foreach($change in @({param($x)$x.environment='other'},{param($x)$x.dataAddress='other'},{param($x)$x.processIdentity='other'},{param($x)$x.questId++},{param($x)$x.phase++},{param($x)$x.turn++},{param($x)$x.wave++},{param($x)$x.usedSkills[0]='MS1'},{param($x)$x.progress.Owner++},{param($x)$x.members[0].uniqueId++},{param($x)$x.members=@()})){$bad=Clone $resume;& $change $bad;Reject {Get-FgoKingRaidResumeSteps $fallback $fallback.waves[0] $bad $control $resumeBattle $quest 'process' $progress}}
$bad=Clone $resumeBattle;$bad.members[0].skills[0].cooldown=0;Reject {Get-FgoKingRaidResumeSteps $fallback $fallback.waves[0] $resume $control $bad $quest 'process' $progress}
$bad=Clone $resumeBattle;$bad.masterSkills[0].skillId++;Reject {Get-FgoKingRaidResumeSteps $fallback $fallback.waves[0] $resume $control $bad $quest 'process' $progress}
$bad=Clone $resumeBattle;$bad.masterSkills[0].cooldown=10;Reject {Get-FgoKingRaidResumeSteps $fallback $fallback.waves[0] $resume $control $bad $quest 'process' $progress}
Check ($settings.waves[0].steps[-1].token -ceq 'MS2' -and $settings.waves[0].steps[-1].skillId -eq 980005)
$cleanup=Get-FgoWaveStep $settings @{Turn=2;Wave=0} @{members=@()} @(0);Check ($cleanup.cleanup -and $cleanup.steps.Count -eq 0 -and ($cleanup.cards -join ',') -ceq 'AnyNormal,AnyNormal,AnyNormal')
Reject {Get-FgoWaveStep $settings @{Turn=2;Wave=0} $resumeBattle @()} 'battle differs'
Check (((Resolve-FgoWaveCards ($zero|ForEach-Object {$_.cards[0].selected=$false;$_.selectedCards=@();$_}) $cleanup) -join ',') -ceq '1,2,3')
$errors=$null;$null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $lib 'EventBattle.ps1'),[ref]$null,[ref]$errors);Check ($errors.Count -eq 0)
$errors=$null;$null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $repo 'scripts/Start-FgoEventMain.ps1'),[ref]$null,[ref]$errors);Check ($errors.Count -eq 0)
$script:sequence=@();$script:fallbackUi=@{Scene='TerminalSceneComponent';SceneState='Idle';SceneRoot=1;SceneChanging=$false;Widgets=@()}
function Read-FgoEventSnapshot{$script:reads++;if($script:sequence.Count){$value=$script:sequence[0];$script:sequence=@($script:sequence|Select-Object -Skip 1);return $value};return $script:fallbackUi}
$ready=Clone $script:fallbackUi;$ready.Widgets=@(@{Type='UILabel';CenterVisible=$true;Text='133/150'},@{Type='UILabel';CenterVisible=$true;Text='[ffb505]9[-]/9'},@{Type='UILabel';CenterVisible=$true;Text='/200'})
$source=@{Owner=42;Terminal=$terminal};$script:reads=0;$script:sequence=@((Clone $script:fallbackUi),(Clone $ready),(Clone $ready))
$apObserved=Read-FgoKingRaidApObservation $flow $source {};Check ($apObserved.currentAp -eq 133 -and $script:reads -eq 3)
$script:reads=0;$script:sequence=@();Reject {Read-FgoKingRaidApObservation $flow $source {}} 'did not become stable';Check ($script:reads -eq 20 -and $flow.kingRaidApReadFailure.inputSent -eq 0 -and $flow.kingRaidApReadFailure.snapshot.Widgets.Count -eq 0)
$ambiguous=Clone $ready;$ambiguous.Widgets+=@{Type='UILabel';CenterVisible=$true;Text='132/150'};$script:reads=0;$script:sequence=@($ambiguous);Reject {Read-FgoKingRaidApObservation $flow $source {}} 'ambiguous';Check ($script:reads -eq 1)
$wrongRoot=Clone $ready;$wrongRoot.SceneRoot=2;$script:sequence=@($wrongRoot);Reject {Read-FgoKingRaidApObservation $flow $source {}} 'source changed'
$script:sequence=@((Clone $ready));$script:inv.Owner=99;Reject {Read-FgoKingRaidApObservation $flow $source {}} 'source changed';$script:inv.Owner=42
$tick=Clone $ready;$tick.Widgets[0].Text='134/150';$script:reads=0;$script:sequence=@((Clone $ready),(Clone $tick),(Clone $tick));Check ((Read-FgoKingRaidApObservation $flow $source {}).currentAp -eq 134 -and $script:reads -eq 3)
$script:sequence=@((Clone $ready),(Clone $script:fallbackUi),(Clone $ready),(Clone $ready));$script:reads=0;Check ((Read-FgoKingRaidApObservation $flow $source {}).currentAp -eq 133 -and $script:reads -eq 4)
"PASS: $checks scoped king-raid checks; no game input"
