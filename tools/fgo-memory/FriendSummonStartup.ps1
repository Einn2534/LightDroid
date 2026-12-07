function Get-FgoFriendSummonWorkerFailure([string]$Logs,[int]$ExitCode){
 $stdout=Join-Path $Logs 'stdout.json';$stderr=Join-Path $Logs 'stderr.txt'
 if(Test-Path -LiteralPath $stdout){
  try{$result=Get-Content -LiteralPath $stdout -Raw|ConvertFrom-Json;if($result.reason){return [string]$result.reason}}catch{}
 }
 if(Test-Path -LiteralPath $stderr){$message=(Get-Content -LiteralPath $stderr -Raw).Trim();if($message){return $message}}
 return "Worker exited with code $ExitCode without a startup result"
}
function Wait-FgoFriendSummonWorkerStartup($Child,[string]$StatePath,[string]$Logs,[int]$Seconds=30){
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)
 do{
  $Child.Refresh()
  if(Test-Path -LiteralPath $StatePath){
   $s=Get-Content -LiteralPath $StatePath -Raw|ConvertFrom-Json
   if($s.workerPid -eq $Child.Id -and ([DateTimeOffset]$s.workerStartedAt).UtcDateTime -eq $Child.StartTime.ToUniversalTime() -and $s.status -cne 'starting'){
    if($s.status -ceq 'stopped'){throw "Friend summon stopped: $($s.reason)`nLogs: $Logs"}
    return @{status=$s.status;pid=$Child.Id;state=$StatePath;logs=$Logs;reason=$s.reason}
   }
  }
  if($Child.HasExited){
   $Child.WaitForExit()
   $reason=Get-FgoFriendSummonWorkerFailure $Logs $Child.ExitCode
   throw "Friend summon could not start: $reason`nLogs: $Logs"
  }
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw "Worker startup pending; inspect $StatePath before another launch"
}
function Assert-FgoFriendSummonSavedTarget($Saved,$Target){
 if($Saved.versionCode -ne 505 -or $Target.versionCode -ne $Saved.versionCode){throw 'Unsupported or changed build during summon reconciliation'}
 if($Saved.target){foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Target.$key){throw "Previous summon belongs to another process: $key"}}}
}
function Get-FgoFriendSummonResumeState($Saved,$Frame,$Target){
 Assert-FgoFriendSummonSavedTarget $Saved $Target
 if($Saved.pending.kind -cne 'result' -or $Saved.pending.count -ne 100 -or $Saved.pending.cost -ne 20000 -or $Saved.completedBatches -lt 1 -or $Saved.completedSummons -ne [long]$Saved.completedBatches*100 -or $Saved.friendPointsUsed -ne [long]$Saved.completedBatches*20000 -or [long]$Saved.initialPoints-$Frame.Points -ne $Saved.friendPointsUsed){throw 'Previous confirmed summon accounting is inconsistent'}
 $null=Get-FgoFriendSummonStep $Frame $Saved.pending
 return $Saved|ConvertTo-Json -Depth 10|ConvertFrom-Json -AsHashtable
}
function Get-FgoFriendSummonReconciledState($Saved,$Frame,$Target){
 if($Saved.pending.kind -cne 'confirm'){throw 'Previous summon does not need delivery reconciliation'}
 Assert-FgoFriendSummonSavedTarget $Saved $Target
 if($Saved.pending.count -ne 100 -or $Saved.pending.cost -ne 20000 -or $Saved.completedBatches -lt 0 -or $Saved.completedSummons -ne [long]$Saved.completedBatches*100 -or $Saved.friendPointsUsed -ne [long]$Saved.completedBatches*20000 -or [long]$Saved.initialPoints-$Saved.friendPointsUsed -ne $Saved.pending.before.Points){throw 'Previous summon accounting is inconsistent'}
 $receipt=Get-FgoFriendSummonStep $Frame $Saved.pending
 if($receipt.kind -cne 'receipt'){throw 'Previous summon delivery is still unconfirmed; no retry was sent'}
 if([long]$Saved.initialPoints-$Frame.Points -ne [long]$Saved.friendPointsUsed+$receipt.cost){throw 'Previous summon balance does not match its accounting'}
 $value=$Saved|ConvertTo-Json -Depth 10|ConvertFrom-Json -AsHashtable
 $value.completedBatches++;$value.completedSummons+=$receipt.count;$value.friendPointsUsed+=$receipt.cost
 $value.pending.kind='result';$value.pending.response=$receipt.response;$value.lastPoints=$Frame.Points
 $value.status='stopped';$value.reason='previous-summon-confirmed-read-only';$value.unconfirmedSummon=$false
 $value.updatedAt=[DateTimeOffset]::UtcNow.ToString('o')
 return $value
}
function Repair-FgoFriendSummonPending($Context,[string]$StatePath){
 $saved=Get-Content -LiteralPath $StatePath -Raw|ConvertFrom-Json -AsHashtable
 if($saved.pending.kind -cne 'confirm'){return @{status='not-needed';gameInputs=0}}
 $first=Read-FgoFriendSummonFrame $Context
 $null=Get-FgoFriendSummonReconciledState $saved $first $Context.target
 $fresh=Read-FgoFriendSummonFrame $Context
 foreach($key in @('Root','Control','Owner','GachaId','SubId','Points','Stone','Response','ResponseCount')){if($first.$key -cne $fresh.$key){throw 'Previous summon changed during read-only reconciliation'}}
 $reconciled=Get-FgoFriendSummonReconciledState $saved $fresh $Context.target
 $latest=Get-Content -LiteralPath $StatePath -Raw|ConvertFrom-Json -AsHashtable
 if(($latest|ConvertTo-Json -Depth 10 -Compress) -cne ($saved|ConvertTo-Json -Depth 10 -Compress)){throw 'Previous summon record changed during reconciliation'}
 $dir=Join-Path (Split-Path $StatePath -Parent) ('reconciliations/'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $dir -Force|Out-Null
 Copy-Item -LiteralPath $StatePath -Destination (Join-Path $dir 'before-state.json')
 $reconciled.reconciliation=@{at=$reconciled.updatedAt;gameInputs=0;evidence=$dir;count=100;cost=20000;response=$fresh.Response}
 $reconciled|ConvertTo-Json -Depth 10|Set-Content -LiteralPath (Join-Path $dir 'confirmed-state.json') -Encoding utf8
 $temp=$StatePath+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
 $reconciled|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp -Encoding utf8
 [IO.File]::Move($temp,$StatePath,$true)
 return @{status='reconciled';completedBatches=$reconciled.completedBatches;completedSummons=$reconciled.completedSummons;friendPointsUsed=$reconciled.friendPointsUsed;gameInputs=0;evidence=$dir}
}
