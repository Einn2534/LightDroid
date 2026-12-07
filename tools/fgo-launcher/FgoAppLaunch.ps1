function Invoke-FgoManagedAppLaunch {
 param([string]$DeviceId,[switch]$RestartApp,[Parameter(Mandatory)][scriptblock]$SendAction)
 if($DeviceId -ne '7ff1727df7b64fe5bf50979236450db0'){throw 'App launch is restricted to the registered FGO device'}
 # Run only after the manager has started and verified this emulator. No game
 # memory or guest PID is required: this also works with an already closed app.
 if($RestartApp){
  $stopped=@(& $SendAction @{kind='shell';arguments=@('am','force-stop','com.aniplex.fategrandorder');timeoutSeconds=10})
  if($stopped.Count -ne 1 -or $stopped[0].deviceId -ne $DeviceId -or $stopped[0].outcome -ne 'success'){
   throw 'FGO stop before launch was not confirmed; no automatic retry'
  }
 }
 $resolved=@(& $SendAction @{kind='shell';arguments=@('cmd','package','resolve-activity','--brief','-a','android.intent.action.MAIN','-c','android.intent.category.LAUNCHER','com.aniplex.fategrandorder')})
 if($resolved.Count -ne 1 -or $resolved[0].deviceId -ne $DeviceId -or $resolved[0].outcome -ne 'success'){throw 'FGO launcher could not be resolved'}
 $component=@($resolved[0].standardOutput -split '[\r\n]+'|Where-Object {$_ -match '^com\.aniplex\.fategrandorder/[A-Za-z0-9_.$]+$'})
 if($component.Count -ne 1){throw 'FGO launcher not found. No reinstall attempted.'}
 # Relaunch immediately after force-stop so Android clears the stopped state.
 $launched=@(& $SendAction @{kind='shell';arguments=@('am','start','-W','-n',$component[0]);timeoutSeconds=60})
 if($launched.Count -ne 1 -or $launched[0].deviceId -ne $DeviceId -or $launched[0].outcome -ne 'success' -or
  $launched[0].standardOutput -match '(?im)^\s*(Error:|Exception|Status:\s*(?!ok\b)\S+)'){
  throw 'FGO launch failed; no automatic retry'
 }
 return @{status='launched';restarted=[bool]$RestartApp;component=$component[0]}
}
function Invoke-FgoManagedAppBackground {
 param([string]$DeviceId,[Parameter(Mandatory)][scriptblock]$SendAction,[Parameter(Mandatory)][scriptblock]$ReadProcess)
 if($DeviceId -ne '7ff1727df7b64fe5bf50979236450db0'){throw 'App backgrounding is restricted to the registered FGO device'}
 # HOME lets Unity schedule the next notification without setting FLAG_STOPPED.
 $sent=@(& $SendAction @{kind='shell';arguments=@('input','keyevent','KEYCODE_HOME');timeoutSeconds=10})
 if($sent.Count -ne 1 -or $sent[0].deviceId -ne $DeviceId -or $sent[0].outcome -ne 'success'){
  throw 'FGO backgrounding was not confirmed; no automatic retry'
 }
 $state=@(& $ReadProcess)
 if($state.Count -ne 1 -or $state[0].deviceId -ne $DeviceId -or $state[0].status -ne 'running'){
  throw 'FGO did not remain running after backgrounding; no automatic retry'
 }
 return @{status='backgrounded';deviceId=$DeviceId}
}
function Invoke-FgoManagedAppStop {
 param([string]$DeviceId,[Parameter(Mandatory)][scriptblock]$SendAction,[Parameter(Mandatory)][scriptblock]$ReadProcess)
 if($DeviceId -ne '7ff1727df7b64fe5bf50979236450db0'){throw 'App stop is restricted to the registered FGO device'}
 $stopped=@(& $SendAction @{kind='shell';arguments=@('am','force-stop','com.aniplex.fategrandorder');timeoutSeconds=10})
 if($stopped.Count -ne 1 -or $stopped[0].deviceId -ne $DeviceId -or $stopped[0].outcome -ne 'success'){
  throw 'FGO stop was not confirmed; no automatic retry'
 }
 for($attempt=0;$attempt -lt 10;$attempt++){
  $state=@(& $ReadProcess)
  if($state.Count -ne 1 -or $state[0].deviceId -ne $DeviceId -or $state[0].status -notin @('running','stopped')){
   throw 'FGO process check was not confirmed'
  }
  if($state[0].status -eq 'stopped'){return @{status='stopped';deviceId=$DeviceId;attempts=$attempt+1}}
  Start-Sleep -Milliseconds 250
 }
 throw 'FGO process remained running after the confirmed stop command'
}
