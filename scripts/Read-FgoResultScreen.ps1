#requires -Version 7
param([Parameter(Mandatory)][string]$Environment)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;$lib=Join-Path $repo 'tools/fgo-memory';$context=$null
function Write-Screen($state,$t){
 @{status=$state.Status;deviceId=$t.deviceId;guestPid=$t.guestPid;environment=$state.Environment;dataAddress=$state.DataAddress;battlePhase=$state.BattlePhase;resultWindow=$state.ResultWindow;payloadAddress=$state.PayloadAddress;battleId=$state.BattleId;screenState=$state.ScreenState;screen=$state.Screen;awaitingTouch=$state.AwaitingTouch;nextAvailable=$state.NextAvailable;bondUpAvailable=$state.BondUpAvailable;levelUpAvailable=$state.LevelUpAvailable;bondIndex=$state.BondIndex;inputKey=$state.InputKey;dialogWindow=$state.DialogWindow;reason=$state.Reason;nextSprite=$state.NextSprite;touchSprite=$state.TouchSprite;touchVisible=$state.TouchVisible;touchCallbackAttached=$state.TouchCallbackAttached;touchClicked=$state.TouchClicked}|ConvertTo-Json -Depth 4
}
try{
 . (Join-Path $lib 'Get-FgoMemoryTarget.ps1');$t=Get-FgoMemoryTarget
 if($t.versionCode -in @(500,501,502,503,504,505,506)){
  . (Join-Path $lib 'Start-FgoAutomationSession.ps1')
  $context=New-FgoAutomationContext $repo -InspectRuntime
  $state=$context.session.Reader.ReadResultNavigation([Convert]::ToUInt64(($Environment -replace '^0x',''),16))
  Assert-FgoAutomationProcess $context;Save-FgoAutomationMetadata $context
  Write-Screen $state $context.target;return
 }
 $cache=Get-Content (Join-Path $repo 'artifacts/runtime/fgo-memory/reader-cache.json') -Raw|ConvertFrom-Json
 function Same-Process($c){$c.hostPid -eq $t.hostPid -and ([DateTimeOffset]$c.hostStartedAt).UtcDateTime -eq ([DateTimeOffset]$t.hostStartedAt).UtcDateTime -and $c.guestPid -eq $t.guestPid -and $c.guestStartTicks -eq $t.guestStartTicks}
 if($t.versionCode -ne 498 -or -not(Same-Process $cache)){throw 'Expired result navigation context'}
 Add-Type -Path @((Join-Path $lib 'GuestMemory.cs'),(Join-Path $lib 'BattleReader.cs'),(Join-Path $lib 'ResultReader.cs'),(Join-Path $lib 'ResultNavigationReader.cs'))
 $root=[FgoGuestMemory+PagingRoot]::new();foreach($p in $cache.root.PSObject.Properties){$root.($p.Name)=$p.Value}
 $schemaFile=Get-Content (Join-Path $lib 'runtime-schema-498.json') -Raw|ConvertFrom-Json
 $schema=[FgoGuestMemory+ClassSpec[]]@($schemaFile.classes|ForEach-Object {$cl=[FgoGuestMemory+ClassSpec]::new();$cl.Name=$_.Name;$cl.Namespace=$_.Namespace;$cl.InstanceSize=$_.InstanceSize;foreach($field in $_.Fields){$f=[FgoGuestMemory+FieldSpec]::new();if($null -ne $field.Name){$f.Name=$field.Name};$f.Offset=$field.Offset;$cl.Fields.Add($f)};$cl})
 $classes=[Collections.Generic.List[FgoGuestMemory+ClassSpec]]::new()
 foreach($path in @('result-cache.json','result-navigation-cache.json')){
  $full=Join-Path $repo ('artifacts/runtime/fgo-memory/'+$path);if(-not(Test-Path -LiteralPath $full)){continue};$saved=Get-Content -Raw $full|ConvertFrom-Json;if(-not(Same-Process $saved)){continue}
  foreach($entry in @($saved.classes)){
   if($null -eq $entry -or @($classes|Where-Object Address -eq $entry.Address).Count){continue};$cl=[FgoGuestMemory+ClassSpec]::new()
   foreach($key in @('Name','Namespace','Address','Parent','StaticFields','InstanceSize')){$cl.$key=$entry.$key}
   foreach($field in $entry.Fields){$f=[FgoGuestMemory+FieldSpec]::new();foreach($key in @('Name','NameError','Offset','Type','NamePointer')){if($null -ne $field.$key){$f.$key=$field.$key}};$cl.Fields.Add($f)};$classes.Add($cl)
  }
 }
 $state=([FgoBattleReader]::CreateResultReader($t.hostPid,$root,$schema,$classes)).ReadResultNavigation([Convert]::ToUInt64(($Environment -replace '^0x',''),16))
 $end=Get-FgoMemoryTarget;if($end.hostPid -ne $t.hostPid -or $end.hostStartedAt -ne $t.hostStartedAt -or $end.guestPid -ne $t.guestPid -or $end.guestStartTicks -ne $t.guestStartTicks){throw 'Process changed during read'}
 $cachePath=Join-Path $repo 'artifacts/runtime/fgo-memory/result-navigation-cache.json';$temp=$cachePath+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
 @{hostPid=$t.hostPid;hostStartedAt=$t.hostStartedAt;guestPid=$t.guestPid;guestStartTicks=$t.guestStartTicks;classes=@($classes)}|ConvertTo-Json -Depth 7|Set-Content -Encoding utf8 $temp
 Move-Item -LiteralPath $temp -Destination $cachePath -Force
 Write-Screen $state $t
}catch{@{status='unavailable';reason=$_.Exception.Message}|ConvertTo-Json;exit 2}
finally{if($context){$context.session.Dispose()}}
