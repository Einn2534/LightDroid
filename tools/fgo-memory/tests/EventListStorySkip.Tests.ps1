#requires -Version 7
$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../EventListStorySkip.ps1')
$script:checks=0
function Assert-True($Value,[string]$Name){if(-not $Value){throw "FAIL: $Name"};$script:checks++}
function Assert-Throws([scriptblock]$Action,[string]$Pattern){
 try{& $Action}catch{Assert-True ($_.Exception.Message -match $Pattern) "expected $Pattern, got $($_.Exception.Message)";return}
 throw "FAIL: expected $Pattern"
}
function Copy-Value($Value){return ($Value|ConvertTo-Json -Depth 8|ConvertFrom-Json -AsHashtable)}
$target=@{deviceId='test';hostPid=10;hostStartedAt='2026-11-13T01:00:00+09:00';guestPid=11;guestStartTicks='123';versionCode=505}
$quest=@{QuestId=94164000;WarId=9208;Phase=0}
$before=@{QuestId=94164000;Owner=42;Phase=0;ClearCount=0;ChallengeCount=0;Status=0}
$source=@{Active=$true;Manager=100;Callback=200;SceneRoot=300;QuestId=94164000;Phase=1;Index=500;State=4;WaitingForText=$true;Choosing=$false}
$saved=@{questId=94164000;phase=0;warId=9208;story=$source;before=$before;button=@{Address=400;Panel=401;Text='はい'};processIdentity=(Get-FgoEventStoryProcessIdentity $target)}
$pending=@{action='input-attempt';data=@{kind='button';questId=94164000;text='はい'}}
$identity=Get-FgoEventStoryInputIdentity $source
$advanced=Copy-Value $source;$advanced.Index=976
Assert-True ((Get-FgoEventStoryInputIdentity $advanced) -cne $identity) 'reused button gets a new identity after script advancement'
$same=Copy-Value $source;$same.State=5
Assert-True ((Get-FgoEventStoryInputIdentity $same) -ceq $identity) 'state animation alone cannot authorize repeat input'
foreach($field in @('Manager','Callback','SceneRoot','QuestId','Phase','Index')){
 $changed=Copy-Value $source;$changed[$field]++
 Assert-Throws {Assert-FgoEventStoryInputSame $changed $source} 'position changed'
}
foreach($field in @('Manager','Callback','SceneRoot','QuestId')){
 $bad=Copy-Value $source;$bad[$field]=0
 Assert-Throws {Get-FgoEventStoryInputIdentity $bad} 'no owned execution position'
}
$bad=Copy-Value $source;$bad.Active=$false
Assert-Throws {Get-FgoEventStoryInputIdentity $bad} 'no owned execution position'
$zero=Copy-Value $source;$zero.Index=0
Assert-True ([bool](Get-FgoEventStoryInputIdentity $zero)) 'first script instruction is valid'
$utc=Copy-Value $target;$utc.hostStartedAt='2026-11-12T16:00:00Z'
Assert-True ((Get-FgoEventStoryProcessIdentity $utc) -ceq $saved.processIdentity) 'process timestamp is normalized'
Assert-FgoEventListStorySkipIntent $saved $quest $before $target
foreach($field in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){
 $badTarget=Copy-Value $target
 if($field -eq 'hostStartedAt'){$badTarget[$field]='2026-11-13T01:01:00+09:00'}elseif($field -in @('deviceId','guestStartTicks')){$badTarget[$field]='different'}else{$badTarget[$field]++}
 Assert-Throws {Assert-FgoEventListStorySkipIntent $saved $quest $before $badTarget} 'process changed'
}
foreach($field in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){
 $badBefore=Copy-Value $before;$badBefore[$field]++
 Assert-Throws {Assert-FgoEventListStorySkipIntent $saved $quest $badBefore $target} 'another quest|baseline changed'
}
$badSaved=Copy-Value $saved;$badSaved.button.Text='いいえ'
Assert-Throws {Assert-FgoEventListStorySkipIntent $badSaved $quest $before $target} 'another quest'

# The completion loop is exercised with native-reader-shaped doubles. Any
# attempt to inject input fails the test, including during restart recovery.
function Send-FgoFlowTap{throw 'TEST FORBIDS GAME INPUT'}
function Invoke-FgoMemoryButton{throw 'TEST FORBIDS GAME INPUT'}
function Assert-FgoEventTarget($Actual,$Expected){if($Actual.eventId -ne $Expected.eventId){throw 'event changed'}}
$reader=[pscustomobject]@{}
$reader|Add-Member ScriptMethod ReadEventSkipConfirmation {return $script:confirmation}
$reader|Add-Member ScriptMethod ReadEventTarget {param($w,$e)return @{eventId=$script:eventId}}
$flow=@{target=$target;reader=$reader}
$expected=@{warId=9208;eventId=80639}
function Read-FgoEventStory {
 param($Flow,$Class,$Limit)
 $i=[Math]::Min($script:reads,$script:stories.Count-1);$script:reads++
 if($script:storyFailures.Count){$message=$script:storyFailures[0];$script:storyFailures=@($script:storyFailures|Select-Object -Skip 1);throw $message}
 return $script:stories[$i]
}
function Read-FgoEventProgress{return $script:progress}
function Read-FgoEventSnapshot{return $script:ui}
function Set-Fixture($Stories){
 $script:stories=@($Stories);$script:reads=0;$script:progress=Copy-Value $before
 $script:storyFailures=@()
 $script:confirmation=$null;$script:eventId=80639;$script:records=[Collections.Generic.List[object]]::new()
 $script:ui=@{Status='matched';SceneChanging=$false;SceneRoot=301;Scene='TerminalSceneComponent'}
}
$record={param($n,$d)$script:records.Add(@{name=$n;data=$d})}
Set-Fixture @($source,$source,$advanced,$advanced)
Complete-FgoEventListStorySkip $flow $expected $quest $before 1 $saved $null {} $record -Seconds 3
Assert-True ($script:reads -eq 4) 'waits through old visible waiting UI and requires two new-position samples'
Assert-True ($script:records.Count -eq 2) 'records completion after proof'
Assert-True ($script:records[1].data.beforeIndex -eq 500 -and $script:records[1].data.afterIndex -eq 976) 'proof records actual script advancement'
Assert-True ($script:records[1].data.inputSent -eq 0) 'completion sends no input'
$choice=Copy-Value $advanced;$choice.Choosing=$true;$choice.WaitingForText=$false
Set-Fixture @($choice,$choice)
Complete-FgoEventListStorySkip $flow $expected $quest $before 1 $saved $pending {} $record -Seconds 3
Assert-True ($script:records.Count -eq 2) 'restart reconciles a pending skip at advanced owned choice without replay'
$detached=@{Active=$false;Manager=100;Callback=0;SceneRoot=301;Index=0}
Set-Fixture @($detached,$detached)
Complete-FgoEventListStorySkip $flow $expected $quest $before 1 $saved $pending {} $record -Seconds 3
Assert-True ($script:records[1].data.proof -ceq 'owned-script-callback-detached') 'accepts stable detached callback in a verified scene'
foreach($message in @('Story scene is changing','Scene is changing','Flow state changed during read','Flow changed before snapshot validation','Pointer outside supported user address space')){
 Set-Fixture @($detached,$detached);$script:storyFailures=@($message)
 Complete-FgoEventListStorySkip $flow $expected $quest $before 1 $saved $pending {} $record -Seconds 3
 Assert-True ($script:reads -eq 3 -and $script:records.Count -eq 2) 'torn story observation resets proof then requires two detached reads without input'
}
Set-Fixture @($detached);$script:storyFailures=@('Unsupported story layout')
Assert-Throws {Complete-FgoEventListStorySkip $flow $expected $quest $before 1 $saved $pending {} $record -Seconds 3} 'Unsupported'
Assert-True ($script:reads -eq 1 -and $script:records.Count -eq 0) 'unsupported story source stops immediately'
foreach($field in @('Manager','Callback','SceneRoot','QuestId','Phase')){
 $changed=Copy-Value $advanced;$changed[$field]++;Set-Fixture @($changed)
 Assert-Throws {Complete-FgoEventListStorySkip $flow $expected $quest $before 1 $saved $null {} $record -Seconds 1} 'manager changed|owner changed'
 Assert-True ($script:records.Count -eq 0) 'changed owner never gets a completion receipt'
}
$regressed=Copy-Value $source;$regressed.Index--
Set-Fixture @($regressed)
Assert-Throws {Complete-FgoEventListStorySkip $flow $expected $quest $before 1 $saved $null {} $record -Seconds 1} 'regressed'
Set-Fixture @($advanced);$script:progress.Owner++
Assert-Throws {Complete-FgoEventListStorySkip $flow $expected $quest $before 1 $saved $null {} $record -Seconds 1} 'progress owner'
Set-Fixture @($advanced);$script:eventId=999
Assert-Throws {Complete-FgoEventListStorySkip $flow $expected $quest $before 1 $saved $null {} $record -Seconds 1} 'event changed'
Set-Fixture @($advanced)
$wrongPending=Copy-Value $pending;$wrongPending.data.questId++
Assert-Throws {Complete-FgoEventListStorySkip $flow $expected $quest $before 1 $saved $wrongPending {} $record -Seconds 1} 'Another uncertain input'
Set-Fixture @($source)
Assert-Throws {Complete-FgoEventListStorySkip $flow $expected $quest $before 1 $saved $null {} $record -Seconds 1} 'has not advanced'
Assert-True ($script:records.Count -eq 0) 'same waiting position times out without authorizing replay'
Set-Fixture @($advanced);$script:confirmation=@{CenterVisible=$true}
Assert-Throws {Complete-FgoEventListStorySkip $flow $expected $quest $before 1 $saved $null {} $record -Seconds 1} 'has not advanced'
Assert-True ($script:records.Count -eq 0) 'a still-open confirmation cannot be accepted as completed'
Set-Fixture @($advanced)
Assert-Throws {Complete-FgoEventListStorySkip $flow $expected $quest $before 1 $saved $null {throw 'STOP REQUESTED'} $record -Seconds 1} 'STOP REQUESTED'
Assert-True ($script:reads -eq 0 -and $script:records.Count -eq 0) 'stop request interrupts before reading or completing'
# Exercise the actual Main button+journal functions, with transport replaced.
# Verify durable state is written before sending and survives JSON round trips.
. (Join-Path $PSScriptRoot '../EventPolicy.ps1')
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../../..')).Path
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $repo 'scripts/Start-FgoEventMain.ps1'),[ref]$tokens,[ref]$errors)
Assert-True (-not $errors) 'Main parses'
foreach($name in @('Event-Button','Record-Event')){
 $node=$ast.Find({param($n)$n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq $name},$true)
 . ([scriptblock]::Create($node.Extent.Text))
}
$script:settings=@{navigationType='list'};$script:completed=0;$script:dir=$PSScriptRoot
$script:ctx=@{target=$target};$script:scriptClass=[ulong]1
$script:control=@{Address=400;Panel=401;Type='UISprite';Text='btn_skip';CenterVisible=$true}
function Check-EventLimit{}
function Add-Content{param($LiteralPath,$Encoding,[Parameter(ValueFromPipeline)]$Value)process{}}
function Save-EventState{
 $script:saveCount++
 if($script:failSaveAt -eq $script:saveCount){throw 'TEST DISK FAILURE'}
 $script:savedJson=$script:state|ConvertTo-Json -Depth 9 -WarningAction Stop
}
function Read-FgoEventStory{return $script:liveStory}
function Read-FgoEventSnapshot{return @{SceneChanging=$false;Widgets=@()}}
function Invoke-FgoMemoryButton{
 param($Context,$Text,$Type,$RequiredText,$MinimumY,$SnapshotValidator,$BeforeSend)
 $frame=@{SceneRoot=300;Widgets=@($script:control)}
 & $BeforeSend $script:control $frame
 Assert-True ([bool]$script:state.pending) 'actual Main persists generic intent before transport'
 if($Text -ceq 'はい'){Assert-True ([bool]$script:state.listStorySkipPending) 'actual Main persists list skip before transport'}
 $script:fakeSends++
 if($script:uncertain){throw 'TEST UNCERTAIN DELIVERY'}
 return @{text=$Text;address=400;panel=401;status='sent'}
}
function Reset-MainFixture{
 $script:state=@{activeQuest=$quest;before=$before};$script:liveStory=Copy-Value $source
 $script:sentButtons=[Collections.Generic.HashSet[string]]::new();$script:saveCount=0;$script:fakeSends=0;$script:failSaveAt=0;$script:uncertain=$false
}
Reset-MainFixture
Event-Button 'btn_skip' UISprite -StorySource $source
$script:liveStory=Copy-Value $advanced
Event-Button 'btn_skip' UISprite -StorySource $advanced
Assert-True ($script:fakeSends -eq 2) 'actual Main allows reused sprite only at the new script position'
Assert-Throws {Event-Button 'btn_skip' UISprite -StorySource $advanced} 'previously submitted'
Assert-True ($script:fakeSends -eq 2) 'actual Main does not resend unchanged script position'
Reset-MainFixture;$script:control.Text='はい';$script:control.Type='UILabel'
Event-Button 'はい' UILabel -StorySource $source
$restored=$script:savedJson|ConvertFrom-Json -AsHashtable
Assert-True ($restored.listStorySkipPending.story.Index -eq 500 -and -not $restored.pending) 'delivery receipt keeps durable completion pending after JSON restore'
Assert-FgoEventListStorySkipIntent $restored.listStorySkipPending $quest $before $target
Assert-Throws {Event-Button 'はい' UILabel -StorySource $source} 'previously submitted'
Assert-True ($script:fakeSends -eq 1) 'confirmation cannot be sent twice'
Reset-MainFixture;$script:uncertain=$true
Assert-Throws {Event-Button 'はい' UILabel -StorySource $source} 'UNCERTAIN DELIVERY'
Assert-True ([bool]$script:state.listStorySkipPending -and [bool]$script:state.pending) 'uncertain transport retains both durable intents'
Reset-MainFixture;$script:failSaveAt=1
Assert-Throws {Event-Button 'はい' UILabel -StorySource $source} 'DISK FAILURE'
Assert-True ($script:fakeSends -eq 0) 'cannot send when durable intent save fails'
Reset-MainFixture;$script:state.listStorySkipPending=$saved;$script:failSaveAt=1
Assert-Throws {Record-Event 'list-story-skip-confirmed' @{questId=94164000;inputSent=0}} 'DISK FAILURE'
Assert-True ([bool]$script:state.listStorySkipPending) 'failed completion save restores pending intent'
@{status='passed';checks=$script:checks;gameInputs=0;transport='test doubles only'}|ConvertTo-Json
