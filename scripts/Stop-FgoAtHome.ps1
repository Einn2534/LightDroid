#requires -Version 7
[CmdletBinding()]
param()
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'tools/fgo-memory/FlowRuntime.ps1')
. (Join-Path $repo 'tools/fgo-memory/FlowNavigation.ps1')
$ctx=$null;$locked=$false;$mutex=[Threading.Mutex]::new($false,'Local\LightDroid-FgoFlow')
try{
 try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true};if(-not $locked){throw 'Another memory flow is running'}
 $ctx=New-FgoFlowContext -Repo $repo
 $receipt=Stop-FgoMemoryApp $ctx
 @{status=$receipt.status;deviceId=$receipt.deviceId;attempts=$receipt.attempts}|ConvertTo-Json
}finally{
 if($ctx){Close-FgoFlowContext $ctx}
 if($locked){$mutex.ReleaseMutex()}
 $mutex.Dispose()
}
