#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent
Add-Type -Path (@('GuestMemory.cs','HostMemory.cs','RuntimeDiscovery.cs','SupportReader.cs','SupportMetadata.cs','RuntimeCatalog.cs','FlowReader.cs','FlowShop.cs','FlowQuest.cs','EventReader.cs','EventMapReader.cs','EventMapIoriPartyReader.cs','EventPointNpcPartyReader.cs','EventPointNpRewardReader.cs','EventPointFarmReader.cs','EventMapMissionReader.cs')|ForEach-Object {Join-Path $lib $_})
. (Join-Path $lib 'EventListStorySkip.ps1');. (Join-Path $lib 'EventMapIoriParty.ps1')
$script:checks=0
function Check($ok,$why){if(-not $ok){throw "FAIL: $why"};$script:checks++}
function Reject([scriptblock]$body){try{& $body}catch{$script:checks++;return};throw 'Expected rejection'}
function Clone($v){$v|ConvertTo-Json -Depth 8|ConvertFrom-Json -AsHashtable}
$method=[FgoFlowReader].GetMethod('ValidateOwnedStartingRule',[Reflection.BindingFlags]'NonPublic,Static')
$valid=[object[]]@(94164008,2,80639,94164002,8,0,"松永久秀`nスターティングメンバー出撃必須",[int[]]@(705500),[int[]]@())
$null=$method.Invoke($null,$valid);Check $true 'exact eighth-main owned frontline rule accepted'
foreach($m in @(@(0,94164007),@(1,1),@(2,80632),@(3,94164003),@(4,1),@(5,1),@(6,'別の条件'),@(7,[int[]]@(106000)),@(7,[int[]]@(705500,106000)),@(8,[int[]]@(1)))){$a=$valid.Clone();$a[$m[0]]=$m[1];Reject {$null=$method.Invoke($null,$a)}}
$old=[object[]]@(94162304,1,80632,1,8,1,"宮本伊織`nスターティングメンバー出撃必須",[int[]]@(106000),[int[]]@(1));$null=$method.Invoke($null,$old);Check $true 'original Iori restriction remains accepted'
$expected=@{warId=9208;eventId=80639};$quest=@{WarId=9208;QuestId=94164008;Phase=1;PhaseCount=2;Type=1;AfterClear=1;Cost=5;Flags=[ulong]562949953421312;Name='第８話 ある晴れた空から突然に'}
Check (Test-FgoPointEighthPartyScope $expected $quest) 'exact point-event phase scope'
foreach($key in @('WarId','QuestId','Phase','PhaseCount','Type','AfterClear','Cost','Flags','Name')){$q=Clone $quest;$q[$key]=if($key -eq 'Name'){'別の話'}else{0};Check (-not (Test-FgoPointEighthPartyScope $expected $q)) "scope mutation rejected $key"}
$target=@{deviceId='d';hostPid=1;hostStartedAt='2026-11-13T01:00:00+09:00';guestPid=3;guestStartTicks=4;versionCode=505};$p=@{Owner=42;QuestId=94164008;Phase=1;ClearCount=0;ChallengeCount=1;Status=0};$inv=@{Owner=42;Silver=10;Gold=170;Bronze=28;BlueBronze=1;Stone=275;MaxAp=150;CarryAp=0;RecoverAt=1000}
$script:p=Clone $p;$script:inv=Clone $inv
$reader=[pscustomobject]@{};$reader|Add-Member ScriptMethod ReadEventProgress {return $script:p};$reader|Add-Member ScriptMethod ReadSilverApInventory {return $script:inv}
$flow=@{target=$target;reader=$reader};$intent=@{before=$p;inventory=$inv;processIdentity=(Get-FgoEventStoryProcessIdentity $target)}
function Assert-FgoOwnedStartingRuntime{}
Assert-FgoOwnedStartingUnstarted $flow $expected $quest $intent;Check $true 'same process quest and resources accepted without input'
foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone','MaxAp','CarryAp','RecoverAt')){$script:inv=Clone $inv;$script:inv[$key]++;Reject {Assert-FgoOwnedStartingUnstarted $flow $expected $quest $intent}}
$script:inv=Clone $inv
foreach($key in @('Owner','QuestId','Phase','ClearCount','ChallengeCount','Status')){$script:p=Clone $p;$script:p[$key]++;Reject {Assert-FgoOwnedStartingUnstarted $flow $expected $quest $intent}}
$script:p=Clone $p;$bad=Clone $intent;$bad.processIdentity='other';Reject {Assert-FgoOwnedStartingUnstarted $flow $expected $quest $bad}
$bad=Clone $intent;$bad.inventory=$null;Reject {Assert-FgoOwnedStartingUnstarted $flow $expected $quest $bad}
$errors=$null;$null=[Management.Automation.Language.Parser]::ParseFile((Join-Path (Split-Path (Split-Path $lib -Parent) -Parent) 'scripts/Start-FgoEventMain.ps1'),[ref]$null,[ref]$errors);Check ($errors.Count -eq 0) 'Main parses'
"PASS: $script:checks point eighth-party checks (no game inputs)"
