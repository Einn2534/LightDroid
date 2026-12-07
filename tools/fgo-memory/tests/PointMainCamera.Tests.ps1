#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent
foreach($name in @('EventPolicy.ps1','EventNavigation.ps1','EventMapPolicy.ps1','EventListStorySkip.ps1','EventPointMap.ps1')){. (Join-Path $lib $name)}
$script:checks=0
function Check($x,$why){if(-not $x){throw "FAIL: $why"};$script:checks++}
function Reject([scriptblock]$body,$pattern){try{& $body}catch{Check ($_.Exception.GetBaseException().Message -match $pattern) $_.Exception.Message;return};throw "Expected $pattern"}
function Clone($x){$x|ConvertTo-Json -Depth 14|ConvertFrom-Json -AsHashtable}
function Assert-FgoPointMapRuntime{}
function Assert-FgoFlowInputTarget{}
$target=@{deviceId='test';versionCode=505;hostPid=10;hostStartedAt='2026-11-13T20:00:00+09:00';guestPid=20;guestStartTicks=30}
$settings=@{pointMapNavigation=$true;expectedEvent=@{warId=9208;eventId=80639};navigationType='list'}
$script:progress=@{QuestId=94164006;Owner=42;Phase=0;ClearCount=0;ChallengeCount=0;Status=0}
$script:inventory=@{Owner=42;MaxAp=150;CarryAp=0;RecoverAt=1000;Silver=10;Gold=170;Bronze=28;BlueBronze=1;Stone=273}
$reader=[pscustomobject]@{};$reader|Add-Member ScriptMethod ReadSilverApInventory {return $script:inventory.Clone()}
$flow=@{reader=$reader;target=$target}
function Read-FgoEventProgress{return $script:progress}
$q=@{QuestId=94164006;WarId=9208;Name='第６話 わけありダンジョン';Phase=0;PhaseCount=2;Type=1;AfterClear=1;TouchType=1;DisplayType=1;Flags=2;Cost=0;ConsumeType=1;Row=@{Info=100;Entity=101};Chapter=0;Priority=1}
$button=@{Address=102;Panel=103;Type='UISprite';Text='spot_920702';Width=128;Height=128;Depth=3;PanelDepth=2;X=140.0;Y=7.5;Left=60.0;Right=220.0;Top=-72.5;Bottom=87.5;CenterVisible=$false;FullyVisible=$false;GeometrySupportsInput=$true}
$spot=@{Address=104;Info=105;Entity=106;StateManager=107;StateMachine=108;CurrentState=109;ClickRoot=110;SpotId=920702;LayerId=1;Name='廃校舎';State='StateMapMain';Next=$true;TouchType=1;DisplayType=1;QuestCount=1;Button=$button;Quests=@($q)}
$map=@{Root=1;ListRoot=2;Map=3;Camera=4;CameraObject=5;Fsm=6;MapInfo=7;MapEntity=8;FocusSpot=0;WarId=9208;EventId=80639;MapId=9208;LayerId=1;State='Map Touch Enable';InputEnabled=$true;ListInputEnabled=$false;CameraRect=@(-392.0,-462.0,1024.0,576.0);Viewport=@{Left=0;Top=0;Right=1280;Bottom=720;PanelDepth=2};Spots=@($spot)}
$ui=@{Status='matched';Scene='TerminalSceneComponent';SceneState='Idle';SceneRoot=1;SceneChanging=$false;Widgets=@()}
$choice=Get-FgoPointMapSelection $map;$intent=Get-FgoPointMainCameraPlan $flow $settings $map $choice $ui
Check ($intent.action.x -eq 980 -and $intent.action.y -eq 180 -and $intent.action.x2 -eq 980 -and $intent.action.y2 -eq 380) 'native top-clipped school produces a clear vertical background path'
Reject {Assert-FgoEventMapSpotUncovered $map $choice $ui} 'outside the verified viewport'
$moved=Clone $map;$moved.CameraRect[1]+=160
foreach($key in @('Y','Top','Bottom')){$moved.Spots[0].Button[$key]+=200}
$moved.Spots[0].Button.FullyVisible=$true;$moved.Spots[0].Button.CenterVisible=$true
$done=Assert-FgoPointMainCameraCurrent $flow $settings $intent $moved
Check ($done.spot.Button.Y -eq 207.5) 'vertical delta matches native projection'
Check ($null -eq (Get-FgoPointMainCameraPlan $flow $settings $moved $done $ui)) 'fully visible uncovered main needs no more camera movement'
foreach($change in @({param($x)$x.CameraRect[0]+=1},{param($x)$x.CameraRect[2]+=1},{param($x)$x.Spots[0].Button.Y+=3},{param($x)$x.Spots[0].Button.Address++},{param($x)$x.Spots[0].Quests[0].Name='changed'})){$bad=Clone $moved;& $change $bad;Reject {Assert-FgoPointMainCameraCurrent $flow $settings $intent $bad} 'axis|scale|projection|surface|quest changed'}
foreach($change in @({param($x)$x.selection.quest.QuestId++},{param($x)$x.selection.spot.SpotId=920703},{param($x)$x.before.ChallengeCount++},{param($x)$x.action.y2=400},{param($x)$x.action.x2=800},{param($x)$x.inventory.Owner=43})){$bad=Clone $intent;& $change $bad;Reject {Assert-FgoPointMainCameraIntent $flow $settings $bad} 'Unsupported|may have started|Invalid'}
$blocked=Clone $ui;$blocked.Widgets=@(@{PanelDepth=50;Type='UISprite';Text='modal';Left=0;Right=1280;Top=0;Bottom=720})
Reject {Get-FgoPointMainCameraPlan $flow $settings $map $choice $blocked} 'No clear owned'
$phase2=Clone $map;$phase2.Spots[0].SpotId=920703;$phase2.Spots[0].Quests[0].Phase=1;$script:progress.Phase=1;$script:progress.ChallengeCount=1
Check ((Get-FgoPointMainCameraPlan $flow $settings $phase2 (Get-FgoPointMapSelection $phase2) $ui).selection.quest.Phase -eq 1) 'second story phase is scoped to its verified cave spot'
$script:progress.Phase=0;$script:progress.ChallengeCount=0
$script:readMap=$map;$script:fakeInputs=0;$script:records=[Collections.Generic.List[object]]::new();$record={param($n,$d)$script:records.Add(@{name=$n;data=$d})}
function Read-FgoPointMap{return $script:readMap}
function Read-FgoEventSnapshot{return $ui}
function Invoke-RestMethod{$script:fakeInputs++;return @{deviceId='test';outcome='unknown'}}
Reject {Invoke-FgoPointMainCamera $flow $settings $map $choice $ui {} $record} 'delivery is uncertain'
Check ($script:fakeInputs -eq 1 -and $script:records.Count -eq 1 -and $script:records[0].name -ceq 'point-map-input-attempt') 'unknown delivery keeps one durable intent and never retries'
$script:readMap=$moved;$script:records.Clear()
Complete-FgoPointMapPending $flow $settings $intent {} $record -Seconds 2
Check ($script:fakeInputs -eq 1 -and $script:records.Count -eq 1 -and $script:records[0].data.kind -ceq 'main-camera') 'saved main move confirms twice without a second transport call'
$script:readMap=$map;$script:records.Clear()
Reject {Complete-FgoPointMainCamera $flow $settings $intent {} $record -Seconds 1} 'unconfirmed'
Check ($script:records.Count -eq 0) 'no movement retains pending intent'
$script:readMap=$moved;$script:inventory.RecoverAt++
Reject {Complete-FgoPointMainCamera $flow $settings $intent {} $record -Seconds 1} 'AP or owner changed'
$ninth=Clone $map;$ninth.MapId=9209;$ninth.Spots[0].SpotId=920722;$nq=$ninth.Spots[0].Quests[0];$nq.QuestId=94164009;$nq.Name='';$nq.PhaseCount=1;$nq.TouchType=0;$nq.DisplayType=2;$script:progress.QuestId=94164009
$nchoice=Get-FgoPointMapSelection $ninth;Check ($nchoice.locked -and (Test-FgoPointNinthCameraTarget $ninth $nchoice)) 'exact locked ninth gate gets navigation only'
$nplan=Get-FgoPointMainCameraPlan $flow $settings $ninth $nchoice $ui;Check ($nplan.action.y2-$nplan.action.y -eq 200) 'locked ninth clipping uses same bounded background path'
foreach($change in @({param($m)$m.MapId=9208},{param($m)$m.Spots[0].SpotId=920721},{param($m)$m.Spots[0].Quests[0].Name='unknown'},{param($m)$m.Spots[0].Quests[0].TouchType=1},{param($m)$m.Spots[0].Quests[0].PhaseCount=2})){$bad=Clone $ninth;& $change $bad;Check (-not (Test-FgoPointNinthCameraTarget $bad @{quest=$bad.Spots[0].Quests[0];spot=$bad.Spots[0]})) 'other locked profiles do not get new camera support'}
$bad=Clone $nplan;$bad.before.ChallengeCount=1;Reject {Assert-FgoPointMainCameraIntent $flow $settings $bad} 'may have started'
foreach($file in @('EventPointMainCamera.ps1','EventPointMap.ps1')){$t=$null;$e=$null;$null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $lib $file),[ref]$t,[ref]$e);Check (-not $e) 'parse'}
@{status='passed';checks=$script:checks;gameInputs=0}|ConvertTo-Json
