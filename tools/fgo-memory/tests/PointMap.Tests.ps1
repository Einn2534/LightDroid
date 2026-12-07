#requires -Version 7
$ErrorActionPreference='Stop'
$lib=Split-Path $PSScriptRoot -Parent;$repo=Split-Path (Split-Path $lib -Parent) -Parent
$sources=@('GuestMemory.cs','HostMemory.cs','RuntimeDiscovery.cs','SupportReader.cs','SupportMetadata.cs','RuntimeCatalog.cs','FlowReader.cs','FlowShop.cs','FlowQuest.cs','EventReader.cs','EventMapReader.cs','EventMapIoriPartyReader.cs','EventPointNpRewardReader.cs','EventPointFarmReader.cs','EventMapMissionReader.cs')|ForEach-Object {Join-Path $lib $_}
Add-Type -Path ($sources+@(Join-Path $PSScriptRoot 'PointMapIdleFixture.cs')+@(Join-Path $PSScriptRoot 'PointPhaseSpotFixture.cs')+@(Join-Path $PSScriptRoot 'PointEntryGrantFixture.cs'))
foreach($file in @('EventPolicy.ps1','EventNavigation.ps1','EventMapPolicy.ps1','EventMapListReturn.ps1','EventListStorySkip.ps1','EventPointMap.ps1')){. (Join-Path $lib $file)}
$script:checks=0
function Check($ok,$why){if(-not $ok){throw "FAIL: $why"};$script:checks++}
function Reject([scriptblock]$body,$pattern){try{& $body}catch{Check ($_.Exception.GetBaseException().Message -match $pattern) "wrong rejection: $($_.Exception.GetBaseException().Message)";return};throw "Expected rejection: $pattern (caller line $((Get-PSCallStack)[1].ScriptLineNumber))"}
function Clone-Point($value){$value|ConvertTo-Json -Depth 12|ConvertFrom-Json -AsHashtable}
[PointMapIdleFixture]::Run('valid');Check $true 'idle known map accepted'
$hiddenTitle=[FgoFlowReader].GetMethod('HiddenPointEventQuestLabel',[Reflection.BindingFlags]'NonPublic,Static')
$titleArgs=@('メインクエスト 第３話','第３話 ぬるぬる地獄スイミング',9208,0,2,1,1)
Check ($hiddenTitle.Invoke($null,$titleArgs)) 'locked chapter title matches the exact source chapter'
$unnamedTitle=[FgoFlowReader].GetMethod('HiddenPointEventUnnamedMainLabel',[Reflection.BindingFlags]'NonPublic,Static')
$unnamedArgs=@('メインクエスト 第６話','',94164006,9208,0,2,1,1,0,2,[ulong]2)
Check ($unnamedTitle.Invoke($null,$unnamedArgs)) 'exact unnamed locked sixth-main row can expose its condition without a button'
foreach($mutation in @(@(0,'メインクエスト 第７話'),@(1,'第６話 別の題名'),@(1,$null),@(2,94164007),@(3,9206),@(4,1),@(5,1),@(6,5),@(7,3),@(8,1),@(9,3),@(10,[ulong]4))){$a=$unnamedArgs.Clone();$a[$mutation[0]]=$mutation[1];Check (-not $unnamedTitle.Invoke($null,$a)) 'foreign/playable/unknown unnamed row is still rejected'}
foreach($mutation in @(@(0,'メインクエスト 第４話'),@(1,'第４話 別の話'),@(1,'第０話 未知'),@(2,9206),@(3,1),@(4,1),@(5,5),@(6,3))){
 $a=$titleArgs.Clone();$a[$mutation[0]]=$mutation[1]
 Check (-not $hiddenTitle.Invoke($null,$a)) 'wrong chapter or playable/foreign row cannot use a concealed main title'
}
[PointEntryGrantFixture]::Run('valid');Check $true 'owned loaded entry grant with exact acquisition callback accepted'
[PointEntryGrantFixture]::Run('valid-secondary');Check $true 'exact second entry grant id and kind accepted'
[PointEntryGrantFixture]::Run('valid-raid-finale');Check $true 'exact raid finale grant id and kind accepted'
$finaleProgress=@{QuestId=94164604;Owner=42;Entity=61;Phase=1;ClearCount=1;ChallengeCount=1;Status=0}
$finaleGrant=@{ServantId=9809900}
Assert-FgoPointEntryGrantProgress @{versionCode=506} $finaleGrant $finaleProgress @{Owner=42}
Check $true 'raid finale grant requires own verified first clear'
Reject {Assert-FgoPointEntryGrantProgress @{versionCode=505} $finaleGrant $finaleProgress @{Owner=42}} 'Raid finale'
Reject {Assert-FgoPointEntryGrantProgress @{versionCode=506} $finaleGrant $finaleProgress @{Owner=43}} 'owners disagree'
$priorMain=Clone-Point $finaleProgress;$priorMain.QuestId=94164001
Reject {Assert-FgoPointEntryGrantProgress @{versionCode=506} $finaleGrant $priorMain @{Owner=42}} 'Raid finale'
[PointEntryGrantFixture]::Run('np-valid');Check $true 'fifth-main NP copy705501 type12 has the owned completion'
foreach($case in @('action-type','list-type','state-type','delegate-type','closure-type','slot','servant','kind','count','loading','play-request','finished','skip','command-code','no-callback','owner','no-return')){Reject {[PointEntryGrantFixture]::Run('np-'+$case)} '.'}
Reject {[PointEntryGrantFixture]::Run('secondary-kind')} 'Unsupported'
$joinText="松永久秀は`n『ぐだぐだぷにぷにウォーズ！』の`nイベント期間限定で加入します。`n`nイベントで特定のクエストをクリアすることで`n正式加入となります。"
$joinTitle='～仮加入状態のサーヴァントについて～'
$joinValidator=[FgoFlowReader].GetMethod('ValidatePointEntryJoinContents',[Reflection.BindingFlags]'NonPublic,Static')
$null=$joinValidator.Invoke($null,@($joinTitle,$joinText,705500));Check $true 'native exact branded temporary join contents accepted'
foreach($message in @('',$joinText.Replace('松永久秀','別のサーヴァント'),$joinText.Replace('ぐだぐだぷにぷにウォーズ！','別のイベント'),$joinText.Replace('正式加入となります。',''),($joinText+'聖晶石を使用します'))){Reject {$null=$joinValidator.Invoke($null,@($joinTitle,$message,705500))} 'Unsupported'}
Reject {$null=$joinValidator.Invoke($null,@('別の確認',$joinText,705500))} 'Unsupported'
Reject {$null=$joinValidator.Invoke($null,@($joinTitle,$joinText,705501))} 'Unsupported'
foreach($case in @('action-type','list-type','state-type','delegate-type','closure-type','slot','wait-dialog','servant','kind','count','loading','play-request','finished','skip','command-code','no-callback','owner','no-return')){Reject {[PointEntryGrantFixture]::Run($case)} '.'}
foreach($case in @('war','event','map','not-raid','board-game','spot-type','gimmick-type','spot-moving','gimmick-moving','null-manager','null-list','bad-list-type','bad-array','negative-count','too-many')){Reject {[PointMapIdleFixture]::Run($case)} '.'}
Check ([PointPhaseSpotFixture]::Run('valid')) 'phase detail proves the current spot differs from initial spot'
Check ([PointPhaseSpotFixture]::Run('story-valid')) 'zero AP story-only fifth main relocates to canonical phase2 spot'
Check ([PointPhaseSpotFixture]::Run('seventh-valid')) 'completed seventh battle flag permits only its verified zero-AP second-phase relocation'
foreach($case in @('uncompleted','future-flag','first-spot','more-flags','first-cost','second-cost','name')){$rejected=$false;try{$rejected=-not [PointPhaseSpotFixture]::Run('seventh-'+$case)}catch{$rejected=$true};Check $rejected "reject seventh phase mutation $case"}
foreach($case in @('cost','base-cost','mixed-quest','mixed-phase','plain-phase','raid-phase','destination')){$rejected=$false;try{$rejected=-not [PointPhaseSpotFixture]::Run('story-'+$case)}catch{$rejected=$true};Check $rejected "reject story-only relocation mutation $case"}
foreach($case in @('war','event','spot-argument','quest-info-id','completed-negative','completed-final','count-mismatch','quest-type','repeatable','quest-currency','quest-cost','quest-raid-flag','info-spot','info-war','war-owner','spot-list','phase-count','phase-quest','phase-duplicate','phase-range','detail-missing','detail-quest','detail-phase','detail-currency','detail-cost','detail-raid-flag','detail-zero-spot','initial-spot','destination')){
 $rejected=$false;try{$rejected=-not [PointPhaseSpotFixture]::Run($case)}catch{$rejected=$true};Check $rejected "reject phase-source mutation $case"
}
$q=@{QuestId=94164001;WarId=9208;Name='Main';Phase=0;PhaseCount=2;Type=1;AfterClear=1;TouchType=1;DisplayType=1;Flags=0;ConsumeType=1;Cost=5;Chapter=0;Priority=1;Row=@{Info=30;Entity=31}}
$spot=@{SpotId=920700;LayerId=0;TouchType=1;DisplayType=1;State='StateMapMain';Quests=@($q);Next=$true;Button=@{FullyVisible=$true}}
$map=@{Root=10;WarId=9208;EventId=80639;MapId=9208;LayerId=0;InputEnabled=$true;Spots=@($spot)}
$choice=Get-FgoPointMapSelection $map;Check ($choice.quest.QuestId -eq 94164001 -and $choice.spot.SpotId -eq 920700) 'main and unique owning spot'
$locked=Clone-Point $map;$locked.Spots[0].Quests[0].TouchType=0;$locked.Spots[0].Quests[0].DisplayType=2
Check ((Get-FgoPointMapSelection $locked).locked) 'locked main can open list to read actual unlock text'
$hidden=Clone-Point $map;$hidden.Spots[0].Quests[0].TouchType=0;$hidden.Spots[0].Quests[0].DisplayType=0
Check ($null -eq (Get-FgoPointMapSelection $hidden)) 'hidden main is never selected'
$raid=Clone-Point $map;$raid.Spots[0].Quests[0].Flags=4
Check ($null -eq (Get-FgoPointMapSelection $raid)) 'raid/restricted flags cannot authorize ordinary main input'
$duplicate=Clone-Point $map;$duplicate.Spots+=Clone-Point $spot
Reject {Get-FgoPointMapSelection $duplicate} 'ambiguous|unique spot'
$wrong=Clone-Point $map;$wrong.EventId=80632
Reject {Get-FgoPointMapSelection $wrong} 'not ready'

$target=@{versionCode=505;deviceId='test';hostPid=10;hostStartedAt='2026-11-13T03:00:00+09:00';guestPid=11;guestStartTicks='22'}
$settings=@{pointMapNavigation=$true;navigationType='list';expectedEvent=@{warId=9208;eventId=80639;name='event'}}
$reader=[pscustomobject]@{}
$reader|Add-Member ScriptMethod ReadPointMapTerminal505 {return $this.ReadEventTerminal()}
$reader|Add-Member ScriptMethod ReadEventTarget {param($w,$e)return @{WarId=9208;EventId=80639;Name='event';Banner='event_war_80618';StartedAt=1;EndedAt=[long]::MaxValue}}
$reader|Add-Member ScriptMethod ReadEventMapQuestList {return $script:terminal}
$reader|Add-Member ScriptMethod ReadSilverApInventory {return @{Owner=42;Silver=$script:silver;Gold=167;Bronze=23;BlueBronze=1;Stone=270;MaxAp=150;CarryAp=0;RecoverAt=1000}}
$flow=@{target=$target;reader=$reader}
function Assert-FgoFlowReadTarget{}
Assert-FgoPointMapRuntime $flow $settings;Check $true 'known runtime accepted'
$target506=Clone-Point $target;$target506.versionCode=506
Assert-FgoPointMapRuntime @{target=$target506;reader=$reader} $settings
Check $true 'build 506 accepts the same owned point event'
$reader|Add-Member ScriptMethod ReadEventSetup {return @{Root=50;Setup=51;QuestId=94164003;Phase=1}}
$reader|Add-Member ScriptMethod N {param($a,$field)if($a -ne 50 -or $field -cne 'menuKind'){throw 'Unexpected party read'};return 5}
$script:npcReady=$false;$script:npcRoot=50
$reader|Add-Member ScriptMethod ReadPointNpcParty505 {return @{Root=$script:npcRoot;Setup=51;QuestId=94164003;Phase=1;EventId=80639;Ready=$script:npcReady}}
Reject {Assert-FgoPointMapPartySupported $flow $settings @{QuestId=94164003;Phase=0}} 'Unsupported point-event NPC party'
$script:npcReady=$true
Assert-FgoPointMapPartySupported $flow $settings @{QuestId=94164003;Phase=0};Check $true 'verified required NPC deck can proceed'
$script:npcRoot=51
Reject {Assert-FgoPointMapPartySupported $flow $settings @{QuestId=94164003;Phase=0}} 'Unsupported point-event NPC party'
Assert-FgoPointMapPartySupported $flow $settings $q;Check $true 'verified earlier main is outside the unsupported third-main party gate'
foreach($message in @('Scene is changing','Story scene is changing','Flow state changed during read','Flow changed before snapshot validation','Pointer outside supported user address space','Event map camera transform disagrees','Event map quest list is not ready')){
 $script:observationReads=0
 $v=Read-FgoPointMapObservation {$script:observationReads++;if($script:observationReads -eq 1){throw $message};return 42} {}
 Check ($v -eq 42 -and $script:observationReads -eq 2) 'read-only entry observation settles known torn source'
}
$script:observationReads=0
Reject {Read-FgoPointMapObservation {$script:observationReads++;throw 'Unsupported entry profile'} {}} 'Unsupported'
Check ($script:observationReads -eq 1) 'unsupported entry source is not retried'
Reject {Read-FgoPointMapObservation {throw 'SHOULD NOT READ'} {throw 'STOP'}} 'STOP'
foreach($version in @(503,504,507)){$bad=Clone-Point $target;$bad.versionCode=$version;Reject {Assert-FgoPointMapRuntime @{target=$bad} $settings} 'Unsupported'}
$badSettings=Clone-Point $settings;$badSettings.expectedEvent.eventId=80632
Reject {Assert-FgoPointMapRuntime $flow $badSettings} 'Unsupported'
$before=@{QuestId=94164001;Owner=42;Phase=0;ClearCount=0;ChallengeCount=0;Status=0}
$saved=@{kind='spot';warId=9208;eventId=80639;processIdentity=(Get-FgoEventStoryProcessIdentity $target);map=@{Root=10;WarId=9208;EventId=80639};selection=@{quest=$q};before=$before}
$script:terminal=@{Terminal=@{Root=10;Manager=20;InputEnabled=$true};WarId=9208;EventId=80639;Quests=@($q)}
$script:progress=Clone-Point $before
function Read-FgoEventProgress{return $script:progress}
function Send-FgoFlowTap{throw 'NO GAME INPUT IN TESTS'}
$script:records=[Collections.Generic.List[object]]::new();$record={param($n,$d)$script:records.Add(@{name=$n;data=$d})}
$result=Complete-FgoPointMapPending $flow $settings $saved {} $record -Seconds 2
Check ($result.Quests[0].QuestId -eq 94164001 -and $script:records.Count -eq 1 -and $script:records[0].data.inputSent -eq 0) 'restart reconciles owned list twice without replay'
$badSaved=Clone-Point $saved;$badSaved.processIdentity+='changed'
Reject {Complete-FgoPointMapPending $flow $settings $badSaved {} $record -Seconds 1} 'another process'
$script:progress.Owner=43
Reject {Complete-FgoPointMapPending $flow $settings $saved {} $record -Seconds 1} 'Quest progressed'
$script:progress=Clone-Point $before
Reject {Complete-FgoPointMapPending $flow $settings $saved {throw 'STOP'} $record -Seconds 1} 'STOP'
$script:terminal.EventId=80632
Reject {Complete-FgoPointMapPending $flow $settings $saved {} $record -Seconds 1} 'unconfirmed'
$reader|Add-Member ScriptMethod ReadEventTerminal {
 $script:terminalReads++
 if($script:terminalFailure){throw $script:terminalFailure}
 if($script:tearFirst -and $script:terminalReads -eq 1){throw 'Event map quest list is not ready'}
 return $script:terminal
}
$reader|Add-Member ScriptMethod ReadPointEventMap505 {return @{InputEnabled=$true;ListInputEnabled=$false;Root=10;Map=60;MapId=9208}}
$script:terminal.EventId=80639;$script:terminalReads=0;$script:tearFirst=$true;$script:terminalFailure=$null;$script:records.Clear()
$entrance=@{kind='entrance';warId=9208;eventId=80639;homeRoot=9;banner='event_war_80618';processIdentity=(Get-FgoEventStoryProcessIdentity $target)}
$null=Complete-FgoPointMapPending $flow $settings $entrance {} $record -Seconds 3
Check ($script:terminalReads -eq 3 -and $script:records.Count -eq 1 -and $script:records[0].data.inputSent -eq 0) 'pending entrance waits through one torn frame then confirms two map reads without replay'
$bad=Clone-Point $entrance;$bad.banner='event_war_other'
Reject {Complete-FgoPointMapPending $flow $settings $bad {} $record -Seconds 1} 'matching live banner'
$script:terminalFailure='Unsupported terminal layout';$script:records.Clear()
Reject {Complete-FgoPointMapPending $flow $settings $entrance {} $record -Seconds 1} 'Unsupported terminal'
Check ($script:records.Count -eq 0) 'unknown entrance destination cannot clear intent'
$script:terminalFailure=$null;$script:tearFirst=$false
$reader|Add-Member ScriptMethod ReadPointMapEntryGrantAdvanced505 {$script:grantReads++;if($script:cameraAlways -or ($script:cameraOnce -and $script:grantReads -eq 1)){throw 'Event map camera transform disagrees'};return $script:grantProof}
$script:progress=@{QuestId=94164001;Owner=42;Phase=2;ClearCount=1;ChallengeCount=2;Status=0}
$script:silver=6;$script:grantProof='owned-entry-grant-advanced-StateEnd';$script:records.Clear()
$grant=@{Kind='point-entry-grant';ServantId=705500;Root=10;ListRoot=11;Map=12;Fsm=13;Action=14;Manager=15;Machine=16;State=17;Callback=18;CallbackTarget=19;Touch=20;Overlay=21;TouchParent=22;Panel=23;TouchPoint=@{Address=21;Panel=23;PanelDepth=40;Type='OwnedEntryGrantTouch';Text='img_txt_touchscreen';X=640;Y=691;Left=400;Top=660;Right=880;Bottom=719}}
$grantSaved=@{kind='grant';warId=9208;eventId=80639;processIdentity=(Get-FgoEventStoryProcessIdentity $target);grant=$grant;before=(Clone-Point $script:progress);inventory=@{Silver=6;Gold=167;Bronze=23;BlueBronze=1;Stone=270}}
$null=Complete-FgoPointMapPending $flow $settings $grantSaved {} $record -Seconds 2
Check ($script:records.Count -eq 1 -and $script:records[0].data.inputSent -eq 0) 'grant proof requires two source-state advances and unchanged protected resources'
$secondarySaved=Clone-Point $grantSaved;$secondarySaved.grant.ServantId=9809910;$script:grantProof='owned-entry-type6-retired-None-and-ready-map';$script:records.Clear()
$null=Complete-FgoPointMapPending $flow $settings $secondarySaved {} $record -Seconds 2
Check ($script:records.Count -eq 1 -and $script:records[0].data.inputSent -eq 0) 'secondary grant retired None and ready-map proof reconciles without replay'
$script:cameraOnce=$true;$script:grantReads=0;$script:records.Clear()
Complete-FgoPointMapPending $flow $settings $secondarySaved {} $record -Seconds 2
Check ($script:grantReads -eq 3 -and $script:records.Count -eq 1) 'camera settling resets proof then requires two valid destinations without input'
$script:cameraAlways=$true;$script:records.Clear()
Reject {Complete-FgoPointMapPending $flow $settings $secondarySaved {} $record -Seconds 1} 'unconfirmed'
Check ($script:records.Count -eq 0) 'persistent camera mismatch times out retaining grant intent'
$script:cameraAlways=$false;$script:cameraOnce=$false
$script:grantProof='owned-entry-grant-advanced-StateEnd'
$script:silver=5;$script:records.Clear()
Reject {Complete-FgoPointMapPending $flow $settings $grantSaved {} $record -Seconds 1} 'protected resource decreased'
Check ($script:records.Count -eq 0) 'protected resource loss never clears grant intent'
$script:silver=6;$script:grantProof=$null
Reject {Complete-FgoPointMapPending $flow $settings $grantSaved {} $record -Seconds 1} 'unconfirmed'
$script:grantProof='owned-entry-grant-advanced-StateEnd'
Assert-FgoPointEntryGrantSame $grant (Clone-Point $grant);Check $true 'stable grant identity and touch accepted'
foreach($field in @('Root','ListRoot','Map','Fsm','Action','Manager','Machine','State','Callback','CallbackTarget','Touch','Overlay','TouchParent','Panel','ServantId')){
 $changed=Clone-Point $grant;$changed[$field]++;Reject {Assert-FgoPointEntryGrantSame $grant $changed} 'source changed'
}
$changed=Clone-Point $grant;$changed.TouchPoint.X++
Reject {Assert-FgoPointEntryGrantSame $grant $changed} 'geometry moved'
$changed=Clone-Point $grant;$changed.TouchPoint.Left-=5;$changed.TouchPoint.Right+=5
Assert-FgoPointEntryGrantSame $grant $changed;Check $true 'owned pulsing prompt keeps stable interior center'
$changed.TouchPoint.Left=$changed.TouchPoint.X-1
Reject {Assert-FgoPointEntryGrantSame $grant $changed} 'stable interior'
$reader|Add-Member ScriptMethod ReadPointMapEntryJoinClosed505 {return $script:joinClosed}
$script:joinClosed=$true;$script:records.Clear()
$joinSaved=@{kind='join';warId=9208;eventId=80639;processIdentity=(Get-FgoEventStoryProcessIdentity $target);notice=@{Root=10;ListRoot=11;Map=12;Action=14;Script=70;Dialog=80;ServantId=705500};before=(Clone-Point $script:progress);inventory=$grantSaved.inventory}
$null=Complete-FgoPointMapPending $flow $settings $joinSaved {} $record -Seconds 2
Check ($script:records.Count -eq 1 -and $script:records[0].data.inputSent -eq 0) 'join close reconciles native closed-state twice without resend'
$script:joinClosed=$false;$script:records.Clear()
Reject {Complete-FgoPointMapPending $flow $settings $joinSaved {} $record -Seconds 1} 'unconfirmed'
Check ($script:records.Count -eq 0) 'unconfirmed join close retains intent'
$script:joinClosed=$true;$script:silver=5
Reject {Complete-FgoPointMapPending $flow $settings $joinSaved {} $record -Seconds 1} 'protected resource decreased'
$script:silver=6
$reader|Add-Member ScriptMethod ReadPointMapEntryDetailClosed505 {return $script:detailClosed}
$script:detailClosed=$true;$script:records.Clear()
$detailSaved=@{kind='detail';warId=9208;eventId=80639;processIdentity=(Get-FgoEventStoryProcessIdentity $target);source=(Clone-Point $grant);detail=@{Dialog=80};commonClass=100;before=(Clone-Point $script:progress);inventory=$grantSaved.inventory}
$detailSaved.source.Kind='point-entry-detail'
$null=Complete-FgoPointMapPending $flow $settings $detailSaved {} $record -Seconds 2
Check ($script:records.Count -eq 1 -and $script:records[0].data.inputSent -eq 0) 'detail close reconciles exact ended acquisition twice without resend'
$script:detailClosed=$false;$script:records.Clear()
Reject {Complete-FgoPointMapPending $flow $settings $detailSaved {} $record -Seconds 1} 'unconfirmed'
Check ($script:records.Count -eq 0) 'unconfirmed detail close retains intent'
$script:detailClosed=$true;$script:silver=5
Reject {Complete-FgoPointMapPending $flow $settings $detailSaved {} $record -Seconds 1} 'protected resource decreased'
$script:silver=6;$script:progress.ChallengeCount++
Reject {Complete-FgoPointMapPending $flow $settings $detailSaved {} $record -Seconds 1} 'Quest context changed'
$script:progress.ChallengeCount--
$bad=Clone-Point $detailSaved;$bad.source.ServantId++
Reject {Complete-FgoPointMapPending $flow $settings $bad {} $record -Seconds 1} 'no owned source'
$settingsFile=Join-Path $repo 'presets/fgo-event/punipuni-wars.json'
Check ((Read-FgoEventConfig $settingsFile).pointMapNavigation) 'dedicated preset validates'
foreach($path in @('scripts/Start-FgoEventMain.ps1','tools/fgo-memory/EventPointMap.ps1')){$t=$null;$e=$null;$null=[Management.Automation.Language.Parser]::ParseFile((Join-Path $repo $path),[ref]$t,[ref]$e);Check (-not $e) "parse $path"}
# Input-free battle observations retry only exact torn-scene errors.
function Read-FgoEventSnapshot{return $script:pointUi}
$reader|Add-Member ScriptMethod ReadEventRewardPanel {return $script:rewardPanel}
$script:pointUi=@{Scene='EventRewardRootComponent';SceneRoot=10};$script:rewardPanel=@{Root=10;EventId=80639};$script:rewardHandlers=0
Reject {Open-FgoPointMapQuestList $flow $settings $null {} $record -HandleReward {$script:rewardHandlers++;throw 'HANDLER-CALLED'}} 'HANDLER-CALLED'
Check ($script:rewardHandlers -eq 1) 'owned reward destination dispatches existing verified reward handler before terminal reading'
$script:rewardPanel.EventId=80632
Reject {Open-FgoPointMapQuestList $flow $settings $null {} $record -HandleReward {$script:rewardHandlers++;throw 'HANDLER-CALLED'}} 'no owned reward-panel'
Check ($script:rewardHandlers -eq 1) 'foreign reward panel cannot invoke handler'
$script:listRaceReads=0;$script:pointUi=@{Scene='TerminalSceneComponent';SceneRoot=10}
$script:afterReward=$false;$script:domainReads=0
$reader|Add-Member -Force ScriptMethod ReadPointEventMap505 {$script:domainReads++;if($script:afterReward){throw 'SHOULD REOBSERVE TERMINAL FIRST'};return @{InputEnabled=$false;ListInputEnabled=$false;State='State Roring'}}
$signal=Read-FgoPointMap $flow $settings {} -HandleReward {$script:afterReward=$true}
Check ($signal.ReobserveTerminal -and $script:domainReads -eq 1 -and $script:afterReward) 'reward completion returns to terminal observer before reading a possibly retired map'
$reader|Add-Member -Force ScriptMethod ReadEventTerminal {$script:listRaceReads++;if($script:listRaceReads -eq 1){return @{WarId=9208;EventId=80639;Terminal=@{InputEnabled=$false}}};return $script:terminal}
$reader|Add-Member -Force ScriptMethod ReadPointEventMap505 {return @{InputEnabled=$false;ListInputEnabled=$true}}
$result=Open-FgoPointMapQuestList $flow $settings $null {} $record
Check ($script:listRaceReads -eq 2 -and $result.Terminal.InputEnabled) 'point gate changing to an enabled list re-reads the list without a map tap'
$unstartedState=@{warId=9208;activeQuestKind='main';activeQuest=(Clone-Point $q);before=(Clone-Point $before);pending=$null;battleCompleted=$false;battleEnded=$false}
$unstartedProof=@{proof='owned-point-map-playable-main-and-unchanged-unstarted-progress-twice';inputSent=0;processIdentity=(Get-FgoEventStoryProcessIdentity $target);root=10;map=60;listRoot=11;quest=(Clone-Point $q);progress=(Clone-Point $before)}
Assert-FgoPointMapUnstartedProof $unstartedState $settings $unstartedProof $target;Check $true 'unchanged unstarted main and exact process proof accepted'
foreach($field in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){
 $changed=Clone-Point $unstartedProof;$changed.progress[$field]++
 Reject {Assert-FgoPointMapUnstartedProof $unstartedState $settings $changed $target} 'may have started'
}
foreach($field in @('QuestId','WarId','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Flags','ConsumeType','Cost')){
 $changed=Clone-Point $unstartedProof;$changed.quest[$field]++
 Reject {Assert-FgoPointMapUnstartedProof $unstartedState $settings $changed $target} 'quest changed'
}
foreach($field in @('battleCompleted','battleEnded')){
 $changed=Clone-Point $unstartedState;$changed[$field]=$true
 Reject {Assert-FgoPointMapUnstartedProof $changed $settings $unstartedProof $target} 'No unstarted'
}
$changed=Clone-Point $unstartedState;$changed.pointMapPending=@{kind='spot'}
Reject {Assert-FgoPointMapUnstartedProof $changed $settings $unstartedProof $target} 'Another pending'
$changed=Clone-Point $unstartedProof;$changed.processIdentity+='other'
Reject {Assert-FgoPointMapUnstartedProof $unstartedState $settings $changed $target} 'Invalid unstarted'
$changed=Clone-Point $unstartedProof;$changed.inputSent=1
Reject {Assert-FgoPointMapUnstartedProof $unstartedState $settings $changed $target} 'Invalid unstarted'
function Read-FgoEventMapBattleCompletion{if($script:completionFailure){throw $script:completionFailure};return @{proof='completed'}}
foreach($message in @('Scene is changing','Story scene is changing','Flow state changed during read','Flow changed before snapshot validation','Pointer outside supported user address space')){
 $script:completionFailure=$message
 Check ($null -eq (Read-FgoPointMapBattleCompletion $flow $settings $q @{} $before @{} $null {})) "defer torn return observation $message"
}
$script:completionFailure='Unsupported point-event map profile'
Reject {Read-FgoPointMapBattleCompletion $flow $settings $q @{} $before @{} $null {}} 'Unsupported'
$script:completionFailure=$null
Check ((Read-FgoPointMapBattleCompletion $flow $settings $q @{} $before @{} $null {}).proof -eq 'completed') 'completion proof passes through'
function Read-FgoEventSnapshot{return @{Status='matched';Scene='BattleScriptRootComponent';SceneRoot=50;SceneChanging=$false}}
function Read-FgoEventStory{return $script:story}
$endQuest=Clone-Point $q;$endQuest.Phase=1
$endBefore=Clone-Point $before;$endBefore.Phase=1;$endBefore.ChallengeCount=1
$script:story=@{Active=$true;Manager=70;Callback=80;SceneRoot=50;QuestId=94164001;Phase=2}
$script:progress=@{QuestId=94164001;Owner=42;Phase=2;ClearCount=1;ChallengeCount=2;Status=0}
$pendingResult=@{action='battle-input-attempt';data=@{action='result-Next';questId=94164001;phase=2;environment='0x123'}}
$proof=Confirm-FgoPointMapResultStoryPending $flow $settings $endQuest $endBefore $pendingResult 1 {}
Check ($proof.inputSent -eq 0 -and $proof.after.ClearCount -eq 1) 'resume pending result into owned post-battle story without replay'
foreach($field in @('Owner','Phase','ClearCount','ChallengeCount','Status')){
 $held=$script:progress[$field];$script:progress[$field]++
 Reject {Confirm-FgoPointMapResultStoryPending $flow $settings $endQuest $endBefore $pendingResult 1 {}} 'exact completed phase'
 $script:progress[$field]=$held
}
$script:story.QuestId++
Reject {Confirm-FgoPointMapResultStoryPending $flow $settings $endQuest $endBefore $pendingResult 1 {}} 'another quest'
$script:story.QuestId--
Reject {Confirm-FgoPointMapResultStoryPending $flow $settings $endQuest $endBefore $pendingResult 1 {throw 'STOP'}} 'STOP'
$bad=Clone-Point $pendingResult;$bad.data.action='result-Touch'
Reject {Confirm-FgoPointMapResultStoryPending $flow $settings $endQuest $endBefore $bad 1 {}} 'baseline'
# Check the actual Main journal and depth9 persistence, including failed clears.
$t=$null;$e=$null;$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $repo 'scripts/Start-FgoEventMain.ps1'),[ref]$t,[ref]$e)
$node=$ast.Find({param($n)$n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq 'Record-Event'},$true)
. ([scriptblock]::Create($node.Extent.Text))
function Add-Content{param($LiteralPath,$Encoding,[Parameter(ValueFromPipeline)]$Value)process{}}
function Save-EventState{if($script:saveFailure){throw 'DISK FAILURE'};$script:persisted=$script:state|ConvertTo-Json -Depth 9 -WarningAction Stop}
$script:state=@{};$script:dir=$PSScriptRoot;$script:saveFailure=$false
Record-Event 'point-map-input-attempt' $saved
$restored=$script:persisted|ConvertFrom-Json -AsHashtable
Check ($restored.pointMapPending.before.Owner -eq 42 -and $restored.pointMapPending.selection.quest.QuestId -eq 94164001) 'durable intent survives actual state serialization'
$script:saveFailure=$true
Reject {Record-Event 'point-map-input-confirmed' @{kind='spot';inputSent=0}} 'DISK FAILURE'
Check ([bool]$script:state.pointMapPending) 'failed save restores pending input'
$script:saveFailure=$false
Record-Event 'point-map-input-confirmed' @{kind='spot';inputSent=0}
Check (-not $script:state.pointMapPending) 'successful proof clears pending'
$script:state=Clone-Point $unstartedState;$ctx=$flow;$script:saveFailure=$true
Reject {Record-Event 'point-map-main-unstarted-confirmed' $unstartedProof} 'DISK FAILURE'
Check ($script:state.activeQuest.QuestId -eq $q.QuestId) 'failed unstarted proof save preserves active main'
$script:saveFailure=$false
Record-Event 'point-map-main-unstarted-confirmed' $unstartedProof
Check (-not $script:state.activeQuest -and $script:state.before.Owner -eq $before.Owner) 'verified unstarted main can replan without falsely counting progress'
$npMessage="松永久秀の`n宝具強化専用霊基を手に入れました。`n`n宝具強化専用霊基を使うと`n仮加入状態であっても宝具Lv.を上げることができます。`nサーヴァント宝具強化で、サーヴァントの宝具Lv.を上げましょう！`n`n宝具強化専用霊基は`n強化対象とすることやクエストに同行させることはできません。"
$npTitle='～宝具強化専用霊基について～';$npValidator=[FgoFlowReader].GetMethod('ValidatePointNpNoticeContents',[Reflection.BindingFlags]'NonPublic,Static')
$null=$npValidator.Invoke($null,@($npTitle,$npMessage));Check $true 'exact Matsunaga NP-copy explanation accepted'
foreach($text in @('',$npMessage.Replace('松永久秀','別のサーヴァント'),($npMessage+'追加文'))){Reject {$null=$npValidator.Invoke($null,@($npTitle,$text))} 'Unsupported'}
Reject {$null=$npValidator.Invoke($null,@('別の確認',$npMessage))} 'Unsupported'
$npButton=@{Address=30;Panel=31;PanelDepth=141;Text='閉じる';Type='UILabel';X=640;Y=564}
$script:npNotice=@{Root=10;ListRoot=11;Map=12;Action=14;Manager=15;Machine=16;State=17;End=18;EndTarget=19;CommonClass=20;Common=21;Dialog=22;Click=23;Owner=42;Button=$npButton;Title=$npTitle;Message=$npMessage}
$script:progress=@{QuestId=94164005;Owner=42;Phase=2;ClearCount=1;ChallengeCount=2;Status=0};$script:silver=6
$npSaved=@{kind='np-notice';warId=9208;eventId=80639;source=(Clone-Point $script:npNotice);before=(Clone-Point $script:progress);inventory=$reader.ReadSilverApInventory();processIdentity=(Get-FgoEventStoryProcessIdentity $target)}
$reader|Add-Member ScriptMethod ReadPointNpNoticeClosed505 {$script:npReads++;return $script:npClosed}
$reader|Add-Member ScriptMethod ReadPointNpNotice505 {return $script:npNotice}
$script:npClosed=$true;$script:npReads=0;$script:records.Clear()
Complete-FgoPointMapPending $flow $settings $npSaved {} $record -Seconds 2
Check ($script:npReads -eq 2 -and $script:records.Count -eq 1) 'NP notice close proves same owned destination twice without replay'
$script:npClosed=$false;$script:records.Clear()
Reject {Complete-FgoPointMapPending $flow $settings $npSaved {} $record -Seconds 1} 'unconfirmed'
Check ($script:records.Count -eq 0) 'unknown NP notice close preserves intent'
$script:npClosed=$true;$script:silver=5
Reject {Complete-FgoPointMapPending $flow $settings $npSaved {} $record -Seconds 1} 'resource decreased'
$script:silver=6;$bad=Clone-Point $npSaved;$bad.inventory.RecoverAt--
Reject {Complete-FgoPointMapPending $flow $settings $bad {} $record -Seconds 1} 'AP or resource owner'
$bad=Clone-Point $npSaved;$bad.source.Owner++
Reject {Complete-FgoPointMapPending $flow $settings $bad {} $record -Seconds 1} 'fifth-main owner'
function Resolve-FgoFlowCommonUiClass{return 20}
function Invoke-FgoMemoryButton{
 param($Context,$Text,$RequiredText,$OwnedAddress,$OwnedPanel,[scriptblock]$SnapshotValidator,[scriptblock]$BeforeSend)
 $before=@{shadow=$true};$source='shadow';$inventory='shadow'
 $ui=@{SceneChanging=$false;Scene='TerminalSceneComponent';SceneState='Idle';SceneRoot=10}
 Check (& $SnapshotValidator $ui) 'NP close first validator retains baseline through transport scope'
 Check (& $SnapshotValidator $ui) 'NP close second validator retains source through transport scope'
 & $BeforeSend;Check ($script:records[-1].name -ceq 'point-map-input-attempt') 'NP close intent precedes mocked transport'
 $script:npClosed=$true
}
$script:records.Clear();$script:npClosed=$false
Check (Invoke-FgoPointNpNotice $flow $settings {} $record) 'NP notice handler completes its owned close'
Check ($script:records.Count -eq 2 -and $script:records[-1].name -ceq 'point-map-input-confirmed') 'NP handler has one intent and one completion proof'
@{status='passed';checks=$script:checks;gameInputs=0}|ConvertTo-Json
