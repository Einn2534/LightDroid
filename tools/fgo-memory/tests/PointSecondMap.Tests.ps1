#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent
$files=@('GuestMemory.cs','HostMemory.cs','RuntimeDiscovery.cs','SupportReader.cs','SupportMetadata.cs','RuntimeCatalog.cs','FlowReader.cs','FlowShop.cs','FlowQuest.cs','EventReader.cs','EventMapReader.cs','EventMapMissionReader.cs','EventPointFarmReader.cs')|ForEach-Object {Join-Path $lib $_}
Add-Type -Path ($files+@(Join-Path $PSScriptRoot 'PointFarmGateFixture.cs')+@(Join-Path $PSScriptRoot 'PointMapIdleFixture.cs'))
foreach($name in @('EventPolicy.ps1','EventNavigation.ps1','EventMapPolicy.ps1','EventListStorySkip.ps1','EventPointMap.ps1')){. (Join-Path $lib $name)}
$script:checks=0
function Check($ok,$why){if(-not $ok){throw "FAIL: $why"};$script:checks++}
function Reject([scriptblock]$body){try{& $body}catch{$script:checks++;return};throw 'Expected rejection'}
function Clone($v){$v|ConvertTo-Json -Depth 8|ConvertFrom-Json -AsHashtable}
[PointMapIdleFixture]::Run('second-valid');Check $true 'known second map accepted'
foreach($case in @('map','war','event','board-game','spot-moving','gimmick-moving','not-raid')){Reject {[PointMapIdleFixture]::Run($case)}}
foreach($case in @('valid','date','rows-valid')){$q=[PointFarmGateFixture]::Run('ninth-'+$case);Check ($q.QuestId -eq 94164009 -and $q.PhaseCount -eq 1 -and -not $q.Row.Button) 'exact ninth gate with no input row'}
foreach($case in @('info-id','entity-id','entity-link','war','war-source','spot','spot-link','war-link','phase','count','touch','display','type','after','source-spot','currency','cost','flags','release-type','release-event','release-value','name','null-name','info-type','rows-count','rows-duplicate','rows-quest','rows-type','rows-event','rows-points','rows-priority','rows-message','rows-previous')){Reject {[PointFarmGateFixture]::Run('ninth-'+$case)}}
$method=[FgoFlowReader].GetMethod('PointSecondMapFreeSpotMatches',[Reflection.BindingFlags]'NonPublic,Static')
$names=@('だるまを買いにいこう','こんにゃくとネギ','槍をスキーに連れていけ','癒やしの温泉女神様','青城の白いドラゴン','運動会の組分け会議');$old=@(920700,920701,920701,920700,920701,920702);$current=@(920717,920718,920718,920717,920718,920719)
for($i=0;$i -lt 6;$i++){
 $q=[FgoFlowReader+EventQuest]::new();$q.QuestId=94164100+$i;$q.WarId=9208;$q.Type=5;$q.AfterClear=3;$q.ConsumeType=1;$q.Cost=40;$q.Flags=549755813888;$q.PhaseCount=1;$q.TouchType=1;$q.DisplayType=1;$q.Name='【GUNMA巡り】'+$names[$i]
 Check ($method.Invoke($null,@($q,9209,$old[$i],$current[$i]))) 'exact free relocation accepted'
 foreach($key in @('QuestId','WarId','Type','AfterClear','ConsumeType','Cost','Flags','PhaseCount','TouchType','DisplayType','Name')){$saved=$q.$key;$q.$key=if($key -eq 'Name'){'別のフリー'}else{0};Check (-not $method.Invoke($null,@($q,9209,$old[$i],$current[$i]))) "free source mutation rejected $key";$q.$key=$saved}
 foreach($a in @(@($q,9208,$old[$i],$current[$i]),@($q,9209,920799,$current[$i]),@($q,9209,$old[$i],920799))){Check (-not $method.Invoke($null,$a)) 'other map or spot rejected'}
}
$gate=@{QuestId=94164009;WarId=9208;Name='';Phase=0;PhaseCount=1;Type=1;AfterClear=1;TouchType=0;DisplayType=2;Flags=2;Cost=0;ConsumeType=1;UnlockMessage="GUNMA温泉ポイント140,000以上獲得`n＆11月14日18時00分以降に開放"};$context=@{kind='point-farm-context';owner=42;gate=$gate};Assert-FgoPointFarmContextShape $context;Check $true 'exact ninth gate context accepted'
$map=@{Root=1;MapId=9209;WarId=9208;EventId=80639;InputEnabled=$true;LayerId=1;Spots=@(@{SpotId=920722;TouchType=1;DisplayType=1;LayerId=1;State='StateMapMain';Quests=@($gate)})}
$choice=Get-FgoPointMapSelection $map;Check ($choice.locked -and $choice.quest.QuestId -eq 94164009) 'second-map policy selects owned ninth gate'
$map.MapId=9210;Reject {Get-FgoPointMapSelection $map}
foreach($key in $gate.Keys){$bad=Clone $context;$bad.gate[$key]=if($key -in @('Name','UnlockMessage')){'変更'}else{-1};Reject {Assert-FgoPointFarmContextShape $bad}}
$hidden=[FgoFlowReader].GetMethod('HiddenPointEventUnnamedMainLabel',[Reflection.BindingFlags]'NonPublic,Static');Check ($hidden.Invoke($null,@('メインクエスト 第９話','',94164009,9208,0,2,1,1,0,1,[ulong]2))) 'ninth hidden title read only'
$dateOnly=Clone $context;$dateOnly.gate.UnlockMessage='11月14日18時00分に開放';Assert-FgoPointFarmContextShape $dateOnly;Check (Test-FgoEventPointGate $dateOnly.gate) 'observed ninth time-only condition retains AP farming policy'
$dateOnly.gate.UnlockMessage='11月15日18時00分に開放';Check (-not (Test-FgoEventPointGate $dateOnly.gate)) 'unverified date-only condition rejected';Reject {Assert-FgoPointFarmContextShape $dateOnly}
# Saved locked-ninth checkpoint can stop blocking the verified completed main.
. (Join-Path $lib 'SilverAp.ps1')
function Assert-FgoFlowReadTarget {}
function Read-FgoEventSnapshot {return @{Status='matched';Scene='TerminalSceneComponent';SceneState='Idle';SceneRoot=60}}
function Read-FgoEventProgress {
 $script:ninthReads++
 $value=Clone $script:ninthProgress
 if($script:ninthChanged -and $script:ninthReads -eq 2){$value.ChallengeCount++}
 return $value
}
$context.processIdentity='previous-process-505'
$settings=@{pointMapNavigation=$true;navigationType='list';expectedEvent=@{warId=9208;eventId=80639;name='event'}}
$target=@{versionCode=506;deviceId='test';hostPid=10;hostStartedAt='2026-11-29T03:00:00+09:00';guestPid=11;guestStartTicks='22'}
$reader=[pscustomobject]@{}
$reader|Add-Member ScriptMethod ReadEventTarget {return @{WarId=9208;EventId=80639;Name='event';StartedAt=1;EndedAt=[long]::MaxValue}}
$reader|Add-Member ScriptMethod ReadSilverApInventory {return @{Owner=42;Silver=10;Gold=10;Bronze=10;BlueBronze=1;Stone=2;MaxAp=150;CarryAp=0;RecoverAt=1000}}
$flow=@{target=$target;reader=$reader}
$script:ninthReads=0;$script:ninthChanged=$false
$script:ninthProgress=@{QuestId=94164009;Owner=42;Entity=90;Phase=1;ClearCount=1;ChallengeCount=1;Status=0}
$proof=Confirm-FgoCompletedPointNinthMain $flow $settings $context
Check ($script:ninthReads -eq 2 -and $proof.inputSent -eq 0 -and $proof.source.Progress.Phase -eq 1) 'two current owned observations retire locked ninth from an older process'
foreach($change in @({param($v)$v.inputSent=1},{param($v)$v.previousProcessIdentity='foreign'},{param($v)$v.processIdentity='foreign'},{param($v)$v.source.Root=0},{param($v)$v.source.Progress.Owner=43},{param($v)$v.source.Progress.QuestId=94164010},{param($v)$v.source.Progress.Entity=0},{param($v)$v.source.Progress.Status=16})){
 $bad=Clone $proof;& $change $bad;Reject {Assert-FgoPointFarmRetirementProof $context $bad $target}
}
$script:ninthReads=0;$script:ninthChanged=$true
Reject {Confirm-FgoCompletedPointNinthMain $flow $settings $context}
$script:ninthReads=0;$script:ninthChanged=$false
$script:ninthProgress.Phase=0;$script:ninthProgress.ClearCount=0
Check ($null -eq (Confirm-FgoCompletedPointNinthMain $flow $settings $context)) 'unfinished ninth retains its farming checkpoint'
$nativeMap=[FgoFlowReader+EventMap]::new();$nativeMap.WarId=9208;$nativeMap.EventId=80639;$nativeMap.MapId=9209;$nativeMap.LayerId=1
$nativeSpot=[FgoFlowReader+EventMapSpot]::new();$nativeSpot.SpotId=920715;$nativeSpot.LayerId=1;$nativeSpot.State='StateMapMain'
$nativeQuest=[FgoFlowReader+EventQuest]::new();$nativeQuest.QuestId=94164604;$nativeQuest.WarId=9208;$nativeQuest.Name='青水キメラの群れ ぷに滅戦';$nativeQuest.Type=1;$nativeQuest.AfterClear=1;$nativeQuest.Phase=1;$nativeQuest.PhaseCount=1;$nativeQuest.Flags=562949953421312
$nativeSpot.Quests.Add($nativeQuest)
$nativeFocus=[FgoFlowReader].GetMethod('PointCompletedRaidFocusMatches',[Reflection.BindingFlags]'NonPublic,Static')
Check ($nativeFocus.Invoke($null,@($nativeMap,$nativeSpot))) 'completed hidden raid focus permits other map spots'
$nativeQuest.Phase=0;Check (-not $nativeFocus.Invoke($null,@($nativeMap,$nativeSpot))) 'an uncleared raid focus stays blocked';$nativeQuest.Phase=1
$nativeSpot.SpotId=920716;Check (-not $nativeFocus.Invoke($null,@($nativeMap,$nativeSpot))) 'foreign hidden focus stays blocked'
"PASS: $script:checks second-map checks; game inputs0"
