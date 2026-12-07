function Test-FgoTransientBattleReadFailure($Result) {
 if($null -eq $Result -or $Result.status -cne 'stopped' -or $Result.step -cne 'initialization' -or $Result.tapCount -ne 0){return $false}
 # ReadParty runs before ReadControl while the new battle is being built.
 # Only these exact pre-input read failures can occur while the phase is settling.
 if($Result.reason -cin @(
  'Exception calling "ReadParty" with "3" argument(s): "Pointer outside supported user address space"',
  'Exception calling "ReadParty" with "3" argument(s): "Battle phase changed during read"'
 )){return $true}
 return [bool]($Result.reason -cmatch '^Exception calling "ReadControl" with "1" argument\(s\): "(?:Pointer outside supported user address space|Control state changed(?: during read)?|Control owner is no longer live|Control player owner changed)"$')
}

function Wait-FgoBattleReady {
 param([Parameter(Mandatory)][scriptblock]$Probe,[Parameter(Mandatory)][scriptblock]$CheckLimit,
  [ValidateRange(1,1800)][int]$ReadinessTimeoutSeconds=180,[ValidateRange(0,60000)][int]$PollMilliseconds=600)
 $until=[DateTimeOffset]::UtcNow.AddSeconds($ReadinessTimeoutSeconds);$lastReadError=$null
 do {
  & $CheckLimit
  $check=& $Probe
  if($check.status -ceq 'runtime-verified'){
   if($check.battleReady){return $check}
  }elseif(Test-FgoTransientBattleReadFailure $check){
   $lastReadError=$check.reason
  }else{
   throw "Battle readiness check stopped: $($check.reason)"
  }
  if([DateTimeOffset]::UtcNow -ge $until){break}
  Start-Sleep -Milliseconds $PollMilliseconds
 }while([DateTimeOffset]::UtcNow -lt $until)
 $reason=if($lastReadError){"; last read: $lastReadError"}else{''}
 throw "Battle input did not become ready within ${ReadinessTimeoutSeconds}s$reason"
}

function Wait-FgoOwnedEventBattleRuntime {
 param($Flow,[scriptblock]$CheckLimit,[ValidateRange(1,360)][int]$Seconds=360)
 $timer=[Diagnostics.Stopwatch]::StartNew();$context=$null;$ready=$false;$lastReadError=$null;$environment=0UL
 $transient=@('Event battle environment is not ready','Battle scene is changing','Flow state changed during read','Flow changed before snapshot validation',
  'Pointer outside supported user address space','Destroyed/invalid Unity object','Control state changed','Control state changed during read',
  'Control owner is no longer live','Control player owner changed')
 try{
  do{
   & $CheckLimit
   try{
    if(-not $context){
     $environment=$Flow.reader.ReadEventBattleEnvironment()
     Assert-FgoFlowReadTarget $Flow
     $context=New-FgoBattleRuntime500 -Repo $Flow.repo -Target $Flow.target -OwnedEnvironment $environment
    }
    $control=$context.session.Reader.ReadControl($environment)
    $canUseSkills=$control.BattlePhase -ceq 'Faze_Tactical' -and $control.PlayerPhase -ceq 'Wait_Select' -and $control.TargetWindowState -ne 3
    if($canUseSkills -or $control.BattlePhase -ceq 'Tactical_Command'){
     $battle=$context.session.Reader.ReadParty([ulong[]]@($environment),$true,$false)
     if($battle.Status -ceq 'matched'){
      if($Flow.reader.ReadEventBattleEnvironment() -ne $environment -or $battle.EnvironmentAddress -cne $control.Environment -or $battle.DataAddress -cne $control.DataAddress){
       throw 'Event battle owner changed during readiness'
      }
      if($battle.Turn -eq $control.Turn -and $battle.Wave -eq $control.Wave -and $battle.BattlePhase -ceq $control.BattlePhase){
       Assert-FgoAutomationProcess $context
       & $CheckLimit
       $context.battle=$battle;$context.control=$control;$context.environment=$environment
       $context.readinessSeconds=[Math]::Round($timer.Elapsed.TotalSeconds,3);$ready=$true
       return $context
      }
     }elseif($battle.Status -cne 'unavailable' -or $battle.Reason -cne 'Expected one live native battle owner, found 0'){
      throw "Owned event battle readiness stopped: $($battle.Reason)"
     }
    }
   }catch{
    $lastReadError=$_.Exception.GetBaseException().Message
    if($lastReadError -cnotin $transient){throw}
   }
   if($timer.Elapsed.TotalSeconds -ge $Seconds){break}
   Start-Sleep -Milliseconds 300
  }while($timer.Elapsed.TotalSeconds -lt $Seconds)
  throw "Owned event battle did not become ready within ${Seconds}s. Last read: $lastReadError"
 }finally{if($context -and -not $ready){$context.session.Dispose()}}
}
