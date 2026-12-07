#requires -Version 7
[CmdletBinding()]
param([ValidateSet('Start','Stop','Status')][string]$Mode='Start',
 [ValidateRange(5,300)][int]$PollSeconds=15,[switch]$IfEnabled,
 [ValidatePattern('^[a-fA-F0-9]{32}$')][string]$AcknowledgeFailedAttemptId)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
if($AcknowledgeFailedAttemptId -and ($Mode -ne 'Start' -or $IfEnabled)){throw 'Failure acknowledgement requires an explicit Start, without -IfEnabled'}
. (Join-Path $repo 'tools/fgo-memory/StaminaNotification.ps1')
. (Join-Path $repo 'tools/fgo-memory/StaminaMonitor.ps1')
$root=Join-Path $repo 'artifacts/runtime/fgo-stamina-monitor'
$settingsPath=Join-Path $root 'monitor-settings.json';$statusPath=Join-Path $root 'monitor-status.json'
$worker=Join-Path $PSScriptRoot 'Watch-FgoStaminaNotification.ps1'
$control=[Threading.Mutex]::new($false,((Get-FgoMonitorMutexName $root)+'.Control'));$locked=$false
try{
 try{$locked=$control.WaitOne(10000)}catch [Threading.AbandonedMutexException]{$locked=$true}
 if(-not $locked){throw 'Another monitor start/stop request is running'}
 $settings=Get-FgoMonitorSettings $settingsPath
 $process=Get-FgoMonitorProcess $statusPath $worker
 if($Mode -eq 'Status'){
  $saved=if(Test-Path -LiteralPath $statusPath){Get-Content -LiteralPath $statusPath -Raw|ConvertFrom-Json}else{$null}
  @{enabled=$settings.enabled;running=[bool]$process;pollSeconds=$settings.pollSeconds;monitor=$saved}|ConvertTo-Json -Depth 12;return
 }
 if($Mode -eq 'Stop'){
  $settings.enabled=$false;Write-FgoNotificationState $settingsPath $settings
  @{status=$(if($process){'stopping'}else{'stopped'});enabled=$false;message='Future checks disabled; an active farming run finishes before exit.'}|ConvertTo-Json;return
 }
 if($IfEnabled -and -not $settings.enabled){@{status='disabled'}|ConvertTo-Json;return}
 $settings.enabled=$true
 if($PSBoundParameters.ContainsKey('PollSeconds')){$settings.pollSeconds=$PollSeconds}
 Write-FgoNotificationState $settingsPath $settings
 if($process){
  if($AcknowledgeFailedAttemptId){throw 'Monitor is already running; failure acknowledgement was not applied'}
  @{status='already-running';processId=$process.Id;pollSeconds=$settings.pollSeconds}|ConvertTo-Json;return
 }
 # The child checks this same persistent claim; never clear it when restarting.
 $claimPath=Join-Path $root 'state.json'
 if($AcknowledgeFailedAttemptId){Confirm-FgoNotificationFailure -StatePath $claimPath -AttemptId $AcknowledgeFailedAttemptId}
 if(Test-Path -LiteralPath $claimPath){
  $claim=Get-Content -LiteralPath $claimPath -Raw|ConvertFrom-Json -AsHashtable
  if(Test-FgoNotificationAttemptBlocked $claim){throw 'Previous farming attempt needs inspection. Saved claim was preserved.'}
 }
 $launchRoot=Join-Path $root ('workers/'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $launchRoot -Force|Out-Null
 $child=Start-Process -FilePath (Join-Path $PSHOME 'pwsh.exe') -ArgumentList @('-NoProfile','-File',('"'+$worker+'"')) `
  -WorkingDirectory $repo -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $launchRoot 'stdout.log') -RedirectStandardError (Join-Path $launchRoot 'stderr.log')
 $deadline=[DateTimeOffset]::UtcNow.AddSeconds(10)
 do{
  $child.Refresh();if($child.HasExited){throw "Monitor exited (code $($child.ExitCode)); see $launchRoot"}
  $process=Get-FgoMonitorProcess $statusPath $worker
  if($process -and $process.Id -eq $child.Id){@{status='started';processId=$process.Id;pollSeconds=$settings.pollSeconds;logDirectory=$launchRoot}|ConvertTo-Json;return}
  Start-Sleep -Milliseconds 200
 }while([DateTimeOffset]::UtcNow -lt $deadline)
 throw "Monitor startup has not been confirmed; see $launchRoot. Do not start another copy."
}finally{if($locked){$control.ReleaseMutex()};$control.Dispose()}
