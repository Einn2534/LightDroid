# Notification text is data only. Never execute commands taken from a notification.
function ConvertFrom-FgoNotificationDump {
 param([Parameter(Mandatory)][string]$Dump)
 if($Dump -notmatch '^Current Notification Manager state'){throw 'Invalid notification dump'}
 $lines=$Dump -split "`n";$active=[Collections.Generic.List[string]]::new();$inList=$false;$indent=0
 foreach($line in $lines){
  if($line -match '^(\s*)Notification List:\s*$'){$inList=$true;$indent=$Matches[1].Length;continue}
  if(-not $inList){continue}
  if($line.Trim() -and ($line.Length-$line.TrimStart().Length) -le $indent){break}
  $active.Add($line)
 }
 $section=$active -join "`n"
 $pattern='(?ms)^\s*NotificationRecord\([^\r\n]*?\bpkg=(?<package>[^\s)]+)[^\r\n]*\r?\n(?<body>.*?)(?=^\s*NotificationRecord\(|\z)'
 foreach($record in [regex]::Matches($section,$pattern)){
  if($record.Groups['package'].Value -cne 'com.aniplex.fategrandorder'){continue}
  $body=$record.Groups['body'].Value
  $key=[regex]::Match($body,'(?m)^\s*key=(.+?)\s*$').Groups[1].Value
  $posted=[regex]::Match($body,'(?m)^\s*mUpdateTimeMs=(\d+)\s*$').Groups[1].Value
  $fields=@([regex]::Matches($body,'(?m)^\s*android\.(?:title|text|bigText|subText)=([^\r\n]*)')|ForEach-Object {$_.Groups[1].Value})
  $text=($fields -join ' ').Normalize([Text.NormalizationForm]::FormKC)
  # A completed recovery, not a campaign announcement or remaining-time notice.
  $resource='(?:(?<![a-z])AP(?![a-z])|スタミナ|行動力)'
  $recovered=$text -match ('(?i)'+$resource+'\s*(?:が|は|の)?\s*(?:全て|すべて|最大まで|完全に|全)?\s*(?:回復(?:しました|した|完了)|快しました|満タンになりました)|\bAP\b\s*(?:is\s+)?(?:fully\s+(?:restored|recovered)|full\b)')
  if(-not $recovered){continue}
  if(-not $key -or -not $posted){throw 'Recovery notification lacks a stable key or post time'}
  $id=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($key+'|'+$posted)))
  [pscustomobject]@{id=$id;key=$key;postedAtMs=[long]$posted;text=$text}
 }
}

function Write-FgoNotificationState {
 param([string]$Path,$State)
 $parent=Split-Path $Path -Parent;[IO.Directory]::CreateDirectory($parent)|Out-Null
 $temp=$Path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
 try{
  [IO.File]::WriteAllText($temp,($State|ConvertTo-Json -Depth 8),[Text.UTF8Encoding]::new($false))
  for($attempt=0;$attempt -lt 8;$attempt++){
   try{[IO.File]::Move($temp,$Path,$true);return}
   catch [IO.IOException],[UnauthorizedAccessException]{
    if($attempt -ge 7){throw}
    Start-Sleep -Milliseconds (40*($attempt+1))
   }
  }
 }finally{
  if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}
 }
}

function Test-FgoNotificationAttemptBlocked {
 param($State)
 if($State.lastAttempt.status -eq 'claimed'){return $true}
 if($State.lastAttempt.status -ne 'failed'){return $false}
 return -not ($State.lastAttempt.id -and $State.resumeAcknowledgement.attemptId -eq $State.lastAttempt.id -and $State.resumeAcknowledgement.acknowledgedAt)
}

function Confirm-FgoNotificationFailure {
 param([Parameter(Mandatory)][string]$StatePath,
  [Parameter(Mandatory)][ValidatePattern('^[a-fA-F0-9]{32}$')][string]$AttemptId)
 # Explicit inspection acknowledgement resumes monitoring only, never this run.
 $mutex=[Threading.Mutex]::new($false,'Local\LightDroid-FgoStaminaNotification');$locked=$false
 try{
  try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true}
  if(-not $locked){throw 'Notification check is active; cannot acknowledge a failure'}
  $state=Get-Content -LiteralPath $StatePath -Raw|ConvertFrom-Json -AsHashtable
  if($state.schemaVersion -ne 1 -or -not $state.ContainsKey('handled') -or -not $state.armedAtMs){throw 'Invalid monitor state; refusing to forget earlier runs'}
  $attempt=$state.lastAttempt
  if($attempt.id -ne $AttemptId -or $attempt.status -ne 'failed' -or -not $attempt.finishedAt){throw 'Only the exact finished failed attempt can be acknowledged'}
  if(@($attempt.notifications).Count -eq 0 -or @($attempt.notifications|Where-Object {-not $_.id -or $_.id -notin $state.handled}).Count){throw 'Failed notification is not durably handled; refusing to resume'}
  if(-not (Test-FgoNotificationAttemptBlocked $state)){return}
  $ack=@{attemptId=$AttemptId;acknowledgedAt=[DateTimeOffset]::UtcNow.ToString('o')}
  $archive=Join-Path (Split-Path $StatePath -Parent) ('acknowledged-failures/'+$AttemptId+'.json')
  if(-not (Test-Path -LiteralPath $archive)){Write-FgoNotificationState $archive @{attempt=$attempt;acknowledgement=$ack}}
  $state.resumeAcknowledgement=$ack
  Write-FgoNotificationState $StatePath $state
 }finally{if($locked){$mutex.ReleaseMutex()};$mutex.Dispose()}
}

function Invoke-FgoNotificationDecision {
 param([string]$StatePath,[object[]]$Notifications=@(),[switch]$Initialize,[switch]$Execute,[scriptblock]$Run)
 $now=[DateTimeOffset]::UtcNow
 if(-not (Test-Path -LiteralPath $StatePath)){
  if(-not $Initialize){throw 'Monitor is not initialized; use -Initialize first'}
  $state=@{schemaVersion=1;armedAtMs=$now.ToUnixTimeMilliseconds();handled=@($Notifications|ForEach-Object {$_.id});lastAttempt=$null}
  Write-FgoNotificationState $StatePath $state
  return @{status='armed';existingNotificationsIgnored=$Notifications.Count;statePath=$StatePath}
 }
 $state=Get-Content -LiteralPath $StatePath -Raw|ConvertFrom-Json -AsHashtable
 if($state.schemaVersion -ne 1 -or -not $state.ContainsKey('handled') -or -not $state.armedAtMs){throw 'Invalid monitor state; refusing to forget earlier runs'}
 if(Test-FgoNotificationAttemptBlocked $state){
  return @{status='attention-required';reason='Previous run failed or was interrupted; do not retry automatically';attempt=$state.lastAttempt}
 }
 $pending=@($Notifications|Where-Object {$_.postedAtMs -ge $state.armedAtMs -and $_.id -notin $state.handled})
 if($pending.Count -eq 0){return @{status='waiting';recoveryNotifications=$Notifications.Count;statePath=$StatePath}}
 if(-not $Execute){return @{status='notification-ready';notifications=$pending;statePath=$StatePath}}
 if(-not $Run){throw 'A run action is required'}
 # Persist the claim before any game action, so crashes cannot replay it.
 $state.handled=@($state.handled)+@($pending.id)
 $state.lastAttempt=@{id=[guid]::NewGuid().ToString('N');status='claimed';startedAt=$now.ToString('o');notifications=$pending}
 Write-FgoNotificationState $StatePath $state
 try{
  $result=& $Run
  if($result.status -ne 'completed'){throw ('FGO flow did not complete: '+($result|ConvertTo-Json -Compress -Depth 4))}
  $state.lastAttempt.status='completed';$state.lastAttempt.result=$result
 }catch{
  $state.lastAttempt.status='failed';$state.lastAttempt.reason=$_.Exception.GetBaseException().Message
 }
 $state.lastAttempt.finishedAt=[DateTimeOffset]::UtcNow.ToString('o')
 Write-FgoNotificationState $StatePath $state
 return @{status=$state.lastAttempt.status;attempt=$state.lastAttempt;statePath=$StatePath}
}
