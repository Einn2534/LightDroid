# Called only after the skill-use receipt (and any target receipt) succeeded.
function Test-FgoSkillBattle {
 param($Current,$Expected)
 if(-not $Current -or -not $Expected){return $false}
 foreach($key in @('Environment','DataAddress','LogicAddress','PerformanceAddress')){
  if([string]::IsNullOrWhiteSpace([string]$Expected.$key) -or $Current.$key -cne $Expected.$key){return $false}
 }
 foreach($key in @('Turn','Wave')){if($null -eq $Expected.$key -or $null -eq $Current.$key -or $Current.$key -ne $Expected.$key){return $false}}
 return $true
}
function Test-FgoSkillAnimationTap {
 param($Current,$Expected,$Command,[switch]$AllowInputWait)
 if(-not $Current -or -not $Current.CanTap -or -not $Command){return $false}
 $c=$Current.Control
 $skipPhase=$c.BattlePhase -ceq 'playSkill' -or ($AllowInputWait -and $c.BattlePhase -ceq 'wait_end' -and $c.PlayerPhase -ceq 'State 2')
 if(-not (Test-FgoSkillBattle $c $Expected) -or -not $skipPhase -or $c.TargetWindowState -notin @(1,2)){return $false}
 foreach($key in @('ActionAddress','SkillInfoAddress','SkipAddress','InputWaitAddress')){if([string]::IsNullOrWhiteSpace([string]$Current.$key)){return $false}}
 return ($Current.SkillId -eq $Command.skillId -and $Current.SkillNumber -eq $Command.number -and $Current.SourceUniqueId -eq $Command.uniqueId -and $Current.IsMaster -eq ($Command.position -eq 'master') -and $Current.Cooldown -gt 0)
}
function Invoke-FgoSkillAnimationTap {
 param($Expected,$Command,[scriptblock]$Read,[scriptblock]$CheckInput,[scriptblock]$SendTap,[switch]$AllowInputWait)
 # An optional speed-up must not turn a transient read failure into a tap.
 try{$before=& $Read}catch{return $false}
 if(-not (Test-FgoSkillAnimationTap $before $Expected $Command -AllowInputWait:$AllowInputWait)){return $false}
 & $CheckInput
 try{$fresh=& $Read}catch{return $false}
 if(-not (Test-FgoSkillAnimationTap $fresh $Expected $Command -AllowInputWait:$AllowInputWait)){return $false}
 foreach($key in @('ActionAddress','SkillInfoAddress','SkipAddress','InputWaitAddress')){if($fresh.$key -cne $before.$key){return $false}}
 # Upper-center battlefield space, outside skills, ally targets and NP cards.
 # At most one tap; uncertain delivery propagates to the runner without retry.
 & $SendTap 640 120 $fresh
 return $true
}
function Wait-FgoSkillAnimation {
 param($Expected,$Command,[scriptblock]$ReadControl,[scriptblock]$ReadAnimation,[scriptblock]$CheckInput,[scriptblock]$SendTap,
  [scriptblock]$Elapsed,[scriptblock]$CheckLimit,[scriptblock]$Record,[scriptblock]$Delay={Start-Sleep -Milliseconds 75},[int]$Seconds=20,[switch]$AllowInputWait)
 $deadline=(& $Elapsed)+$Seconds;$tapped=$false;$lastControl=$null;$lastReadError=$null
 $animationObservation=@{state=$null;error=$null}
 $readTrackedAnimation={
  try{$value=& $ReadAnimation;$animationObservation.state=$value;$animationObservation.error=$null;return $value}
  catch{$animationObservation.error=$_.Exception.GetBaseException().Message;throw}
 }
 do{
  & $CheckLimit
  $c=$null;try{$c=& $ReadControl;$lastReadError=$null}catch{$lastReadError=$_.Exception.GetBaseException().Message}
  if($c){
   $lastControl=$c
   if(-not (Test-FgoSkillBattle $c $Expected)){throw 'Battle owner, turn or wave changed during skill animation'}
   if($c.BattlePhase -ceq 'Faze_Tactical' -and $c.PlayerPhase -ceq 'Wait_Select' -and $c.TargetWindowState -in @(1,2)){
    & $Record 'skill-animation-completed' @{command=$Command;control=$c;tapped=$tapped;lastAnimation=$animationObservation.state;lastAnimationReadError=$animationObservation.error}
    return $c
   }
   if(-not $tapped -and ($c.BattlePhase -ceq 'playSkill' -or ($AllowInputWait -and $c.BattlePhase -ceq 'wait_end'))){
    $tapped=Invoke-FgoSkillAnimationTap -Expected $Expected -Command $Command -Read $readTrackedAnimation -CheckInput $CheckInput -SendTap $SendTap -AllowInputWait:$AllowInputWait
    if($tapped){& $Record 'skill-animation-tapped' @{command=$Command}}
   }
   elseif($c.BattlePhase -ceq 'wait_end'){try{$null=& $readTrackedAnimation}catch{}}
  }
  & $Delay
 }while((& $Elapsed) -lt $deadline)
 & $Record 'wait-timeout' @{operation='skill-animation';command=$Command;lastReadError=$lastReadError;lastControl=$lastControl;lastAnimation=$animationObservation.state;lastAnimationReadError=$animationObservation.error;tapped=$tapped}
 $detail=if($lastReadError){$lastReadError}else{"battle=$($lastControl.BattlePhase), player=$($lastControl.PlayerPhase), targetWindow=$($lastControl.TargetWindowState)"}
 throw "Timed out waiting for skill animation: $detail; animation tap sent=$tapped; no skill retry"
}
