#requires -Version 7
param([Parameter(Mandatory)][string]$Environment)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;$lib=Join-Path $repo 'tools/fgo-memory'
. (Join-Path $lib 'Get-FgoMemoryTarget.ps1');$t=Get-FgoMemoryTarget
if($t.versionCode -in @(500,501,502,503,504,505,506)){
 . (Join-Path $lib 'Start-FgoAutomationSession.ps1')
 $ctx=New-FgoAutomationContext $repo -InspectRuntime
 try{
  $r=$ctx.session.Reader.ReadCommandReceipt([Convert]::ToUInt64(($Environment -replace '^0x',''),16))
  Assert-FgoAutomationProcess $ctx
  @{environment=$r.Environment;battlePhase=$r.BattlePhase;turn=$r.Turn;wave=$r.Wave;selectedCards=@($r.SelectedCards);guestPid=$ctx.target.guestPid}|ConvertTo-Json -Depth 4
  return
 }finally{$ctx.session.Dispose()}
}
$c=Get-Content (Join-Path $repo 'artifacts/runtime/fgo-memory/reader-cache.json') -Raw|ConvertFrom-Json
if($t.versionCode -ne 498 -or $c.hostPid -ne $t.hostPid -or ([DateTimeOffset]$c.hostStartedAt).UtcDateTime -ne ([DateTimeOffset]$t.hostStartedAt).UtcDateTime -or $c.guestPid -ne $t.guestPid -or $c.guestStartTicks -ne $t.guestStartTicks){throw 'Expired command receipt context'}
Add-Type -Path @((Join-Path $lib 'GuestMemory.cs'),(Join-Path $lib 'BattleReader.cs'))
$r=[FgoGuestMemory+PagingRoot]::new();foreach($p in $c.root.PSObject.Properties){$r.($p.Name)=$p.Value}
$schemaFile=Get-Content (Join-Path $lib 'runtime-schema-498.json') -Raw|ConvertFrom-Json
$schema=[FgoGuestMemory+ClassSpec[]]@($schemaFile.classes|ForEach-Object {$class=[FgoGuestMemory+ClassSpec]::new();$class.Name=$_.Name;$class.Namespace=$_.Namespace;$class.InstanceSize=$_.InstanceSize;foreach($field in $_.Fields){$f=[FgoGuestMemory+FieldSpec]::new();if($null -ne $field.Name){$f.Name=$field.Name};$f.Offset=$field.Offset;$class.Fields.Add($f)};$class})
$result=([FgoBattleReader]::new($t.hostPid,$r,$schema)).ReadCommandReceipt([Convert]::ToUInt64(($Environment -replace '^0x',''),16))
$end=Get-FgoMemoryTarget
if($end.hostPid -ne $t.hostPid -or $end.hostStartedAt -ne $t.hostStartedAt -or $end.guestPid -ne $t.guestPid -or $end.guestStartTicks -ne $t.guestStartTicks){throw 'Process changed during receipt read'}
@{environment=$result.Environment;battlePhase=$result.BattlePhase;turn=$result.Turn;wave=$result.Wave;selectedCards=@($result.SelectedCards);guestPid=$t.guestPid}|ConvertTo-Json -Depth 4
