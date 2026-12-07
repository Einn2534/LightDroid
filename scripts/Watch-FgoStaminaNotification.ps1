#requires -Version 7
[CmdletBinding()]
param()
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'tools/fgo-memory/StaminaNotification.ps1')
. (Join-Path $repo 'tools/fgo-memory/StaminaMonitor.ps1')
$root=Join-Path $repo 'artifacts/runtime/fgo-stamina-monitor'
$settingsPath=Join-Path $root 'monitor-settings.json';$statusPath=Join-Path $root 'monitor-status.json'
$eventPath=Join-Path $root 'monitor-events.jsonl'
$mutex=[Threading.Mutex]::new($false,(Get-FgoMonitorMutexName $root));$locked=$false
$self=Get-Process -Id $PID
$snapshot=@{schemaVersion=1;processId=$PID;processStartedAt=$self.StartTime.ToUniversalTime().ToString('o');
 executable=$self.Path;workerPath=$PSCommandPath;status='starting';lastCheckAt=$null;lastResult=$null}
function Publish-MonitorStatus {
 $snapshot.updatedAt=[DateTimeOffset]::UtcNow.ToString('o')
 Write-FgoNotificationState $statusPath $snapshot
}
function Check-Notification {
 # ADB can launch a persistent server inheriting output handles. Read completed
 # child output from files instead of waiting indefinitely for pipe EOF.
 $checkDir=Join-Path $root ('checks/'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $checkDir -Force|Out-Null
 $outPath=Join-Path $checkDir 'stdout.log';$errPath=Join-Path $checkDir 'stderr.log';$child=$null
 try{
  $child=Start-Process -FilePath (Join-Path $PSHOME 'pwsh.exe') -ArgumentList @('-NoProfile','-File',('"'+(Join-Path $PSScriptRoot 'Invoke-FgoStaminaNotification.ps1')+'"'),'-Initialize','-Execute') -WindowStyle Hidden -PassThru -RedirectStandardOutput $outPath -RedirectStandardError $errPath
  $snapshot.checkProcessId=$child.Id;$snapshot.checkEvidence=$checkDir;$snapshot.status='checking';Publish-MonitorStatus
  $deadline=[DateTimeOffset]::UtcNow.AddMinutes(35)
  while(-not $child.WaitForExit(1000)){
   if([DateTimeOffset]::UtcNow -gt $deadline){
    $child.Kill($true);$child.WaitForExit();throw 'Notification check exceeded 35 minutes; inspect the saved claim before restarting'
   }
   # Disabling the watcher prevents another run, while the current flow finishes.
   $snapshot.status=if((Get-FgoMonitorSettings $settingsPath).enabled){'checking'}else{'stopping'}
   Publish-MonitorStatus
  }
  $outputUntil=[DateTimeOffset]::UtcNow.AddSeconds(3);$result=$null
  do{
   try{$raw=Get-Content -LiteralPath $outPath -Raw -Encoding utf8;$result=$raw|ConvertFrom-Json -AsHashtable}catch{$result=$null}
   if($result -and $result.status){break};Start-Sleep -Milliseconds 100
  }while([DateTimeOffset]::UtcNow -lt $outputUntil)
  $errorText=Get-Content -LiteralPath $errPath -Raw -Encoding utf8
  if(-not $result -or -not $result.status){throw "Invalid notification check response (exit $($child.ExitCode)): $errorText"}
  if($child.ExitCode -ne 0 -and $result.status -notin @('unavailable','failed','attention-required')){throw "Notification check failed (exit $($child.ExitCode)): $errorText"}
  return $result
 }finally{
  # Do not leave a game-control child orphaned if the watcher itself fails.
  if($child){if(-not $child.HasExited){$child.Kill($true);$child.WaitForExit()};$child.Dispose()};$snapshot.Remove('checkProcessId')
  try{$checksRoot=Join-Path $root 'checks';if(Test-Path -LiteralPath $checksRoot){Get-ChildItem -LiteralPath $checksRoot -Directory|Sort-Object LastWriteTimeUtc -Descending|Select-Object -Skip 50|Remove-Item -Recurse -Force -ErrorAction SilentlyContinue}}catch{}
 }
}
try{
 try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true}
 if(-not $locked){return}
 Publish-MonitorStatus
 $outcome=Invoke-FgoMonitorLoop -GetSettings {Get-FgoMonitorSettings $settingsPath} -Check {Check-Notification} -Report {
  param($result,$changed)
  $snapshot.status=$result.status;$snapshot.lastResult=$result;$snapshot.lastCheckAt=[DateTimeOffset]::UtcNow.ToString('o')
  Publish-MonitorStatus
  if($changed){@{at=$snapshot.lastCheckAt;result=$result}|ConvertTo-Json -Depth 10 -Compress|Add-Content -LiteralPath $eventPath -Encoding utf8}
 } -Wait {
  param($seconds)
  $until=[DateTimeOffset]::UtcNow.AddSeconds($seconds)
  while([DateTimeOffset]::UtcNow -lt $until -and (Get-FgoMonitorSettings $settingsPath).enabled){Start-Sleep -Milliseconds 250}
 }
 $snapshot.status=$outcome;Publish-MonitorStatus
}catch{
 if($locked){$snapshot.status='unavailable';$snapshot.error=$_.Exception.GetBaseException().Message;Publish-MonitorStatus}
 throw
}finally{if($locked){$mutex.ReleaseMutex()};$mutex.Dispose()}
