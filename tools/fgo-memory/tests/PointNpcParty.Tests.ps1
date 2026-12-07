#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent;$repo=Split-Path (Split-Path $lib -Parent) -Parent
$sources=@('GuestMemory.cs','HostMemory.cs','RuntimeDiscovery.cs','SupportReader.cs','SupportMetadata.cs','RuntimeCatalog.cs','FlowReader.cs','FlowShop.cs','FlowQuest.cs','EventReader.cs','EventMapReader.cs','EventMapIoriPartyReader.cs','EventPointNpRewardReader.cs','EventPointFarmReader.cs','EventPointNpcPartyReader.cs','EventMapMissionReader.cs')|ForEach-Object {Join-Path $lib $_}
Add-Type -Path ($sources+@(Join-Path $PSScriptRoot 'PointNpcRestrictionFixture.cs'))
foreach($file in @('EventPolicy.ps1','EventNavigation.ps1','EventListStorySkip.ps1','EventPointMap.ps1')){. (Join-Path $lib $file)}
$script:checks=0
function Check($ok,$why){if(-not $ok){throw "FAIL: $why"};$script:checks++}
function Reject([scriptblock]$body,$pattern){try{& $body}catch{Check ($_.Exception.GetBaseException().Message -match $pattern) "wrong rejection $($_.Exception.GetBaseException().Message)";return};throw "Expected rejection $pattern"}
function Clone($value){$value|ConvertTo-Json -Depth 12|ConvertFrom-Json -AsHashtable}
[PointNpcRestrictionFixture]::Run('valid');Check $true 'exact owned Matsunaga plus owned-or-NPC Okita starting condition accepted'
$cases=@('event','quest','phase','deck','party-size','fixed-servant','fixed-name','fixed-range','npc-servant','npc-position','npc-type','npc-id','count-target','count-rule','empty-npc','duplicate-npc','foreign-restriction-type','foreign-rule-type','foreign-list-type')
$cases+=@('isFixedMyServantPosition','isMyServantOrNpc','isNotTransitionSupportList')|ForEach-Object {'missing:'+$_}
$cases+=@('isNpcMultipleBattle','isNpcOnlyBattle','isNpcEditablePos','isSupportOnly','isFixedSupportPosition','isAllOutBattle','isDataLostBattle')|ForEach-Object {'flag:'+$_}
foreach($case in $cases){Reject {[PointNpcRestrictionFixture]::Run($case)} '.'}
[PointNpcRestrictionFixture]::Run('slot-valid');Check $true 'quest restriction slot2 maps to the same NPC in both leader routes'
foreach($case in @('position','owned','not-follower','fixed','master','servant','rule','class','grand','index','deck-position','extra-source','deck-size','foreign-master','foreign-user','init-index','route','npc-flag','leader-user','leader-class','leader-deck','leader-servant','leader-base','definition-init','definition-fake','definition-type')){Reject {[PointNpcRestrictionFixture]::Run('slot-'+$case)} '.'}
$target=@{versionCode=505;deviceId='test';hostPid=10;hostStartedAt='2026-11-13T01:00:00+09:00';guestPid=11;guestStartTicks='22'}
$settings=@{pointMapNavigation=$true;navigationType='list';expectedEvent=@{warId=9208;eventId=80639}}
$quest=@{QuestId=94164003;WarId=9208;Phase=0;PhaseCount=1;Type=1;AfterClear=1};$before=@{QuestId=94164003;Owner=42;Phase=0;ClearCount=0;ChallengeCount=0;Status=0}
$party=@{Root=1;Setup=2;EventSetup=3;BattleEventSetup=4;Restriction=5;Menu=6;Manager=7;Party=8;Owner=42;DeckId=80639;FixedRule=9;NpcRule=10;CountRule=11;QuestId=94164003;Phase=1;EventId=80639;MaxCost=117;Cost=0;Ready=$false;Members=@(@{Row=12;Position=0;ServantId=0;Recognized=$true})}
$initialParty=Clone $party
$control=@{Party=$party;Dialog=13;Callback=14;Control=15;ClickEvent=16;MessageLabel=17;Title='[FCF050]編成制限';Message='Matsunaga';Kind='notice-close';Button=@{Address=18;Panel=19;Type='UILabel';Text='閉じる';PanelDepth=44;X=640;Y=602;Left=515;Right=765;Top=570;Bottom=633}}
$initialInventory=@{Owner=42;Silver=8;Gold=167;Bronze=25;BlueBronze=1;Stone=271;MaxAp=150;CarryAp=0;RecoverAt=1000}
function Assert-FgoPointMapRuntime{}
function Read-FgoEventProgress{return $script:progress}
function Send-FgoFlowTap{throw 'NO GAME INPUT IN TESTS'}
$reader=[pscustomobject]@{}
$reader|Add-Member ScriptMethod ReadSilverApInventory {return $script:inventory}
$reader|Add-Member ScriptMethod ReadPointNpcParty505 {return $script:party}
$reader|Add-Member ScriptMethod ReadPointNpcNoticeClosed505 {$script:reads++;return $script:closed}
$reader|Add-Member ScriptMethod ReadPointNpcAutoDialog505 {return $script:dialog}
$reader|Add-Member ScriptMethod ReadPointNpcNotice505 {return $script:sourceControl}
$flow=@{target=$target;reader=$reader};$script:progress=Clone $before;$script:inventory=Clone $initialInventory;$script:party=Clone $party;$script:closed=$true;$script:reads=0
$script:records=[Collections.Generic.List[object]]::new();$record={param($n,$d)$script:records.Add(@{name=$n;data=$d})}
$saved=@{kind='notice-close';source=$control;before=$before;inventory=(Clone $initialInventory);processIdentity=(Get-FgoEventStoryProcessIdentity $target)}
Complete-FgoPointNpcPending $flow $settings $quest $before $saved {} $record -Seconds 2
Check ($script:reads -eq 2 -and $script:records.Count -eq 1 -and $script:records[0].data.inputSent -eq 0) 'pending close confirms twice without replay'
$script:closed=$false;$script:records.Clear()
Reject {Complete-FgoPointNpcPending $flow $settings $quest $before $saved {} $record -Seconds 1} 'unconfirmed'
Check ($script:records.Count -eq 0) 'unconfirmed close keeps durable intent'
$script:sourceControl=Clone $control;$script:sourceControl.Callback=114;$script:sourceControl.Message="沖田総司〔オルタ〕(セイバー)を`nスターティングメンバーに設定してください。"
$sequence=Clone $saved;$sequence.source.Message="所持している松永久秀を`nスターティングメンバーに設定してください。"
Complete-FgoPointNpcPending $flow $settings $quest $before $sequence {} $record -Seconds 2
Check ($script:records.Count -eq 1) 'sequential required-servant notice proves previous close without replay'
$script:sourceControl=$null;$script:records.Clear()
$script:closed=$true
foreach($field in @('Owner','Phase','ClearCount','ChallengeCount','Status')){$script:progress=Clone $before;$script:progress[$field]++;Reject {Complete-FgoPointNpcPending $flow $settings $quest $before $saved {} $record -Seconds 1} 'quest progressed'}
$script:progress=Clone $before;$script:inventory.Silver--
Reject {Complete-FgoPointNpcPending $flow $settings $quest $before $saved {} $record -Seconds 1} 'Protected resource decreased'
$script:inventory=Clone $initialInventory;$script:inventory.RecoverAt++
Reject {Complete-FgoPointNpcPending $flow $settings $quest $before $saved {} $record -Seconds 1} 'AP changed'
$script:inventory=Clone $initialInventory
$bad=Clone $saved;$bad.processIdentity+='other'
Reject {Complete-FgoPointNpcPending $flow $settings $quest $before $bad {} $record -Seconds 1} 'another input or process'
Reject {Complete-FgoPointNpcPending $flow $settings $quest $before $saved {throw 'STOP'} $record -Seconds 1} 'STOP'
$auto=Clone $saved;$auto.kind='auto-open';$auto.source.Kind='auto-open';$script:dialog=@{Party=$script:party;Dialog=20;Control=21;Callback=22};$script:records.Clear()
Complete-FgoPointNpcPending $flow $settings $quest $before $auto {} $record -Seconds 2
Check ($script:records.Count -eq 1 -and $script:records[0].data.inputSent -eq 0) 'owned auto dialog opening reconciles without replay'
$script:sceneState='WaitOrganizationSwap'
$reader|Add-Member ScriptMethod ReadScene {return @{SceneChanging=$false;Scene='PartyOrganizationRootComponent';SceneRoot=1;SceneState=$script:sceneState}}
$reader|Add-Member ScriptMethod ReadEventFormation {return @{Root=1;Setup=2;QuestId=94164003;Phase=1}}
$reader|Add-Member ScriptMethod ReadPointNpcAutoDialogClosed505 {return $true}
$execute=Clone $saved;$execute.kind='auto-execute';$execute.source.Kind='auto-execute';$execute.source.MenuCallback=88;$execute.source.Title='自動編成の実行確認';$execute.source.Button.Text='自動編成する';$execute.source.Details="サーヴァント 概念礼装`n★5 ★4 ★3 ★2 ★1`n6騎`n主要な敵に有利に編成"
$script:records.Clear();Complete-FgoPointNpcPending $flow $settings $quest $before $execute {} $record -Seconds 2
Check ($script:records.Count -eq 1 -and $script:records[0].data.inputSent -eq 0) 'auto execute proves owned proposal without starting unready quest'
$broken=Clone $execute;$broken.source.Details='different settings'
Reject {Complete-FgoPointNpcPending $flow $settings $quest $before $broken {} $record -Seconds 1} 'settings changed'
$accept=Clone $saved;$accept.kind='proposal-accept';$accept.source.Kind='proposal-accept';$accept.source.Party.Ready=$true;$script:party=Clone $accept.source.Party;$script:sceneState='WaitQuest';$script:records.Clear()
Complete-FgoPointNpcPending $flow $settings $quest $before $accept {} $record -Seconds 2
Check ($script:records.Count -eq 1) 'accepted deck matches exact proposal members twice'
$script:party.Members[0].ServantId=105101
Reject {Complete-FgoPointNpcPending $flow $settings $quest $before $accept {} $record -Seconds 1} 'differs from verified proposal'
$script:party=Clone $initialParty;$script:sceneState='WaitOrganizationSwap'
foreach($field in @('Root','Setup','EventSetup','BattleEventSetup','Restriction','Menu','Manager','Owner','DeckId','FixedRule','NpcRule','CountRule','QuestId','Phase','EventId','MaxCost')){$changed=Clone $party;$changed[$field]++;Reject {Assert-FgoPointNpcPartySame $party $changed} 'owner changed'}
$changed=Clone $party;$changed.Members[0].ServantId=705500
Reject {Assert-FgoPointNpcPartySame $party $changed} 'members changed'
foreach($field in @('Dialog','Callback','Control','ClickEvent','MessageLabel')){$changed=Clone $control;$changed[$field]++;Reject {Assert-FgoPointNpcControlSame $control $changed} 'control owner changed'}
$changed=Clone $control;$changed.Button.X++
Reject {Assert-FgoPointNpcControlSame $control $changed} 'button moved'
$start=Clone $control;$start.Kind='quest-start';$start.Party.Ready=$true;$setup=@{Root=1;Setup=2}
Assert-FgoPointNpcStartSource $start $quest $before $setup $start.Button;Check $true 'same owned ready deck and start control accepted'
foreach($key in @('Owner','Root','Setup','QuestId','Phase','EventId')){$wrong=Clone $start;$wrong.Party[$key]++;Reject {Assert-FgoPointNpcStartSource $wrong $quest $before $setup $start.Button} 'same owned ready deck'}
$wrong=Clone $start;$wrong.Party.Ready=$false
Reject {Assert-FgoPointNpcStartSource $wrong $quest $before $setup $start.Button} 'same owned ready deck'
foreach($key in @('Address','Panel','Text','Type')){$wrong=Clone $start;$wrong.Button[$key]='foreign';Reject {Assert-FgoPointNpcStartSource $wrong $quest $before $setup $start.Button} 'differs from owned control'}
$wrong=Clone $start;$wrong.Control=0
Reject {Assert-FgoPointNpcStartSource $wrong $quest $before $setup $start.Button} 'no owner'
$t=$null;$e=$null;$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $repo 'scripts/Start-FgoEventMain.ps1'),[ref]$t,[ref]$e);Check (-not $e) 'Main parses'
$node=$ast.Find({param($n)$n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq 'Record-Event'},$true);. ([scriptblock]::Create($node.Extent.Text))
function Add-Content{param($LiteralPath,$Encoding,[Parameter(ValueFromPipeline)]$Value)process{}}
function Save-EventState{if($script:saveFailure){throw 'DISK FAILURE'};$script:json=$script:state|ConvertTo-Json -Depth 9 -WarningAction Stop}
$script:state=@{activeQuest=$quest;before=$before};$ctx=$flow;$script:dir=$PSScriptRoot;$script:saveFailure=$false
Record-Event 'point-npc-party-input-attempt' $saved
$restored=$script:json|ConvertFrom-Json -AsHashtable
Check ($restored.pointNpcPending.source.Party.Members[0].Row -eq 12) 'intent survives Main depth9 serialization'
$script:saveFailure=$true
$confirmation=@{kind='notice-close';questId=94164003;phase=0;proof='same-owned-point-npc-destination-and-unchanged-progress-resources-twice';inputSent=0}
Reject {Record-Event 'point-npc-party-input-confirmed' $confirmation} 'DISK FAILURE'
Check ([bool]$script:state.pointNpcPending) 'failed state clear restores pending'
$script:saveFailure=$false;Record-Event 'point-npc-party-input-confirmed' $confirmation
Check (-not $script:state.pointNpcPending) 'valid confirmation clears only after successful save'
$script:sourceControl=Clone $control;$script:party=Clone $initialParty;$script:inventory=Clone $initialInventory;$script:progress=Clone $before;$script:closed=$true;$script:records.Clear()
$script:sceneState='WaitQuest'
function Invoke-FgoMemoryButton{
 param($Context,$Text,$Type,$RequiredText,$OwnedAddress,$OwnedPanel,[scriptblock]$SnapshotValidator,[scriptblock]$BeforeSend)
 # The real transport has a local $before UI snapshot. The callback must retain
 # its distinct quest baseline instead of inheriting that local through scope.
 $before=@{Scene='shadow'};$source='shadow';$inventory='shadow'
 $ui=@{SceneChanging=$false;SceneRoot=1;Scene='PartyOrganizationRootComponent';SceneState='WaitQuest'}
 Check (& $SnapshotValidator $ui) 'input validator survives transport locals'
 Check (& $SnapshotValidator $ui) 'second input validator survives transport locals'
 & $BeforeSend
 Check ($script:records[-1].name -ceq 'point-npc-party-input-attempt') 'durable intent occurs before mocked transport'
}
$changed=Invoke-FgoPointNpcPreparation $flow $settings $quest $saved.before $null {} $record
Check ($changed -and $script:records.Count -eq 2 -and $script:records[-1].name -ceq 'point-npc-party-input-confirmed') 'full notice flow records one intent and one proof'
@{status='passed';checks=$script:checks;gameInputs=0}|ConvertTo-Json
