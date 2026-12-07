#requires -Version 7
param([switch]$SkipLaunchCheck)
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent;$repo=Split-Path (Split-Path $lib -Parent) -Parent
. (Join-Path $lib 'FriendSummon.ps1')
. (Join-Path $lib 'FriendSummonStartup.ps1')
$script:checks=0
function Check($v,$name){if(-not $v){throw "FAIL: $name"};$script:checks++}
function Reject([scriptblock]$action,$pattern){try{& $action|Out-Null}catch{Check ($_.Exception.GetBaseException().Message -match $pattern) ('reject '+$pattern);return};throw "Expected rejection: $pattern"}
function Clone($v){$v|ConvertTo-Json -Depth 10|ConvertFrom-Json -AsHashtable}
$before=@{Root=1;Control=2;Owner=4;GachaId=28;SubId=2;Stone=277;Points=8980230;Response=0;Count=100;Cost=20000;AppendDrawCount=100;AppendPayType=3;AppendShopIndex=4}
$saved=@{versionCode=505;completedBatches=0;completedSummons=0;friendPointsUsed=0;initialPoints=8980230;lastPoints=8980230;pending=(New-FgoFriendSummonPending $before 'confirm');status='stopped';unconfirmedSummon=$true;workerPid=1;workerStartedAt=[DateTimeOffset]::UtcNow.ToString('o')}
$frame=Clone $before;$frame.IsPoint=$true;$frame.Points=8960230;$frame.Response=8;$frame.ResponseCount=100;$frame.DialogBaseState=0;$frame.Phase='WaitSceneAction'
$target=@{versionCode=505}
$fixed=Get-FgoFriendSummonReconciledState $saved $frame $target
Check ($fixed.completedBatches -eq 1 -and $fixed.completedSummons -eq 100 -and $fixed.friendPointsUsed -eq 20000) 'complete results and debit reconcile exactly one batch'
Check (-not $fixed.unconfirmedSummon -and $fixed.pending.kind -ceq 'result' -and $fixed.pending.response -eq 8) 'confirmed state cannot resend its summon'
Check ($saved.completedBatches -eq 0 -and $saved.pending.kind -ceq 'confirm') 'pure verification does not mutate the old record'
Reject {Get-FgoFriendSummonReconciledState $fixed $frame $target} 'does not need'
foreach($change in @({param($v)$v.Points++},{param($v)$v.Points=8980230},{param($v)$v.Response=0},{param($v)$v.ResponseCount=99},{param($v)$v.Owner++},{param($v)$v.Root++},{param($v)$v.Control++},{param($v)$v.GachaId++},{param($v)$v.Stone++})){$bad=Clone $frame;& $change $bad;Reject {Get-FgoFriendSummonReconciledState $saved $bad $target} 'unconfirmed|Unexpected|changed'}
$bad=Clone $saved;$bad.friendPointsUsed=20000;Reject {Get-FgoFriendSummonReconciledState $bad $frame $target} 'inconsistent'
$bad=Clone $saved;$bad.target=@{versionCode=505;hostPid='old'};Reject {Get-FgoFriendSummonReconciledState $bad $frame $target} 'another process'
Reject {Get-FgoFriendSummonReconciledState $saved $frame @{versionCode=506}} 'Unsupported'
$resumed=Get-FgoFriendSummonResumeState $fixed $frame $target
Check ($resumed.completedSummons -eq 100 -and $resumed.friendPointsUsed -eq 20000 -and $resumed.pending.response -eq 8) 'resume keeps the already paid batch and its counters'
Check ($fixed.pending.kind -ceq 'result') 'resume verification preserves the saved receipt'
$bad=Clone $frame;$bad.Response=9;Reject {Get-FgoFriendSummonResumeState $fixed $bad $target} 'result changed'
$bad=Clone $frame;$bad.Points--;Reject {Get-FgoFriendSummonResumeState $fixed $bad $target} 'inconsistent'
$bad=Clone $fixed;$bad.completedSummons=200;Reject {Get-FgoFriendSummonResumeState $bad $frame $target} 'inconsistent'
$fixture=Join-Path $repo ('artifacts/diagnostics/fgo-friend-startup-tests/'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $fixture -Force|Out-Null
$path=Join-Path $fixture 'state.json';$saved|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $path -Encoding utf8
$originalHash=(Get-FileHash -LiteralPath $path).Hash;$script:readCalls=0;$script:fixtureFrame=$frame
function Read-FgoFriendSummonFrame($ctx){$script:readCalls++;return $script:fixtureFrame}
$r=Repair-FgoFriendSummonPending @{target=$target} $path
Check ($r.status -ceq 'reconciled' -and $r.gameInputs -eq 0 -and $script:readCalls -eq 2) 'repair uses two read-only confirmations'
Check ((Get-FileHash -LiteralPath (Join-Path $r.evidence 'before-state.json')).Hash -ceq $originalHash) 'original state is preserved byte for byte'
$done=Get-Content -LiteralPath $path -Raw|ConvertFrom-Json
Check ($done.completedSummons -eq 100 -and -not $done.unconfirmedSummon -and $done.reconciliation.gameInputs -eq 0) 'state is atomically replaced with its receipt'
Check ((Repair-FgoFriendSummonPending @{target=$target} $path).status -ceq 'not-needed') 'repair is idempotent'
# A real background child is blocked before any game access. Its reason must reach the caller.
if(-not $SkipLaunchCheck){
$lock=[Threading.Mutex]::new($false,'Local\LightDroid-FgoFlow');$held=$false
$liveState=Join-Path $repo 'artifacts/runtime/fgo-friend-summon/state.json';$liveHash=(Get-FileHash -LiteralPath $liveState).Hash
try{
 try{$held=$lock.WaitOne(0)}catch [Threading.AbandonedMutexException]{$held=$true}
 if(-not $held){throw 'Cannot run blocked-worker regression while FGO automation is active'}
 Reject {& (Join-Path $repo 'scripts/Start-FgoFriendSummon.ps1') -Background} 'could not start: Another FGO automation is running'
 Check ((Get-FileHash -LiteralPath $liveState).Hash -ceq $liveHash) 'failed launch leaves the prior run intact'
}finally{if($held){$lock.ReleaseMutex()};$lock.Dispose()}
}
@{status='passed';checks=$script:checks;gameInputs=0}|ConvertTo-Json
