function ConvertTo-FgoClass($entry) {
 $cl=[FgoGuestMemory+ClassSpec]::new()
 foreach($key in @('Name','Namespace','Address','Parent','StaticFields','InstanceSize')){if($null -ne $entry.$key){$cl.$key=$entry.$key}}
 foreach($field in $entry.Fields){$f=[FgoGuestMemory+FieldSpec]::new();foreach($key in @('Name','NameError','Offset','Type','NamePointer')){if($null -ne $field.$key){$f.$key=$field.$key}};$cl.Fields.Add($f)};return $cl
}
function New-FgoAutomationContext([string]$Repo,[switch]$InspectRuntime) {
 $lib=Join-Path $Repo 'tools/fgo-memory';. (Join-Path $lib 'Get-FgoMemoryTarget.ps1')
 $target=Get-FgoMemoryTarget
 . (Join-Path $lib 'BattleSchema.ps1')
 $null=Get-FgoBattleSchema $target.versionCode $lib
 if($target.versionCode -in @(500,501,502,503,504,505,506)){
  . (Join-Path $lib 'BattleRuntime500.ps1')
  $ctx=New-FgoBattleRuntime500 -Repo $Repo -Target $target
  try{
   Assert-FgoAutomationProcess $ctx
   if($ctx.battle.Status -ne 'matched'){
    if($InspectRuntime){return $ctx}
    throw 'Runtime verified, but no active battle is ready. Open a fresh battle before running the fast command.'
   }
   $ctx.environment=[Convert]::ToUInt64($ctx.battle.EnvironmentAddress.Substring(2),16)
   $ctx.control=$ctx.session.Reader.ReadControl($ctx.environment)
   if($InspectRuntime){return $ctx}
   if($ctx.control.BattlePhase -ne 'Faze_Tactical' -or $ctx.control.PlayerPhase -ne 'Wait_Select'){throw 'Battle is not awaiting skill input; no game input sent'}
   return $ctx
  }catch{$ctx.session.Dispose();throw}
 }
 if(-not ('FgoAutomationSession' -as [type])){Add-Type -Path @('GuestMemory.cs','HostMemory.cs','BattleReader.cs','SkillTargetReader.cs','ResultReader.cs','ResultNavigationReader.cs','AutomationSession.cs'|ForEach-Object {Join-Path $lib $_})}
 $cache=Get-Content -Raw (Join-Path $Repo 'artifacts/runtime/fgo-memory/reader-cache.json')|ConvertFrom-Json
 function Same-Process($saved){$saved.hostPid -eq $target.hostPid -and ([DateTimeOffset]$saved.hostStartedAt).UtcDateTime -eq ([DateTimeOffset]$target.hostStartedAt).UtcDateTime -and $saved.guestPid -eq $target.guestPid -and $saved.guestStartTicks -eq $target.guestStartTicks}
 if(-not(Same-Process $cache)){throw 'The game process changed; run Read-FgoBattle.ps1 once to rediscover it'}
 $root=[FgoGuestMemory+PagingRoot]::new();foreach($p in $cache.root.PSObject.Properties){$root.($p.Name)=$p.Value}
 $schema=Get-Content -Raw (Join-Path $lib 'runtime-schema-498.json')|ConvertFrom-Json
 $classes=[FgoGuestMemory+ClassSpec[]]@($schema.classes|ForEach-Object {ConvertTo-FgoClass $_})
 $seeds=[Collections.Generic.List[FgoGuestMemory+ClassSpec]]::new()
 foreach($file in @('result-cache.json','result-navigation-cache.json','automation-metadata-cache.json')){
  $path=Join-Path $Repo ('artifacts/runtime/fgo-memory/'+$file);if(-not(Test-Path -LiteralPath $path)){continue};$saved=Get-Content -Raw $path|ConvertFrom-Json
  if(Same-Process $saved){foreach($entry in $saved.classes){$seeds.Add((ConvertTo-FgoClass $entry))}}
 }
 $session=[FgoAutomationSession]::new($target.hostPid,$root,$classes,$seeds.ToArray())
 try{
  $owners=[uint64[]]@($cache.owners);$battle=$null
  try{$battle=$session.Reader.ReadParty($owners,$true,$false)}catch{}
  if($null -eq $battle -or $battle.Status -ne 'matched'){
   $regions=[FgoMemoryProbe]::Probe($target.hostPid,1);$candidates=[FgoMemoryProbe]::Discover($target.hostPid,$regions,4096)
   $owners=[uint64[]]@($candidates|Where-Object {([uint64]$_.Words[37]+([uint64]$_.Words[38] -shl 32)) -eq $cache.actorClass}|ForEach-Object {[uint64]$_.Words[299]+([uint64]$_.Words[300] -shl 32)}|Where-Object {$_}|Sort-Object -Unique)
   $battle=$session.Reader.ReadParty($owners,$true,$false)
  }
  if($battle.Status -ne 'matched'){throw 'One live battle is required'}
  $environment=[Convert]::ToUInt64($battle.EnvironmentAddress.Substring(2),16)
  $control=$session.Reader.ReadControl($environment)
  return @{target=$target;session=$session;battle=$battle;environment=$environment;control=$control;repo=$Repo;adb=(Join-Path $env:LOCALAPPDATA 'LightDroid/android-sdk/platform-tools/adb.exe')}
 }catch{$session.Dispose();throw}
}
function Save-FgoAutomationMetadata($Context) {
 if($Context.target.versionCode -in @(500,501,502,503,504,505,506)){
  . (Join-Path $Context.repo 'tools/fgo-memory/BattleRuntime500.ps1')
  Save-FgoBattleRuntime500 $Context
  return
 }
 $t=$Context.target;$path=Join-Path $Context.repo 'artifacts/runtime/fgo-memory/automation-metadata-cache.json';$temp=$path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
 @{hostPid=$t.hostPid;hostStartedAt=$t.hostStartedAt;guestPid=$t.guestPid;guestStartTicks=$t.guestStartTicks;classes=@($Context.session.Metadata())}|ConvertTo-Json -Depth 7|Set-Content -Encoding utf8 $temp
 Move-Item -LiteralPath $temp -Destination $path -Force
}
function Assert-FgoAutomationProcess($Context) {
 $t=$Context.target;$p=Get-Process -Id $t.hostPid
 if([Math]::Abs(($p.StartTime.ToUniversalTime()-([DateTimeOffset]$t.hostStartedAt).UtcDateTime).TotalSeconds) -gt 1){throw 'Emulator process changed'}
 $lines=@(& $Context.adb -s $t.device.serial shell "pidof com.aniplex.fategrandorder; cat /proc/$($t.guestPid)/stat")
 if($LASTEXITCODE -ne 0 -or $lines.Count -ne 2 -or $lines[0].Trim() -ne [string]$t.guestPid -or $lines[1] -notmatch '^\d+ \(.+\) (.+)$'){throw 'Game process changed'}
 $fields=$Matches[1] -split ' ';if($fields.Count -lt 20 -or $fields[19] -ne [string]$t.guestStartTicks){throw 'Game process start changed'}
}
function ConvertTo-FgoAutomationBattle($Value,$Context) {
 @{status=$(if($Value.Status -eq 'matched'){'auto-discovered'}else{$Value.Status});environment=$Value.EnvironmentAddress;dataAddress=$Value.DataAddress;environments=$Value.Environments;guestPid=$Context.target.guestPid;deviceId=$Context.target.deviceId;turn=$Value.Turn;wave=$Value.Wave;battlePhase=$Value.BattlePhase;
  members=@($Value.Members|ForEach-Object {@{position=$_.Position;slot=$_.Slot;uniqueId=$_.UniqueId;servantId=$_.ServantId;hp=$_.Hp;npPercent=$_.NpPercent;skills=@($_.Skills)}});masterSkills=@($Value.MasterSkills);
  cardsStatus=$Value.CardsStatus;cardSelectionLimit=$Value.CardSelectionLimit;selectedCards=@($Value.SelectedCards);cards=@($Value.Cards)}
}
function ConvertTo-FgoAutomationTarget($Value,$Context) {
 $out=@{guestPid=$Context.target.guestPid};foreach($field in $Value.GetType().GetFields()){$out[$field.Name]=$field.GetValue($Value)};return $out
}
