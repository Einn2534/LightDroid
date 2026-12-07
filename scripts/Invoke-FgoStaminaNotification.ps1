#requires -Version 7
[CmdletBinding()]
param([switch]$Initialize,[switch]$Execute)
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'tools/fgo-memory/StaminaNotification.ps1')
$statePath=Join-Path $repo 'artifacts/runtime/fgo-stamina-monitor/state.json'
$mutex=[Threading.Mutex]::new($false,'Local\LightDroid-FgoStaminaNotification');$locked=$false
try{
 try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true}
 if(-not $locked){@{status='busy'}|ConvertTo-Json;return}
 $id='7ff1727df7b64fe5bf50979236450db0'
 $devices=Invoke-RestMethod 'http://127.0.0.1:5077/api/devices' -TimeoutSec 5
 $device=@($devices|Where-Object id -eq $id)
 if($device.Count -ne 1 -or $device[0].status -ne 'Running'){@{status='device-offline'}|ConvertTo-Json;return}
 $device=$device[0]
 if($device.serial -notmatch '^emulator-(\d+)$' -or [int]$Matches[1] -ne $device.consolePort -or $device.consolePort % 2 -ne 0 -or $device.consolePort -lt 5554 -or $device.consolePort -gt 5682){throw 'Invalid registered device serial'}
 $sdk=Join-Path $env:LOCALAPPDATA 'LightDroid/android-sdk'
 $launcher=Get-Process -Id $device.processId
 if($launcher.Path -ne (Join-Path $sdk 'emulator/emulator.exe') -or [Math]::Abs(($launcher.StartTime.ToUniversalTime()-([DateTimeOffset]$device.processStartedAt).UtcDateTime).TotalSeconds) -gt 1){throw 'Emulator launcher identity mismatch'}
 $adb=Join-Path $sdk 'platform-tools/adb.exe'
 function Adb-Read([string[]]$Arguments){
  $info=[Diagnostics.ProcessStartInfo]::new($adb);$info.UseShellExecute=$false;$info.CreateNoWindow=$true
  $info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true;$info.StandardOutputEncoding=[Text.Encoding]::UTF8
  foreach($a in (@('-s',$device.serial)+$Arguments)){$info.ArgumentList.Add($a)}
  $p=[Diagnostics.Process]::new();$p.StartInfo=$info
  try{
   if(-not $p.Start()){throw 'ADB did not start'}
   $stdout=$p.StandardOutput.ReadToEndAsync();$stderr=$p.StandardError.ReadToEndAsync()
   if(-not $p.WaitForExit(15000)){$p.Kill($true);$p.WaitForExit(3000)|Out-Null;throw 'ADB read timed out'}
   $output=if($stdout.Wait(3000)){$stdout.Result}else{''};$errorText=if($stderr.Wait(3000)){$stderr.Result}else{''}
   if($p.ExitCode -ne 0){throw "ADB read failed: $errorText"};return $output
  }finally{$p.Dispose()}
 }
 $name=Adb-Read @('emu','avd','name')
 $names=@($name -split "`n"|ForEach-Object Trim|Where-Object {$_ -and $_ -ne 'OK'})
 if($names.Count -ne 1 -or $names[0] -cne "lightdroid-$id"){throw 'Live AVD identity mismatch'}
 $dump=Adb-Read @('shell','dumpsys','notification','--noredact','--package','com.aniplex.fategrandorder')
 $notifications=@(ConvertFrom-FgoNotificationDump $dump)
 # Defer while another flow or a standalone battle operation owns the game.
 if($Execute){
  foreach($lockName in @('Local\LightDroid-FgoFlow','Local\LightDroid-FgoSkill')){
   $probe=[Threading.Mutex]::new($false,$lockName);$free=$false
   try{try{$free=$probe.WaitOne(0)}catch [Threading.AbandonedMutexException]{$free=$true};if(-not $free){@{status='busy'}|ConvertTo-Json;return}}
   finally{if($free){$probe.ReleaseMutex()};$probe.Dispose()}
  }
 }
 $result=Invoke-FgoNotificationDecision -StatePath $statePath -Notifications $notifications -Initialize:$Initialize -Execute:$Execute -Run {
  $runDir=Join-Path $repo ('artifacts/runtime/fgo-stamina-monitor/runs/'+[guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $runDir -Force|Out-Null
  $log=Join-Path $runDir 'flow.log';$flowRoot=Join-Path $repo 'artifacts/runtime/fgo-memory-flows'
  $before=@(Get-ChildItem -LiteralPath $flowRoot -Directory -ErrorAction SilentlyContinue|Select-Object -ExpandProperty Name)
  # Complete flows restart FGO before login and memory discovery.
  & (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $PSScriptRoot 'Start-FgoCoronationFullFlow.ps1') -Preset berserker7 -TimeoutSeconds 1800 -MaxRuns 50 -KeepAppOpen *> $log
  $code=$LASTEXITCODE
  $new=@(Get-ChildItem -LiteralPath $flowRoot -Directory|Where-Object Name -notin $before)
  if($code -ne 0 -or $new.Count -ne 1){throw "Automatic farming stopped (exit $code); see $log"}
  $receipt=Get-Content -LiteralPath (Join-Path $new[0].FullName 'result.json') -Raw|ConvertFrom-Json
  @{status=$receipt.status;runs=$receipt.runs;reason=$receipt.reason;cleanup=$receipt.cleanup;appStart=$receipt.appStart;evidence=$receipt.evidence;log=$log}
 }
 $result|ConvertTo-Json -Depth 9
 if($result.status -in @('failed','attention-required')){exit 2}
}catch{@{status='unavailable';reason=$_.Exception.GetBaseException().Message}|ConvertTo-Json;exit 2}
finally{if($locked){$mutex.ReleaseMutex()};$mutex.Dispose()}
