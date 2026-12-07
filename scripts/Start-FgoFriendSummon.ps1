#requires -Version 7
[CmdletBinding()]
param([switch]$Background,[switch]$Inspect,[ValidateRange(0,1000000)][int]$MaxBatches=0,[switch]$AcknowledgePending,[switch]$ReconcileOnly)
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$repo=Split-Path $PSScriptRoot -Parent;$lib=Join-Path $repo 'tools/fgo-memory'
$root=Join-Path $repo 'artifacts/runtime/fgo-friend-summon';$statePath=Join-Path $root 'state.json';$stopPath=Join-Path $root 'stop-requested'
. (Join-Path $lib 'FriendSummonStartup.ps1')
if($ReconcileOnly -and ($Background -or $Inspect -or $AcknowledgePending)){throw 'ReconcileOnly cannot be combined with Background, Inspect or AcknowledgePending'}
if($Background){
 if($Inspect){throw 'Inspection cannot run in the background'}
 New-Item -ItemType Directory -Path $root -Force|Out-Null
 $logs=Join-Path $root ('workers/'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $logs -Force|Out-Null
 $arguments=@('-NoProfile','-File',('"'+$PSCommandPath+'"'),'-MaxBatches',[string]$MaxBatches)
 if($AcknowledgePending){$arguments+='-AcknowledgePending'}
 $child=Start-Process -FilePath (Join-Path $PSHOME 'pwsh.exe') -ArgumentList $arguments -WorkingDirectory $repo -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $logs 'stdout.json') -RedirectStandardError (Join-Path $logs 'stderr.txt')
 Wait-FgoFriendSummonWorkerStartup $child $statePath $logs|ConvertTo-Json
 return
}
. (Join-Path $lib 'FlowRuntime.ps1')
. (Join-Path $lib 'FlowCommand.ps1')
. (Join-Path $lib 'FriendSummon.ps1')
$ctx=$null;$locked=$false;$state=$null;$dir=$null;$resume=$null
$mutex=[Threading.Mutex]::new($false,'Local\LightDroid-FgoFlow')
function Save-FriendSummonState {
 $script:state.updatedAt=[DateTimeOffset]::UtcNow.ToString('o');$temp=$statePath+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
 try{
  $script:state|ConvertTo-Json -Depth 8|Set-Content -LiteralPath $temp -Encoding utf8
  for($attempt=0;$attempt -lt 8;$attempt++){
   try{[IO.File]::Move($temp,$statePath,$true);return}
   catch [IO.IOException],[UnauthorizedAccessException]{
    if($attempt -ge 7){throw}
    Start-Sleep -Milliseconds (40*($attempt+1))
   }
  }
 }finally{
  if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue}
 }
}
function Check-FriendSummonStop {if(Test-Path -LiteralPath $stopPath){throw 'stop-requested'}}
function Record-FriendSummon([string]$Name,$Data){
 @{at=[DateTimeOffset]::UtcNow.ToString('o');name=$Name;data=$Data}|ConvertTo-Json -Depth 8 -Compress|Add-Content -LiteralPath (Join-Path $dir 'events.jsonl') -Encoding utf8
 Save-FriendSummonState
}
try {
 if(-not $Inspect){
  try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true}
  if(-not $locked){throw 'Another FGO automation is running'}
  if(Test-Path -LiteralPath $statePath){
   $old=Get-Content -LiteralPath $statePath -Raw|ConvertFrom-Json
   if($old.pending.kind -ceq 'confirm' -and -not $AcknowledgePending){
    $ctx=New-FgoFlowContext $repo;Initialize-FgoFriendSummonReader $ctx
    $repaired=Repair-FgoFriendSummonPending $ctx $statePath
    if($ReconcileOnly){$repaired|ConvertTo-Json;return}
    $old=Get-Content -LiteralPath $statePath -Raw|ConvertFrom-Json
   }
   if($old.pending.kind -ceq 'result' -and -not $ReconcileOnly -and -not $AcknowledgePending){
    if(-not $ctx){$ctx=New-FgoFlowContext $repo;Initialize-FgoFriendSummonReader $ctx}
    $resume=Get-FgoFriendSummonResumeState $old (Read-FgoFriendSummonFrame $ctx) $ctx.target
   }
  }
  if($ReconcileOnly){@{status='not-needed';gameInputs=0}|ConvertTo-Json;return}
  $dir=Join-Path $root ('runs/'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $dir -Force|Out-Null
  if(Test-Path -LiteralPath $statePath){Copy-Item -LiteralPath $statePath -Destination (Join-Path $dir 'previous-state.json')}
  Remove-Item -LiteralPath $stopPath -Force -ErrorAction SilentlyContinue
  $state=@{schemaVersion=1;status='starting';batchSize=100;costPerBatch=20000;skipAnimations=$true;skipTaps=0;skipPending=$null;completedBatches=0;completedSummons=0;friendPointsUsed=0;applesUsed=0;stoneUsed=0;pending=$null;maxBatches=$MaxBatches;evidence=$dir;workerPid=$PID;workerStartedAt=(Get-Process -Id $PID).StartTime.ToUniversalTime().ToString('o');reason=$null}
  if($resume){foreach($key in @('initialPoints','completedBatches','completedSummons','friendPointsUsed','applesUsed','stoneUsed','skipTaps','skipPending','pending')){if($resume.Contains($key)){$state[$key]=$resume[$key]}};$state.resumedFrom=$resume.evidence}
  Save-FriendSummonState
 }
 if(-not $ctx){$ctx=New-FgoFlowContext $repo}
 Initialize-FgoFriendSummonReader $ctx
 $frame=Read-FgoFriendSummonFrame $ctx
 $step=Get-FgoFriendSummonStep $frame $(if($resume){$resume.pending}else{$null})
 Save-FgoFlowContext $ctx
 if($Inspect){
  $b=$step.button
  $null=Get-FgoMemoryButton $frame.Ui -Text $b.Text -Type $b.Type -OwnedAddress $b.Address -OwnedPanel $b.Panel
  Assert-FgoFlowInputTarget $ctx
  @{status='ready';versionCode=$ctx.target.versionCode;batchSize=100;costPerBatch=20000;name=$frame.Name;points=$frame.Points;next=$step.kind;button=$step.button;gameInputs=0}|ConvertTo-Json -Depth 4;return
 }
 $state.status='running';$state.versionCode=$ctx.target.versionCode;$state.name=$frame.Name;if(-not $resume){$state.initialPoints=$frame.Points};$state.lastPoints=$frame.Points
 $state.target=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$state.target[$key]=[string]$ctx.target.$key}
 Record-FriendSummon 'started' @{name=$frame.Name;points=$frame.Points;maxBatches=$MaxBatches}
 $deadline=if($resume.pending.kind -ceq 'result'){[DateTimeOffset]::UtcNow.AddMinutes(30)}else{[DateTimeOffset]::UtcNow.AddSeconds(30)}
 $skipAttempts=[Collections.Generic.HashSet[string]]::new()
 if($resume){
  if($resume.skipPending.key){$null=$skipAttempts.Add([string]$resume.skipPending.key)}
  $oldEvents=Join-Path $resume.evidence 'events.jsonl'
  if(Test-Path -LiteralPath $oldEvents){foreach($line in Get-Content -LiteralPath $oldEvents){$event=$line|ConvertFrom-Json;if($event.name -ceq 'skip-input-attempt'){$null=$skipAttempts.Add([string]$event.data.key)}}}
 }
 while($true){
  Check-FriendSummonStop
  try{
  $frame=Read-FgoFriendSummonFrame $ctx;$state.lastPoints=$frame.Points
  $step=Get-FgoFriendSummonStep $frame $state.pending
  if($step.kind -ceq 'receipt'){
   $state.completedBatches++;$state.completedSummons+=$step.count;$state.friendPointsUsed+=$step.cost
   $state.pending.kind='result';$state.pending.response=$step.response
   Record-FriendSummon 'summon-confirmed' @{batch=$state.completedBatches;count=$step.count;cost=$step.cost;points=$frame.Points;response=$step.response}
   $deadline=[DateTimeOffset]::UtcNow.AddMinutes(30)
   continue
  }
  if($step.kind -ceq 'skip'){
   $skip=Invoke-FgoFriendSummonSkip $ctx $state.pending $skipAttempts {Check-FriendSummonStop} {
    param($name,$data)
    if($name -ceq 'skip-input-attempt'){$state.skipPending=$data}else{$state.skipPending=$null}
    if($name -ceq 'skip-input-sent'){$state.skipTaps++}
    Record-FriendSummon $name $data
   }
   if([DateTimeOffset]::UtcNow -ge $deadline){throw 'Summon animation did not finish before its deadline'}
   Start-Sleep -Milliseconds 750
   continue
  }
  if($step.kind -cin @('draw','confirm','repeat')){
   if($state.pending.kind -ceq 'result' -and $MaxBatches -gt 0 -and $state.completedBatches -ge $MaxBatches){$state.status='completed';$state.reason='batch-limit-reached';break}
   $sent=Invoke-FgoFriendSummonStep $ctx $state.pending $step.kind {Check-FriendSummonStop} {
    param($fresh,$kind)
    $pendingKind=if($kind -ceq 'confirm'){'confirm'}else{'draw'}
    $state.pending=New-FgoFriendSummonPending $fresh $pendingKind
    Record-FriendSummon 'input-attempt' @{kind=$kind;pending=$state.pending}
   }
   if($sent.status -ceq 'changed'){
    if([DateTimeOffset]::UtcNow -ge $deadline){throw 'Summon result transition did not settle'}
    Start-Sleep -Milliseconds 300;continue
   }
   Record-FriendSummon 'input-sent' $sent
   $deadline=if($step.kind -ceq 'confirm'){[DateTimeOffset]::UtcNow.AddMinutes(30)}else{[DateTimeOffset]::UtcNow.AddSeconds(30)}
  }else{
   if([DateTimeOffset]::UtcNow -ge $deadline){throw "Summon transition unconfirmed ($($frame.Phase)); no retry"}
   Start-Sleep -Milliseconds 600
  }
  }catch{
   if(-not (Test-FgoFriendSummonReadTransitionFailure $_.Exception.GetBaseException().Message)){throw}
   Check-FriendSummonStop
   if([DateTimeOffset]::UtcNow -ge $deadline){throw 'Summon state remained unstable before its deadline; no input was retried'}
   Start-Sleep -Milliseconds 300
  }
 }
 Save-FriendSummonState
 $state|ConvertTo-Json -Depth 8
}catch{
 $reason=$_.Exception.GetBaseException().Message
 if($state){
  $state.status='stopped';$state.reason=$reason;$state.unconfirmedSummon=($state.pending.kind -ceq 'confirm')
  Record-FriendSummon 'stopped' @{reason=$reason;pending=$state.pending}
  $state|ConvertTo-Json -Depth 8
 }else{@{status='stopped';reason=$reason;gameInputs=0}|ConvertTo-Json}
 if($reason -cnotin @('stop-requested','friend-points-depleted','inventory-full')){exit 2}
}finally{
 Close-FgoFlowContext $ctx
 if($locked){$mutex.ReleaseMutex()};$mutex.Dispose()
}
