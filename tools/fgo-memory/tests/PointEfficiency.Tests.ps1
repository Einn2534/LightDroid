#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent;$repo=Split-Path (Split-Path $lib -Parent) -Parent
foreach($name in @('EventPolicy.ps1','EventNavigation.ps1','EventPointFarm.ps1')){. (Join-Path $lib $name)}
$script:checks=0
function Check($ok,$why){if(-not $ok){throw "FAIL: $why"};$script:checks++}
function Reject([scriptblock]$body,$pattern){try{& $body}catch{Check ($_.Exception.GetBaseException().Message -match $pattern) "wrong rejection: $($_.Exception.GetBaseException().Message)";return};throw "Expected rejection $pattern"}
function Clone($x){$x|ConvertTo-Json -Depth 20|ConvertFrom-Json -AsHashtable}
$settings=Read-FgoEventConfig (Join-Path $repo 'presets/fgo-event/punipuni-wars.json')
Check ($settings.clearUnclearedQuestsWhilePointLocked -and $settings.farmBestPointEfficiencyWhilePointLocked -and -not $settings.farmBottomQuestWhilePointLocked) 'actual preset enables uncleared-first then efficiency'
# Keep the original five-quest regression cases; the expanded live preset is
# tested separately below with all six quests.
$settings.pointEfficiency.quests=@($settings.pointEfficiency.quests|Where-Object questId -NE 94164105)
function Quest($id,$name,$cost,$priority){return @{QuestId=$id;WarId=9208;Name=$name;Type=5;AfterClear=3;TouchType=1;DisplayType=1;Phase=1;PhaseCount=1;Flags=0;ConsumeType=1;Cost=$cost;Chapter=0;Priority=$priority;Row=@{Row=$id;Info=$id;Entity=$id;View=$id;Button=@{Address=$id}}}}
$quests=@($settings.pointEfficiency.quests|ForEach-Object {Quest $_.questId $_.name $_.ap $_.questId})
$script:progress=@{94164006=@{QuestId=94164006;Owner=42;Phase=0;ClearCount=0;ChallengeCount=0;Status=0}}
foreach($q in $quests){$script:progress[[int]$q.QuestId]=@{QuestId=$q.QuestId;Owner=42;Phase=1;ClearCount=1;ChallengeCount=1;Status=0}}
$read={param($id)$script:progress[[int]$id]}
$plan=Get-FgoPointEfficiencyChoice $quests $settings $read 42
Check ($plan.questId -eq 94164104 -and $plan.comparison.Count -eq 5 -and $plan.comparison[0].pointsPerAp -eq 308) 'five quests ranked by point/AP after first clears'
Check ($plan.comparison[1].questId -eq 94164103 -and $plan.comparison[1].pointsPerAp -eq 291.25 -and $plan.comparison[2].questId -eq 94164100 -and $plan.comparison[2].pointsPerAp -eq 269.5 -and $plan.comparison[3].questId -eq 94164102 -and $plan.comparison[4].questId -eq 94164101) 'all ratios and cross-board order recorded'
$reversed=@($quests[4],$quests[3],$quests[2],$quests[1],$quests[0]);$again=Get-FgoPointEfficiencyChoice $reversed $settings $read 42
Assert-FgoPointEfficiencyPlanSame $again $plan;Check $true 'board order does not determine farming choice'
$changed=Clone $quests;$changed[0].Cost=20;$custom=Clone $settings;$custom.pointEfficiency.quests[0].ap=20
$better=Get-FgoPointEfficiencyChoice $changed $custom $read 42
Check ($better.questId -eq 94164100 -and $better.comparison[0].pointsPerAp -eq 539) 'points per AP wins over larger per-run points'
$reset=Clone $quests;$reset[0].Phase=0
Check ((Get-FgoPointEfficiencyChoice $reset $settings $read 42).questId -eq 94164104) 'cleared repeat row may reset displayed phase'
$unknown=Quest 94164199 'new quest' 40 0;$script:progress[94164199]=@{QuestId=94164199;Owner=42;Phase=1;ClearCount=1;ChallengeCount=1;Status=0}
Reject {Get-FgoPointEfficiencyChoice ($quests+@($unknown)) $settings $read 42} 'unknown.*94164199'
$unknown.Phase=0;$script:progress[94164199].Phase=0;$script:progress[94164199].ClearCount=0;$script:progress[94164199].ChallengeCount=0
Check ((Get-FgoPointEfficiencyChoice ($quests+@($unknown)) $settings $read 42).kind -ceq 'uncleared') 'unknown efficiency does not block first clear'
$script:progress[94164199].Owner=43
Reject {Get-FgoPointEfficiencyChoice ($quests+@($unknown)) $settings $read 42} 'identity'
$script:progress[94164199].Owner=42
Reject {Get-FgoPointEfficiencyChoice ($quests+@($quests[0])) $settings $read 42} 'Duplicate'
$bad=Clone $quests;$bad[0].Cost++
Reject {Get-FgoPointEfficiencyChoice $bad $settings $read 42} 'identity/AP'
$bad=Clone $quests;$bad[0].Name+=' changed'
Reject {Get-FgoPointEfficiencyChoice $bad $settings $read 42} 'identity/AP'
foreach($mutate in @({param($s)$s.farmBottomQuestWhilePointLocked=$true},{param($s)$s.clearUnclearedQuestsWhilePointLocked=$false},{param($s)$s.expectedEvent.eventId++},{param($s)$s.pointEfficiency.quests[0].basePoints=0},{param($s)$s.pointEfficiency.quests[0].ap=0},{param($s)$s.pointEfficiency.quests[0].source='unverified'},{param($s)$s.pointEfficiency.quests+=@($s.pointEfficiency.quests[0])},{param($s)$s.pointEfficiency.basis='total-with-unknown-bonus'})){
 $bad=Clone $settings;& $mutate $bad;Reject {Assert-FgoPointEfficiencySettings $bad} 'requires|Invalid'
}
$gate=@{QuestId=94164006;WarId=9208;Name='';Phase=0;PhaseCount=2;Type=1;AfterClear=1;TouchType=0;DisplayType=2;Flags=2;Cost=0;ConsumeType=1;Chapter=0;Priority=1;UnlockMessage="GUNMA温泉ポイント75,000以上獲得`n＆11月13日18時00分以降に開放";Row=@{}}
$terminal=@{Terminal=@{InputEnabled=$true;Root=10;ListRoot=11;Manager=20};WarId=9208;EventId=80639;Quests=@($quests[3],$quests[1],$quests[2],$gate)}
$selection=Get-FgoEventQuestSelection $terminal 9208 $settings $read
Check ($selection.kind -ceq 'point-farm' -and $selection.quest.QuestId -eq 94164104 -and $selection.listQuest.Row.Row -eq 94164104) 'actual list policy selects best instead of bottom, using live row'
Assert-FgoEventUnclearedSelection $terminal $selection $read;Check $true 'fresh efficiency guard accepts same comparison'
$bad=Clone $terminal;$bad.Quests=@($quests[1],$quests[2],$gate)
Reject {Assert-FgoEventUnclearedSelection $bad $selection $read} 'best point/AP'
$script:progress[94164101].ClearCount=0;$script:progress[94164101].Phase=0;$terminal.Quests[1].Phase=0
$first=Get-FgoEventQuestSelection $terminal 9208 $settings $read
Check ($first.kind -ceq 'uncleared' -and $first.quest.QuestId -eq 94164101) 'uncleared beats a more efficient cleared quest in list policy'
Reject {Assert-FgoEventUnclearedSelection $terminal $selection $read} 'best point/AP'
$script:progress[94164101].ClearCount=1;$script:progress[94164101].Phase=1;$terminal.Quests[1].Phase=1
# Cross-board route and the pre-input validator use the same native planning source.
$target=@{versionCode=505;deviceId='test';hostPid=10;hostStartedAt='2026-11-13T14:00:00+09:00';guestPid=11;guestStartTicks=22}
. (Join-Path $lib 'EventListStorySkip.ps1')
function Assert-FgoPointMapRuntime{}
function Read-FgoPointMapObservation($Read,$CheckLimit){return & $Read}
$context=@{kind='point-farm-context';owner=42;gate=$gate;processIdentity=(Get-FgoEventStoryProcessIdentity $target)}
$script:source=@{Root=10;ListRoot=11;Map=12;Quest=(Clone $gate);Candidates=@($quests|ForEach-Object {@{SpotId=$(if($_.QuestId -eq 94164100){920700}else{920701});Quest=$_}})}
$reader=[pscustomobject]@{}
$reader|Add-Member ScriptMethod ReadPointFarmGate505 {return $script:source}
$reader|Add-Member ScriptMethod ReadEventProgress {param($id)return $script:progress[[int]$id]}
$flow=@{reader=$reader;target=$target}
$local=@{Terminal=$terminal.Terminal;WarId=9208;EventId=80639;Quests=@($quests[0])}
$adapted=Add-FgoPointFarmGate $flow $settings $local $context
Check (-not (Test-FgoPointFarmLocalBoard $adapted $settings)) 'lower-efficiency current board must return to map'
Check ($adapted.PointFarmPlan.comparison.Count -eq 5 -and $adapted.PointFarmPlan.questId -eq 94164104) 'global comparison includes another spot'
$local.Quests=@($quests[3],$quests[1],$quests[2]);$adapted=Add-FgoPointFarmGate $flow $settings $local $context
Check (Test-FgoPointFarmLocalBoard $adapted $settings) 'best quest current board is retained'
$selection=Get-FgoEventQuestSelection $adapted 9208 $settings $read
Assert-FgoEventUnclearedSelection (Add-FgoPointFarmGate $flow $settings $local $context) $selection $read;Check $true 'fresh native global plan accepted before quest input'
$script:source.Candidates[0].Quest.Cost=20;$changedSettings=Clone $settings;$changedSettings.pointEfficiency.quests[0].ap=20
$fresh=Add-FgoPointFarmGate $flow $changedSettings $local $context
Reject {Assert-FgoEventUnclearedSelection $fresh $selection $read} 'best point/AP'
$script:source.Candidates[0].Quest.Cost=40
$spot=@{SpotId=920701;LayerId=0;TouchType=1;DisplayType=1;State='StateMapMain';Button=@{FullyVisible=$true;CenterVisible=$true;GeometrySupportsInput=$true};Quests=@($quests[3],$quests[1],$quests[2])}
$map=@{Root=10;ListRoot=11;Map=12;WarId=9208;EventId=80639;LayerId=0;InputEnabled=$true;ListInputEnabled=$false;Spots=@($spot)}
Check ((Get-FgoPointFarmMapSelection $flow $settings $map $context).quest.QuestId -eq 94164104) 'map chooses same global best'
$spot.Quests=@($quests[1],$quests[2])
Reject {Get-FgoPointFarmMapSelection $flow $settings $map $context} 'no supported visible spot'
# Exercise the real quest-opening path with a fake transport, including a
# newly better quest on a different board between snapshots.
$quests[3].Row.Button=@{Address=54;Panel=55;PanelDepth=10;Type='UISprite';Text='quest';X=600;Y=300;Left=500;Right=700;Top=240;Bottom=360;CenterVisible=$true;FullyVisible=$true;GeometrySupportsInput=$true}
$script:board=$local;$script:fakeInputs=0;$script:attempts=0
function Read-FgoEventTerminal{return $script:board}
function Read-FgoEventProgress($flow,$id){return $flow.reader.ReadEventProgress([int]$id)}
function Read-FgoEventSnapshot{return @{Status='matched';Scene='TerminalSceneComponent';SceneState='Idle';SceneRoot=10;SceneChanging=$false;Widgets=@($quests[3].Row.Button)}}
function Assert-FgoWidgetUncovered{}
function Assert-FgoFlowInputTarget{if($script:betterBeforeFresh){$script:source.Candidates[0].Quest.Cost=20;$settings.pointEfficiency.quests[0].ap=20}}
function Send-FgoFlowTap{$script:fakeInputs++}
$selection=Get-FgoEventQuestSelection (Add-FgoPointFarmGate $flow $settings $local $context) 9208 $settings $read
$selection.pointFarmContext=$context;$selection.pointFarmSettings=$settings
$record={param($n,$d)if($n -ceq 'input-attempt'){$script:attempts++}}
Open-FgoEventQuest $flow $selection.listQuest {} $record $selection
Check ($script:fakeInputs -eq 1 -and $script:attempts -eq 1) 'real opening path rechecks global efficiency before mocked input'
$script:fakeInputs=0;$script:attempts=0;$script:betterBeforeFresh=$true
Reject {Open-FgoEventQuest $flow $selection.listQuest {} $record $selection} 'best point/AP'
Check ($script:fakeInputs -eq 0 -and $script:attempts -eq 0) 'changed cross-board optimum blocks both input and intent'
$script:betterBeforeFresh=$false;$script:source.Candidates[0].Quest.Cost=40;$settings.pointEfficiency.quests[0].ap=40
$tie=Clone $settings;$tie.pointEfficiency.quests[0].basePoints=12320
Check ((Get-FgoPointEfficiencyChoice $reversed $tie $read 42).questId -eq 94164100) 'equal ratios have deterministic quest-id tie break'
$six=Read-FgoEventConfig (Join-Path $repo 'presets/fgo-event/punipuni-wars.json');$sixQuests=@($six.pointEfficiency.quests|ForEach-Object {Quest $_.questId $_.name $_.ap $_.questId})
$script:progress[94164105]=@{QuestId=94164105;Owner=42;Phase=1;ClearCount=1;ChallengeCount=1;Status=0}
$sixPlan=Get-FgoPointEfficiencyChoice $sixQuests $six $read 42
Check ($sixPlan.comparison.Count -eq 6 -and $sixPlan.questId -eq 94164105 -and $sixPlan.comparison[0].pointsPerAp -eq 323.5 -and $sixPlan.comparison[0].estimatedBasePoints -eq 12940) 'six-quest live preset ranks newly unlocked school first by verified point/AP'
$sixQuests[0].Phase=0;$script:progress[[int]$sixQuests[0].QuestId]=@{QuestId=$sixQuests[0].QuestId;Owner=42;Phase=0;ClearCount=0;ChallengeCount=0;Status=0}
Check ((Get-FgoPointEfficiencyChoice $sixQuests $six $read 42).questId -eq $sixQuests[0].QuestId) 'uncleared still wins over school best ratio'
foreach($file in @('scripts/Start-FgoEventMain.ps1','tools/fgo-memory/EventPolicy.ps1','tools/fgo-memory/EventPointEfficiency.ps1','tools/fgo-memory/EventPointFarm.ps1','tools/fgo-memory/EventPointMap.ps1')){$t=$null;$e=$null;$null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $repo $file),[ref]$t,[ref]$e);Check (-not $e) "parse $file"}
@{status='passed';checks=$script:checks;gameInputs=0;currentQuest=$plan.questId;comparison=$plan.comparison}|ConvertTo-Json -Depth 5
