#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent
foreach($name in @('EventPolicy.ps1','EventNavigation.ps1','EventMapPolicy.ps1','EventListStorySkip.ps1','EventPointMap.ps1')){. (Join-Path $lib $name)}
$script:checks=0
function Check($x,$why){if(-not $x){throw "FAIL: $why"};$script:checks++}
function Reject([scriptblock]$body){try{& $body}catch{$script:checks++;return};throw 'Expected rejection'}
function Clone($x){$x|ConvertTo-Json -Depth 15|ConvertFrom-Json -AsHashtable}
function Assert-FgoPointMapRuntime{}
function Assert-FgoPointFarmContext{}
$target=@{deviceId='test';versionCode=505;hostPid=10;hostStartedAt='2026-11-14T01:00:00+09:00';guestPid=20;guestStartTicks=30};$settings=@{pointMapNavigation=$true;expectedEvent=@{warId=9208;eventId=80639};navigationType='list'}
$progress=@{QuestId=94164105;Owner=42;Phase=0;ClearCount=0;ChallengeCount=0;Status=0};$inventory=@{Owner=42;MaxAp=150;CarryAp=0;RecoverAt=1000;Silver=9;Gold=170;Bronze=28;BlueBronze=1;Stone=276}
function Read-FgoEventProgress{return $progress}
$reader=[pscustomobject]@{};$reader|Add-Member ScriptMethod ReadSilverApInventory {return $inventory};$flow=@{reader=$reader;target=$target}
$gate=@{QuestId=94164009;WarId=9208;Name='';Phase=0;PhaseCount=1;Type=1;AfterClear=1;TouchType=0;DisplayType=2;Flags=2;Cost=0;ConsumeType=1;UnlockMessage="GUNMA温泉ポイント140,000以上獲得`n＆11月14日18時00分以降に開放"};$context=@{kind='point-farm-context';owner=42;gate=$gate;processIdentity=(Get-FgoEventStoryProcessIdentity $target)}
$q=@{QuestId=94164105;WarId=9208;Name='【GUNMA巡り】運動会の組分け会議';Phase=0;PhaseCount=1;Type=5;AfterClear=3;TouchType=1;DisplayType=1;Flags=[ulong]549755813888;Cost=40;ConsumeType=1;Row=@{Info=100;Entity=101}}
$button=@{Address=102;Panel=103;Type='UISprite';Text='spot_920719';Width=128;Height=128;Depth=3;PanelDepth=2;X=-272.5;Y=-237.5;Left=-352.5;Right=-192.5;Top=-317.5;Bottom=-157.5;CenterVisible=$false;FullyVisible=$false;GeometrySupportsInput=$true}
$spot=@{Address=104;Info=105;Entity=106;StateManager=107;StateMachine=108;CurrentState=109;ClickRoot=110;SpotId=920719;LayerId=1;Name='廃校舎';State='StateMapMain';Next=$true;TouchType=1;DisplayType=1;QuestCount=1;Button=$button}
$map=@{Root=1;ListRoot=2;Map=3;Camera=4;CameraObject=5;Fsm=6;MapInfo=7;MapEntity=8;FocusSpot=0;WarId=9208;EventId=80639;MapId=9209;LayerId=1;State='Map Touch Enable';InputEnabled=$true;ListInputEnabled=$false;CameraRect=@(-62.0,-962.0,1024.0,576.0);Viewport=@{Left=0;Top=0;Right=1280;Bottom=720;PanelDepth=2};Spots=@($spot)}
$ui=@{Status='matched';Scene='TerminalSceneComponent';SceneState='Idle';SceneRoot=1;SceneChanging=$false;Widgets=@()};$choice=@{quest=$q;spot=$spot;locked=$false}
$plan=Get-FgoPointFarmCameraPlan $flow $settings $map $choice $ui $context
Check ($plan.action.y2-$plan.action.y -eq 200 -and $plan.action.x2 -eq $plan.action.x) 'top clipping chooses downward background movement'
$moved=Clone $map;$moved.CameraRect[1]+=160;$next=Clone $choice;foreach($key in @('Y','Top','Bottom')){$next.spot.Button[$key]+=200};Assert-FgoPointSecondCameraGeometry $plan $moved $next;Check $true 'signed native projection accepted'
foreach($change in @({param($m,$c)$m.CameraRect[0]+=1},{param($m,$c)$m.CameraRect[2]+=1},{param($m,$c)$c.spot.Button.Top+=3})){ $m=Clone $moved;$c=Clone $next;& $change $m $c;Reject {Assert-FgoPointSecondCameraGeometry $plan $m $c}}
$left=Clone $choice;foreach($k in @('Y','Top','Bottom')){$left.spot.Button[$k]+=400};$leftPlan=Get-FgoPointFarmCameraPlan $flow $settings $map $left $ui $context;Check ($leftPlan.action.x2-$leftPlan.action.x -eq 200) 'left clipping chooses rightward background movement'
$blocked=Clone $ui;$blocked.Widgets=@(@{PanelDepth=50;Type='UISprite';Text='modal';Left=0;Right=1280;Top=0;Bottom=720});Reject {Get-FgoPointFarmCameraPlan $flow $settings $map $choice $blocked $context}
foreach($change in @({param($s)$s.source.MapId=9208},{param($s)$s.selection.quest.QuestId=94164106},{param($s)$s.selection.spot.SpotId=920702},{param($s)$s.processIdentity='old'},{param($s)$s.inventory.Owner=43},{param($s)$s.action.y2+=10},{param($s)$s.action.x2+=200},{param($s)$s.before.Status=16},{param($s)$s.selection.quest.Flags=2})){$bad=Clone $plan;& $change $bad;Reject {Assert-FgoPointSecondCameraIntent $flow $settings $bad}}
"PASS: $script:checks second-camera checks; no inputs"
