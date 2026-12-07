# Shared local-monitor control. Notification deduplication remains in state.json.
function Get-FgoMonitorSettings {
 param([string]$Path)
 if(-not (Test-Path -LiteralPath $Path)){return @{schemaVersion=1;enabled=$false;pollSeconds=15}}
 $value=Get-Content -LiteralPath $Path -Raw|ConvertFrom-Json -AsHashtable
 if($value.schemaVersion -ne 1 -or $value.enabled -isnot [bool] -or $value.pollSeconds -isnot [long] -and $value.pollSeconds -isnot [int] -or $value.pollSeconds -lt 5 -or $value.pollSeconds -gt 300){throw 'Invalid local notification monitor settings'}
 return $value
}

function Get-FgoMonitorMutexName {
 param([string]$RuntimeRoot)
 $key=[IO.Path]::GetFullPath($RuntimeRoot).TrimEnd('\','/').ToUpperInvariant()
 $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($key)))
 return 'Local\LightDroid-FgoStaminaMonitor-'+$hash.Substring(0,16)
}

function Get-FgoMonitorProcess {
 param([string]$StatusPath,[string]$WorkerPath)
 if(-not (Test-Path -LiteralPath $StatusPath)){return $null}
 $value=Get-Content -LiteralPath $StatusPath -Raw|ConvertFrom-Json
 if(-not $value.processId -or -not $value.processStartedAt -or $value.workerPath -ne $WorkerPath){return $null}
 $process=Get-Process -Id $value.processId -ErrorAction SilentlyContinue
 if(-not $process -or $process.Path -ne $value.executable -or
  $process.StartTime.ToUniversalTime().Ticks -ne ([DateTimeOffset]$value.processStartedAt).UtcDateTime.Ticks){return $null}
 $command=Get-CimInstance Win32_Process -Filter "ProcessId=$($process.Id)"
 if(-not $command -or $command.CommandLine -notlike ('*"'+$WorkerPath+'"*')){return $null}
 return $process
}

function Invoke-FgoMonitorLoop {
 param([scriptblock]$GetSettings,[scriptblock]$Check,[scriptblock]$Report,[scriptblock]$Wait)
 $previous=$null
 while(($settings=& $GetSettings).enabled){
  try{$result=& $Check}catch{$result=@{status='unavailable';reason=$_.Exception.GetBaseException().Message}}
  if(-not $result -or -not $result.status){$result=@{status='unavailable';reason='Notification check returned no status'}}
  # PowerShell hashtable/JSON property order can change in each check process.
  $key=[ordered]@{status=$result.status;reason=$result.reason;count=$result.recoveryNotifications;
   attemptId=$result.attempt.id;attemptStatus=$result.attempt.status;attemptReason=$result.attempt.reason}|ConvertTo-Json -Compress
  & $Report $result ($key -cne $previous)
  $previous=$key
  # A failed or interrupted game action needs inspection. Never replay it.
  if($result.status -in @('failed','attention-required')){return 'attention-required'}
  & $Wait $settings.pollSeconds
 }
 return 'stopped'
}
