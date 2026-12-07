#requires -Version 7
[CmdletBinding()]
param([ValidateRange(0,1800)][int]$WaitForMemorySeconds=300)
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
$id='7ff1727df7b64fe5bf50979236450db0'
$base='http://127.0.0.1:5077'
. (Join-Path $repo 'tools/fgo-launcher/FgoEmulatorRestart.ps1')
$devices=@(Invoke-RestMethod "$base/api/devices" -TimeoutSec 10|ForEach-Object {$_})
$registered=@($devices|Where-Object id -eq $id)
if($registered.Count -ne 1){throw 'The registered FGO emulator was not found uniquely.'}
$before=$registered[0]
$toolchain=Invoke-RestMethod "$base/api/toolchain" -TimeoutSec 10
$emulatorPath=Join-Path $toolchain.sdkRoot 'emulator/emulator.exe'
$hostProcess=Get-Process -Id $before.processId -ErrorAction SilentlyContinue
Assert-FgoEmulatorRestartCandidate -Device $before -HostProcess $hostProcess -DeviceId $id -EmulatorPath $emulatorPath
$stopped=Invoke-RestMethod "$base/api/devices/$id/stop" -Method Post -ContentType 'application/json' -Body '{}' -TimeoutSec 60
if(-not $stopped.success -or $stopped.device.status -cne 'Stopped'){throw 'The registered emulator did not stop cleanly.'}
$oldProcess=Get-Process -Id $before.processId -ErrorAction SilentlyContinue
if($oldProcess -and $oldProcess.StartTime.ToUniversalTime().Ticks -eq ([datetimeoffset]$before.processStartedAt).UtcDateTime.Ticks){
 throw 'The old emulator process is still running; refusing to start another copy.'
}
& (Join-Path $PSScriptRoot 'Start-FgoManaged.ps1') -WaitForMemorySeconds $WaitForMemorySeconds | Out-Host
$after=@(Invoke-RestMethod "$base/api/devices" -TimeoutSec 10|ForEach-Object {$_}|Where-Object id -eq $id)
if($after.Count -ne 1 -or $after[0].status -cne 'Running' -or
   -not $after[0].processId -or $after[0].processId -eq $before.processId -or
   ([datetimeoffset]$after[0].processStartedAt) -le ([datetimeoffset]$before.processStartedAt)){
 throw 'A new FGO emulator process was not confirmed after restart.'
}
@{status='restarted';deviceId=$id;oldProcessId=$before.processId;newProcessId=$after[0].processId} | ConvertTo-Json
