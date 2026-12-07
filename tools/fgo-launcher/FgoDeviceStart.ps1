function Invoke-FgoManagedDeviceStart {
 param([string]$DeviceId,[ValidateRange(0,1800)][int]$WaitForMemorySeconds=0,
  [Parameter(Mandatory)][scriptblock]$SendStart,[Parameter(Mandatory)][scriptblock]$ReadDevice)
 if($DeviceId -cne '7ff1727df7b64fe5bf50979236450db0'){throw 'Device start is restricted to the registered FGO device'}
 $result=& $SendStart @{mode='Gui';queueIfInsufficientMemory=($WaitForMemorySeconds -gt 0)}
 if(-not $result.success){throw "FGO emulator start rejected: $($result.message) (outcome=$($result.outcome))"}
 $device=$result.device
 $until=[DateTimeOffset]::UtcNow.AddSeconds($WaitForMemorySeconds)
 $reported=$false
 do{
  if(-not $device -or $device.id -cne $DeviceId -or $device.kind -cne 'Persistent' -or
    $device.effectiveMemoryMb -ne 6144 -or $device.requestedMode -cne 'Gui'){throw 'The start receipt does not match the registered FGO profile'}
  if($device.status -ceq 'Running' -and $device.processId -and $device.processStartedAt){return $device}
  if($WaitForMemorySeconds -eq 0 -or $device.status -cnotin @('Queued','Starting','Recovering')){
   throw "FGO emulator did not become running: status=$($device.status); $($device.lastError)"
  }
  if([DateTimeOffset]::UtcNow -ge $until){
   throw "FGO emulator startup wait expired: status=$($device.status); $($device.lastError). The registered device remains managed; no second start was sent."
  }
  if(-not $reported){Write-Host '[launcher] Waiting for the registered FGO emulator to start when host memory is available.';$reported=$true}
  Start-Sleep -Seconds 1
  $devices=@(& $ReadDevice)
  if($devices.Count -ne 1){throw 'The registered FGO device is missing or ambiguous while waiting'}
  $device=$devices[0]
 }while($true)
}
