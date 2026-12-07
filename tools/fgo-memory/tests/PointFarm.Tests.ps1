#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent;$repo=Split-Path (Split-Path $lib -Parent) -Parent
$files=@('GuestMemory.cs','HostMemory.cs','RuntimeDiscovery.cs','SupportReader.cs','SupportMetadata.cs','RuntimeCatalog.cs','FlowReader.cs','FlowShop.cs','FlowQuest.cs','EventReader.cs','EventMapReader.cs','EventMapMissionReader.cs','EventPointFarmReader.cs')|ForEach-Object {Join-Path $lib $_}
Add-Type -Path ($files+@(Join-Path $PSScriptRoot 'PointFarmGateFixture.cs'))
foreach($name in @('EventPolicy.ps1','EventNavigation.ps1','EventMapPolicy.ps1','EventMapListReturn.ps1','EventListStorySkip.ps1','EventPointMap.ps1','SilverAp.ps1')){. (Join-Path $lib $name)}
$script:checks=0
function Check($ok,$why){if(-not $ok){throw "FAIL: $why"};$script:checks++}
function Reject([scriptblock]$body,$pattern){try{& $body}catch{Check ($_.Exception.GetBaseException().Message -match $pattern) "wrong rejection: $($_.Exception.GetBaseException().Message)";return};throw "Expected rejection $pattern"}
function Clone($x){$x|ConvertTo-Json -Depth 12|ConvertFrom-Json -AsHashtable}
$native=[PointFarmGateFixture]::Run('valid');Check ($native.QuestId -eq 94164006 -and -not $native.Row.Button -and -not $native.Row.View) 'map-owned locked gate has no input row'
$updated=[PointFarmGateFixture]::Run('updated-name');Check ($updated.Name -ceq '第６話 わけありダンジョン' -and -not $updated.Row.Button) 'updated exact title retains locked no-input source'
foreach($case in @('release-type','release-event','release-value')){Reject {[PointFarmGateFixture]::Run($case)} 'gate changed'}
Check ([PointFarmGateFixture]::Run('rows-valid').QuestId -eq 94164006) 'updated native release graph matches previous story, time and exact event points'
foreach($case in @('rows-count','rows-duplicate','rows-quest','rows-type','rows-event','rows-points','rows-priority','rows-message','rows-previous')){Reject {[PointFarmGateFixture]::Run($case)} 'Updated point gate'}
$unlocked=[PointFarmGateFixture]::Run('main-valid');Check ($unlocked.TouchType -eq 1 -and $unlocked.DisplayType -eq 1 -and -not $unlocked.Row.Button) 'unlocked sixth-main planning source exposes no input button'
foreach($case in @('main-phase','main-locked','main-release','main-empty','main-war','main-cost')){Reject {[PointFarmGateFixture]::Run($case)} 'gate changed'}
foreach($case in @('info-id','entity-id','entity-link','war','war-source','spot','spot-link','war-link','phase','count','touch','display','type','after','source-spot','currency','cost','flags','name','null-name','info-type')){Reject {[PointFarmGateFixture]::Run($case)} '.'}
function Assert-FgoFlowReadTarget{}
function Send-FgoFlowTap{throw 'NO GAME INPUT IN TESTS'}
$target=@{versionCode=505;deviceId='test';hostPid=10;hostStartedAt='2026-11-13T14:00:00+09:00';guestPid=11;guestStartTicks=22}
$settings=@{pointMapNavigation=$true;navigationType='list';expectedEvent=@{warId=9208;eventId=80639;name='event'};clearUnclearedQuestsWhilePointLocked=$true;farmBottomQuestWhilePointLocked=$true}
$gate=Clone $native;$gate.UnlockMessage="GUNMA温泉ポイント75,000以上獲得`n＆11月13日18時00分以降に開放"
$context=@{kind='point-farm-context';owner=42;gate=$gate;processIdentity=(Get-FgoEventStoryProcessIdentity $target)}
$script:nativeGate=@{Root=10;ListRoot=11;Map=12;Quest=(Clone $native);Owner=42}
$script:progress=@{94164006=@{QuestId=94164006;Owner=42;Phase=0;ClearCount=0;ChallengeCount=0;Status=0};94164101=@{QuestId=94164101;Owner=42;Phase=0;ClearCount=0;ChallengeCount=0;Status=0};94164102=@{QuestId=94164102;Owner=42;Phase=0;ClearCount=0;ChallengeCount=0;Status=0}}
$reader=[pscustomobject]@{}
$reader|Add-Member ScriptMethod ReadEventTarget {return @{WarId=9208;EventId=80639;Name='event';StartedAt=1;EndedAt=[long]::MaxValue;Banner='event'}}
$reader|Add-Member ScriptMethod ReadPointFarmGate505 {$script:gateReads++;if($script:gateTearOnce -and $script:gateReads -eq 1){throw 'Flow changed before snapshot validation'};if($script:mainUnlocked){throw 'A main quest unlocked before point farming'};return $script:nativeGate}
$reader|Add-Member ScriptMethod ReadEventProgress {param($id)return $script:progress[[int]$id]}
$flow=@{reader=$reader;target=$target}
$script:gateReads=0;$script:gateTearOnce=$true
$null=Assert-FgoPointFarmContext $flow $settings $context
Check ($script:gateReads -eq 2) 'input-free gate observation settles a torn progress snapshot'
$script:gateTearOnce=$false
$script:nativeGate.Quest.Name='第６話 わけありダンジョン'
Check ((Assert-FgoPointFarmContext $flow $settings $context).Quest.Name -ceq '第６話 わけありダンジョン') 'saved empty title transitions to verified updated name'
$script:nativeGate.Quest.Name='another title'
Reject {Assert-FgoPointFarmContext $flow $settings $context} 'Name'
$script:nativeGate.Quest.Name=''
function Read-FgoEventProgress($flow,$id){return $flow.reader.ReadEventProgress([int]$id)}
$school=@{Terminal=@{InputEnabled=$true;Root=10;ListRoot=11;Manager=20};WarId=9208;EventId=80639;Quests=@($gate)}
$selection=@{kind='waiting';pointGate=$gate}
$plan=New-FgoPointFarmContext $flow $settings $school $selection
Check ($plan.owner -eq 42 -and $plan.gate.UnlockMessage -ceq $gate.UnlockMessage) 'route preserves actual owned condition'
$free=@{QuestId=94164101;WarId=9208;Name='こんにゃくとネギ';Type=5;AfterClear=3;TouchType=1;DisplayType=1;Phase=0;PhaseCount=1;Flags=0;ConsumeType=1;Cost=40;Chapter=0;Priority=1;Row=@{Row=50;Info=51;Entity=52;View=53;Button=@{Address=54;Panel=55}}}
$local=@{Terminal=$school.Terminal;WarId=9208;EventId=80639;Quests=@($free)}
$adapter=Add-FgoPointFarmGate $flow $settings $local $plan
Check ($adapter.Quests.Count -eq 2 -and $adapter.Quests[0].Row.Button.Address -eq 54 -and -not $adapter.Quests[1].Row.Button) 'real free row retained and map gate has no button'
$picked=Get-FgoEventQuestSelection $adapter 9208 $settings {param($id)$reader.ReadEventProgress([int]$id)}
Check ($picked.kind -ceq 'uncleared' -and $picked.quest.QuestId -eq 94164101 -and $picked.pointGate.QuestId -eq 94164006) 'existing uncleared policy uses current free row and separate owned gate'
Assert-FgoEventUnclearedSelection $adapter $picked {param($id)$reader.ReadEventProgress([int]$id)};Check $true 'fresh cross-board policy proof accepts same gate'
$script:mainUnlocked=$true
Reject {Add-FgoPointFarmGate $flow $settings $local $plan} 'main quest unlocked'
$script:mainUnlocked=$false
$bad=Clone $local;$bad.Terminal.Root++
Reject {Add-FgoPointFarmGate $flow $settings $bad $plan} 'different owners'
$bad=Clone $plan;$bad.processIdentity+='other'
Reject {Add-FgoPointFarmGate $flow $settings $local $bad} 'another process'
$bad=Clone $plan;$bad.gate.UnlockMessage='different condition'
Reject {Add-FgoPointFarmGate $flow $settings $local $bad} 'Unsupported'
$script:nativeGate.Quest.Phase=1
Reject {Add-FgoPointFarmGate $flow $settings $local $plan} 'gate changed'
$script:nativeGate.Quest.Phase=0
$second=Clone $free;$second.QuestId=94164102;$second.Priority=2
$spot=@{SpotId=920701;LayerId=0;TouchType=1;DisplayType=1;State='StateMapMain';Button=@{FullyVisible=$true;CenterVisible=$true;GeometrySupportsInput=$true};Quests=@($free,$second)}
$map=@{Root=10;ListRoot=11;Map=12;WarId=9208;EventId=80639;LayerId=0;InputEnabled=$true;ListInputEnabled=$false;Spots=@($spot)}
$choice=Get-FgoPointFarmMapSelection $flow $settings $map $plan
Check ($choice.quest.QuestId -eq 94164101) 'visible board with an uncleared quest preferred'
$script:progress[94164101].ClearCount=1;$script:progress[94164101].Phase=1;$free.Phase=1
$choice=Get-FgoPointFarmMapSelection $flow $settings $map $plan
Check ($choice.quest.QuestId -eq 94164102) 'cleared quest is skipped for another local uncleared quest'
$script:progress[94164102].ClearCount=1;$script:progress[94164102].Phase=1;$second.Phase=1
$choice=Get-FgoPointFarmMapSelection $flow $settings $map $plan
Check ($choice.quest.QuestId -eq 94164102) 'cleared visible local board can use existing bottom-repeat policy'
$spot.Button.FullyVisible=$false
Reject {Get-FgoPointFarmMapSelection $flow $settings $map $plan} 'No supported visible'
$spot.Button.FullyVisible=$true;$map.Root++
Reject {Get-FgoPointFarmMapSelection $flow $settings $map $plan} 'changed owner'
foreach($file in @('scripts/Start-FgoEventMain.ps1','tools/fgo-memory/EventPointMap.ps1','tools/fgo-memory/EventNavigation.ps1')){$t=$null;$e=$null;$null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $repo $file),[ref]$t,[ref]$e);Check (-not $e) "parse $file"}
. (Join-Path $lib 'FlowCommand.ps1')
$script:newFree=Clone $free;$script:newFree.Phase=0;$script:newFree.Row.Button=@{Address=54;Panel=55;PanelDepth=10;Type='UISprite';Text='quest';X=600;Y=300;Left=500;Right=700;Top=240;Bottom=360;CenterVisible=$true;FullyVisible=$true;GeometrySupportsInput=$true}
$script:progress[94164101]=@{QuestId=94164101;Owner=42;Phase=0;ClearCount=0;ChallengeCount=0;Status=0}
$script:newBoard=@{Terminal=$school.Terminal;WarId=9208;EventId=80639;Quests=@($script:newFree)}
$script:newUi=@{Status='matched';Scene='TerminalSceneComponent';SceneState='Idle';SceneRoot=10;SceneChanging=$false;Widgets=@($script:newFree.Row.Button)}
function Read-FgoEventTerminal{return $script:newBoard}
function Read-FgoEventSnapshot{return $script:newUi}
function Assert-FgoFlowInputTarget{if($script:unlockBeforeFresh){$script:mainUnlocked=$true}}
$script:fakeInputs=0;$script:attempts=0
function Send-FgoFlowTap{$script:fakeInputs++}
$record={param($n,$d)if($n -ceq 'input-attempt'){$script:attempts++}}
$adapted=Add-FgoPointFarmGate $flow $settings $script:newBoard $plan
$chosen=Get-FgoEventQuestSelection $adapted 9208 $settings {param($id)$reader.ReadEventProgress([int]$id)};$chosen.pointFarmContext=$plan;$chosen.pointFarmSettings=$settings
Open-FgoEventQuest $flow $script:newFree {} $record $chosen
Check ($script:fakeInputs -eq 1 -and $script:attempts -eq 1) 'real quest-opening path verifies cross-board gate before mocked input'
$script:fakeInputs=0;$script:attempts=0;$script:unlockBeforeFresh=$true
Reject {Open-FgoEventQuest $flow $script:newFree {} $record $chosen} 'main quest unlocked'
Check ($script:fakeInputs -eq 0 -and $script:attempts -eq 0) 'gate unlock between snapshots blocks input and intent'
function Read-FgoEventSnapshot{throw 'UI-FIRST'}
Reject {Open-FgoPointMapQuestList $flow $settings $null {} $record -FarmContext $plan} 'UI-FIRST'
Check ($script:fakeInputs -eq 0) 'deferred/home handling occurs before requiring a loaded farming map'
$script:mainUnlocked=$false;$script:unlockBeforeFresh=$false
$cameraQuest=Clone $script:newFree
$cameraButton=@{Address=37;Panel=38;Type='UISprite';Text='spot';Width=128;Height=128;Depth=2;PanelDepth=1;GeometrySupportsInput=$true;X=1140;Y=632.5;Left=1060;Right=1220;Top=552.5;Bottom=712.5;FullyVisible=$true;CenterVisible=$true}
$cameraSpot=@{Address=30;Info=31;Entity=32;StateManager=33;StateMachine=34;CurrentState=35;ClickRoot=36;SpotId=920701;LayerId=0;Name='青城村';State='StateMapMain';Next=$false;TouchType=1;DisplayType=1;QuestCount=1;Button=$cameraButton;Quests=@($cameraQuest)}
$cameraMap=@{Root=10;ListRoot=11;Map=12;Camera=13;CameraObject=14;Fsm=15;MapInfo=16;MapEntity=17;FocusSpot=0;WarId=9208;EventId=80639;MapId=9208;LayerId=0;State='Map Touch Enable';InputEnabled=$true;ListInputEnabled=$false;CameraRect=@(-392,-462,1024,576);Viewport=@{Left=0;Top=0;Right=1280;Bottom=720;Panel=38;PanelDepth=1};Spots=@($cameraSpot)}
$menu=@{Type='UISprite';Text='img_menu_menu';PanelDepth=32;Left=1100;Top=608;Right=1270;Bottom=692}
$script:cameraUi=@{Status='matched';SceneChanging=$false;Scene='TerminalSceneComponent';SceneState='Idle';SceneRoot=10;Widgets=@($menu)}
$reader|Add-Member ScriptMethod ReadSilverApInventory {return @{Owner=42;Silver=8;Gold=167;Bronze=25;BlueBronze=1;Stone=274;MaxAp=150;CarryAp=0;RecoverAt=1000}}
$cameraChoice=Get-FgoPointFarmMapSelection $flow $settings $cameraMap $plan
$cameraIntent=Get-FgoPointFarmCameraPlan $flow $settings $cameraMap $cameraChoice $script:cameraUi $plan
Check ($cameraIntent.action.x -eq 980 -and $cameraIntent.action.x2 -eq 780 -and $cameraIntent.action.y -eq 180) 'owned clear viewport path avoids the menu and every selectable spot'
$unknown=Clone $script:cameraUi;$unknown.Widgets[0].Text='unknown modal'
Reject {Get-FgoPointFarmCameraPlan $flow $settings $cameraMap $cameraChoice $unknown $plan} 'Unsupported.*occlusion'
$blocked=Clone $script:cameraUi;$blocked.Widgets+=@{Type='UISprite';Text='blocker';PanelDepth=40;Left=700;Top=0;Right=1000;Bottom=720}
Reject {Get-FgoPointFarmCameraPlan $flow $settings $cameraMap $cameraChoice $blocked $plan} 'No clear owned'
$moved=Clone $cameraMap;$moved.CameraRect[0]+=160
foreach($k in @('X','Left','Right')){$moved.Spots[0].Button[$k]-=200}
$null=Assert-FgoPointFarmCameraCurrent $flow $settings $cameraIntent $moved;Check $true 'horizontal native rectangle and projected target agree'
$wrong=Clone $moved;$wrong.Spots[0].Button.X++
Reject {Assert-FgoPointFarmCameraCurrent $flow $settings $cameraIntent $wrong} 'projection'
$wrong=Clone $moved;$wrong.CameraRect[1]++
Reject {Assert-FgoPointFarmCameraCurrent $flow $settings $cameraIntent $wrong} 'vertical axis'
function Read-FgoPointMap{return $script:cameraReadMap}
function Read-FgoEventSnapshot{return $script:cameraUi}
$script:cameraReadMap=$moved;$script:cameraRecords=[Collections.Generic.List[object]]::new();$cameraRecord={param($n,$d)$script:cameraRecords.Add(@{name=$n;data=$d})}
Complete-FgoPointMapPending $flow $settings $cameraIntent {} $cameraRecord -Seconds 2
Check ($script:cameraRecords.Count -eq 1 -and $script:cameraRecords[0].data.inputSent -eq 0) 'saved camera move proves destination twice without sending'
$script:cameraReadMap=$cameraMap;$script:cameraRecords.Clear()
Reject {Complete-FgoPointFarmCamera $flow $settings $cameraIntent {} $cameraRecord -Seconds 1} 'unconfirmed'
Check ($script:cameraRecords.Count -eq 0) 'unchanged camera times out retaining intent'
$script:fakeSwipes=0
function Invoke-RestMethod{$script:fakeSwipes++;return @{deviceId='test';outcome='unknown'}}
Reject {Invoke-FgoPointFarmCamera $flow $settings $cameraMap $cameraChoice $script:cameraUi $plan {} $cameraRecord} 'delivery is uncertain'
Check ($script:fakeSwipes -eq 1 -and $script:cameraRecords.Count -eq 1 -and $script:cameraRecords[0].name -ceq 'point-map-input-attempt') 'uncertain swipe has one durable intent and no retry'
$script:cameraReadMap=$moved;$script:cameraRecords.Clear()
Complete-FgoPointMapPending $flow $settings $cameraIntent {} $cameraRecord -Seconds 2
Check ($script:fakeSwipes -eq 1 -and $script:cameraRecords.Count -eq 1) 'reconciliation confirms movement without a second transport call'
$offSettings=Clone $settings;$offSettings.farmBottomQuestWhilePointLocked=$false;$offSettings.farmBestPointEfficiencyWhilePointLocked=$true
$offSettings.pointEfficiency=@{basis='base-points-common-bonus';checkedAt='2026-11-13';quests=@(@{questId=94164103;name='【GUNMA巡り】癒やしの温泉女神様';ap=40;basePoints=11650;source='https://kamigame.jp/fgo/page/448681378452626835.html'})}
$offQuest=Clone $cameraQuest;$offQuest.QuestId=94164103;$offQuest.Name='【GUNMA巡り】癒やしの温泉女神様';$offQuest.Phase=0
$script:progress[94164103]=@{QuestId=94164103;Owner=42;Phase=0;ClearCount=0;ChallengeCount=0;Status=0}
$script:nativeGate.Candidates=@(@{SpotId=920700;Quest=$offQuest})
$offMap=Clone $cameraMap;$offSpot=$offMap.Spots[0];$offSpot.SpotId=920700;$offSpot.Name='青水旅館';$offSpot.Quests=@($offQuest)
$offSpot.Button.X=1661.25;$offSpot.Button.Left=1581.25;$offSpot.Button.Right=1741.25;$offSpot.Button.Y=617.5;$offSpot.Button.Top=537.5;$offSpot.Button.Bottom=697.5;$offSpot.Button.CenterVisible=$false;$offSpot.Button.FullyVisible=$false
$offChoice=Get-FgoPointFarmMapSelection $flow $offSettings $offMap $plan
Check ($offChoice.quest.QuestId -eq 94164103 -and -not $offChoice.spot.Button.CenterVisible) 'global uncleared target can be planned outside the viewport without authorizing a spot tap'
Reject {Assert-FgoEventMapSpotUncovered $offMap $offChoice $script:cameraUi} 'outside the verified viewport'
$offIntent=Get-FgoPointFarmCameraPlan $flow $offSettings $offMap $offChoice $script:cameraUi $plan
Check ($offIntent.action.x -eq 980 -and $offIntent.action.x2 -eq 780 -and $offIntent.selection.spot.SpotId -eq 920700) 'right-offscreen inn uses the same clear owned 200px background drag'
$offMoved=Clone $offMap;$offMoved.CameraRect[0]+=160
foreach($key in @('X','Left','Right')){$offMoved.Spots[0].Button[$key]-=200}
$offDestination=Assert-FgoPointFarmCameraCurrent $flow $offSettings $offIntent $offMoved
Check ($offDestination.spot.Button.X -eq 1461.25 -and -not $offDestination.spot.Button.CenterVisible) 'partial camera movement reconciles by native projection before another planned move'
$script:cameraReadMap=$offMoved;$script:cameraRecords.Clear()
Complete-FgoPointFarmCamera $flow $offSettings $offIntent {} $cameraRecord -Seconds 2
Check ($script:cameraRecords.Count -eq 1 -and $script:cameraRecords[0].data.inputSent -eq 0) 'offscreen saved move confirms twice without another transport call'
foreach($change in @({param($c)$c.spot.SpotId=920701},{param($c)$c.quest.QuestId=94164102},{param($c)$c.spot.Button.X=2400},{param($c)$c.spot.Button.Top=-1},{param($c)$c.spot.Button.Bottom=721})){$bad=Clone $offChoice;& $change $bad;Reject {Get-FgoPointFarmCameraPlan $flow $offSettings $offMap $bad $script:cameraUi $plan} 'Unsupported offscreen'}
$script:unlockSource=$null;$script:unlockReads=0;$script:changeUnlockRoot=$false
$reader|Add-Member ScriptMethod ReadPointFarmMainUnlock505 {param($owner)$script:unlockReads++;if($script:changeUnlockRoot -and $script:unlockReads -eq 2){$copy=$script:unlockSource|ConvertTo-Json -Depth 10|ConvertFrom-Json -AsHashtable;$copy.Root++;return $copy};return $script:unlockSource}
Check ($null -eq (Confirm-FgoPointFarmMainUnlocked $flow $settings $plan {}) -and $script:unlockReads -eq 1) 'locked main preserves farming context without an input'
$script:unlockSource=@{Root=10;ListRoot=11;Map=12;War=13;Spot=14;Info=15;Entity=16;Owner=42;Quest=$unlocked;Progress=@{QuestId=94164006;Owner=42;Phase=0;ClearCount=0;ChallengeCount=0;Status=0}}
$script:unlockReads=0;$retired=Confirm-FgoPointFarmMainUnlocked $flow $settings $plan {}
Check ($retired.inputSent -eq 0 -and $script:unlockReads -eq 2 -and $plan.gate.TouchType -eq 0) 'retirement proof requires two native observations without mutating context'
foreach($change in @({param($p)$p.source.Owner=43},{param($p)$p.source.Progress.ChallengeCount=1},{param($p)$p.source.Quest.TouchType=0},{param($p)$p.source.Quest.Name='another main'},{param($p)$p.source.Quest.Cost=5})){$bad=Clone $retired;& $change $bad;Reject {Assert-FgoPointFarmRetirementProof $plan $bad $target} 'Invalid|not the verified|quest changed'}
$script:unlockReads=0;$script:changeUnlockRoot=$true
Reject {Confirm-FgoPointFarmMainUnlocked $flow $settings $plan {}} 'source changed between observations'
@{status='passed';checks=$script:checks;gameInputs=0}|ConvertTo-Json
