function Assert-FgoEmulatorRestartCandidate {
 param($Device,$HostProcess,[string]$DeviceId,[string]$EmulatorPath)
 if($null -eq $Device -or $Device.id -cne $DeviceId -or $Device.status -cne 'Running' -or
    $Device.kind -cne 'Persistent' -or $Device.requestedMode -cne 'Gui' -or
    $Device.effectiveMemoryMb -ne 6144 -or -not $Device.processId -or -not $Device.processStartedAt){
  throw 'The registered FGO emulator is not a running persistent 6 GiB GUI device.'
 }
 if($null -eq $HostProcess -or $HostProcess.Id -ne $Device.processId -or
    [IO.Path]::GetFullPath($HostProcess.Path) -cne [IO.Path]::GetFullPath($EmulatorPath) -or
    $HostProcess.StartTime.ToUniversalTime().Ticks -ne ([datetimeoffset]$Device.processStartedAt).UtcDateTime.Ticks){
  throw 'The live emulator process does not match the registered device.'
 }
}
