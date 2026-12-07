#requires -Version 7
param([switch]$Preview,[ValidateRange(30,300)][int]$MaxSeconds,
 [AllowEmptyCollection()][string[]]$Skills,[string[]]$AttackSelection,
 [string]$Preset='default',[switch]$ShowPlan,[switch]$CheckRuntime,[switch]$CaptureScreenshots)
$ErrorActionPreference='Stop';$timer=[Diagnostics.Stopwatch]::StartNew();$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'tools/fgo-memory/FastRunConfig.ps1')
. (Join-Path $repo 'tools/fgo-memory/Start-FgoAutomationSession.ps1')
. (Join-Path $repo 'tools/fgo-memory/SkillCommand.ps1')
. (Join-Path $repo 'tools/fgo-memory/SkillAnimation.ps1')
. (Join-Path $repo 'tools/fgo-memory/AttackCommand.ps1')
. (Join-Path $repo 'tools/fgo-memory/FlowCommand.ps1')
. (Join-Path $repo 'tools/fgo-memory/ResultFlow.ps1')
. (Join-Path $repo 'tools/fgo-memory/FastRunCleanup.ps1')
. (Join-Path $repo 'tools/fgo-memory/TurnPlan.ps1')
$mutex=[Threading.Mutex]::new($false,'Local\LightDroid-FgoSkill');$locked=$false;$context=$null;$tapCount=0;$step='initialization';$lastReadError=$null;$lastControlObservation=$null;$cleanupState=$null
$events=[Collections.Generic.List[object]]::new();$dir=Join-Path $repo ('artifacts/runtime/fgo-fast-runs/'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $dir|Out-Null
function Elapsed { [Math]::Round($timer.Elapsed.TotalSeconds,3) }
function Limit {if($timer.Elapsed.TotalSeconds -ge $MaxSeconds){throw "Run exceeded ${MaxSeconds}s; no further taps sent"}}
function Record([string]$Name,$Data) {
 $event=@{atSeconds=(Elapsed);step=$Name;data=$Data};$events.Add($event)
 $event|ConvertTo-Json -Depth 9 -Compress|Add-Content -Encoding utf8 (Join-Path $dir 'events.jsonl')
}
function Poll([scriptblock]$Read,[scriptblock]$Ready,[int]$Seconds=15) {
 $deadline=[Math]::Min($MaxSeconds,$timer.Elapsed.TotalSeconds+$Seconds)
 do{
  Limit;$value=$null
  try{$value=& $Read;$script:lastReadError=$null}catch{$script:lastReadError=$_.Exception.GetBaseException().Message}
  if($null -ne $value -and (& $Ready $value)){return $value}
  Start-Sleep -Milliseconds 75
 }while($timer.Elapsed.TotalSeconds -lt $deadline)
 Record 'wait-timeout' @{operation=$step;lastReadError=$script:lastReadError;lastControl=$script:lastControlObservation}
 $detail=if($script:lastReadError){"last read error: $script:lastReadError"}else{'reads succeeded, but the required state was not reached'}
 if($script:lastControlObservation){$c=$script:lastControlObservation.state;$detail+="; last control at $($script:lastControlObservation.atSeconds)s: battle=$($c.BattlePhase), player=$($c.PlayerPhase), targetWindow=$($c.TargetWindowState), turn=$($c.Turn), wave=$($c.Wave)"}
 throw "Timed out at ${step}: $detail"
}
function Control {
 $c=$context.session.Reader.ReadControl($context.environment)
 foreach($key in @('Environment','DataAddress','LogicAddress','PerformanceAddress')){if($c.$key -ne $context.control.$key){throw 'Battle owner changed'}}
 $script:lastControlObservation=@{atSeconds=(Elapsed);state=$c}
 return $c
}
function Ready-Control {
 $c=Poll {Control} {param($v) $v.BattlePhase -eq 'Faze_Tactical' -and $v.PlayerPhase -eq 'Wait_Select' -and $v.TargetWindowState -ne 3} 20
 if($c.Turn -ne $context.control.Turn -or $c.Wave -ne $context.control.Wave){throw 'Battle turn or wave changed'};return $c
}
function Party([bool]$Cards=$false) {
 $readDisplayedTypes=[bool]$settings.handBranch
 # These fixed card recipes do not use the animated critical percentages.
 $includeCriticalPercent=-not $readDisplayedTypes
 $v=$context.session.Reader.ReadParty([uint64[]]@($context.environment),$true,$Cards,$readDisplayedTypes,$includeCriticalPercent)
 if($v.Status -ne 'matched' -or $v.DataAddress -ne $context.control.DataAddress -or $v.Turn -ne $context.control.Turn -or $v.Wave -ne $context.control.Wave){throw 'Battle or deployed party could not be verified'}
 $battle=ConvertTo-FgoAutomationBattle $v $context
 Assert-FgoFastRunParty $settings $battle $(if($settings.turnPlans -or $settings.handBranch){[int]$context.control.Turn}else{0})
 return $battle
}
function Read-HandBranch {
 $party=Party
 $hand=$context.session.Reader.ReadTacticalHand($context.environment)
 foreach($key in @('Environment','DataAddress','LogicAddress','PerformanceAddress','Turn','Wave')){
  if($hand.Control.$key -cne $context.control.$key){throw "Tactical hand belongs to another battle or turn: $key"}
 }
 return Resolve-FgoHandBranch $settings $party $hand.Cards
}
function Target-State {ConvertTo-FgoAutomationTarget ($context.session.Reader.ReadSkillTarget($context.environment)) $context}
function Screenshot([string]$Name) {
 if(-not $CaptureScreenshots){return}
 $path=Join-Path $dir ($Name+'.png');Invoke-WebRequest "http://127.0.0.1:5077/api/devices/$($context.target.deviceId)/screenshot" -OutFile $path -TimeoutSec 5
 $png=[IO.File]::ReadAllBytes($path)
 if($png.Length -lt 24 -or [Convert]::ToHexString($png[0..7]) -ne '89504E470D0A1A0A' -or [Convert]::ToHexString($png[16..23]) -ne '00000500000002D0'){throw 'This run requires 1280x720 PNG'}
}
function Tap([int]$X,[int]$Y,[scriptblock]$Guard) {
 Limit;Assert-FgoFlowInputTarget $context
 & $Guard|Out-Null;Limit
 $body=@{target=@{deviceIds=@($context.target.deviceId)};action=@{kind='tap';x=$X;y=$Y}}|ConvertTo-Json -Depth 5
 $script:tapCount++;Record 'tap-attempt' @{operation=$step;x=$X;y=$Y}
 $sent=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec 5)
 if($sent.Count -ne 1 -or $sent[0].outcome -ne 'success'){throw 'Tap not confirmed; no retry'}
}
try{
 $step='configuration';$overrides=@{}
 foreach($key in @('Skills','AttackSelection','MaxSeconds')){if($PSBoundParameters.ContainsKey($key)){$overrides[$key]=$PSBoundParameters[$key]}}
 $settings=Resolve-FgoFastRunConfig -Repo $repo -Preset $Preset -Overrides $overrides
 $settings|ConvertTo-Json -Depth 6|Set-Content -Encoding utf8 (Join-Path $dir 'configuration.json')
 $steps=@($settings.steps);$selection=@($settings.attackSelection);$MaxSeconds=$settings.maxSeconds
 if($ShowPlan){@{status='plan';configuration=$settings;evidence=$dir}|ConvertTo-Json -Depth 7;exit 0}
 try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true};if(-not $locked){throw 'Another FGO operation is running'}
 $step='initialization'
 $context=New-FgoAutomationContext $repo -InspectRuntime
 if($CheckRuntime){
  Assert-FgoAutomationProcess $context;Save-FgoAutomationMetadata $context
  $result=@{status='runtime-verified';versionCode=$context.target.versionCode;battleReady=($context.battle.Status -eq 'matched' -and $context.control.BattlePhase -eq 'Faze_Tactical' -and $context.control.PlayerPhase -eq 'Wait_Select' -and $context.control.TargetWindowState -ne 3);control=$context.control;battleStatus=$context.battle.Status;reason=$context.battle.Reason;cacheDecision=$context.cacheDecision;tapCount=0;evidence=$dir;elapsedSeconds=(Elapsed)}
  $result | ConvertTo-Json -Depth 5 | Set-Content -Encoding utf8 (Join-Path $dir 'result.json')
  $result | ConvertTo-Json -Depth 5;return
 }
 $initial=ConvertTo-FgoAutomationBattle $context.battle $context
 if($settings.busterCleanupAfterMainHand -and $initial.turn -gt $settings.expectedTurn){
  throw 'Cannot determine whether the main attack was submitted before this run'
 }
 $cleanupStartTurn=if($settings.busterCleanupStartTurn){$settings.busterCleanupStartTurn}else{[int]$settings.expectedTurn+1}
 $resumeCleanup=($settings.cleanupServantPriority -and $initial.turn -ge $cleanupStartTurn)
 $resumeTurnTwoAttack=$settings.handBranch.busterOnUnavailableMasterSkill -and $initial.turn -eq 2
 if($resumeCleanup){
  Assert-FgoCleanupParty $initial $context.control ([int[]]$settings.cleanupServantPriority) -AllowAnyRight:($settings.expectedActors.right -ceq 'any')
  if($settings.handBranch){Assert-FgoFastRunParty $settings $initial $initial.turn}
  $steps=@()
 }else{Assert-FgoFastRunParty $settings $initial $(if($resumeTurnTwoAttack){2}else{0})}
 if(-not $settings.handBranch){foreach($s in $steps){$s.plan=Get-FgoSkillCommand $initial $s.position $s.number 0 $s.target}}
 if($resumeCleanup -and $context.control.BattlePhase -ceq 'Tactical_Command'){
  $readyCardInput=$context.session.Reader.ReadCommandInput($context.environment)
  if(-not $readyCardInput.Ready -or $readyCardInput.SelectedCount -ne 0){throw 'Open cleanup cards are not ready or already selected; no input sent'}
 }else{$null=Ready-Control}
 if($resumeTurnTwoAttack -and -not (Read-HandBranch).busterFirst){throw 'Turn two can resume only with the unavailable-MS2 normal attack'}
 Assert-FgoAutomationProcess $context
 Record 'initialized' @{control=$context.control;steps=$steps;selection=$selection;presetName=$settings.name;presetPath=$settings.presetPath}
 if($Preview){
  $previewHand=$null
  if($settings.handBranch -and -not $resumeCleanup){$step='hand-branch';$previewHand=Read-HandBranch;$steps=$previewHand.steps;$selection=$previewHand.settings.attackSelection}
  Save-FgoAutomationMetadata $context;@{status='preview';elapsedSeconds=(Elapsed);steps=$steps;attackSelection=$(if($resumeCleanup){@()}else{$selection});handBranch=$(if($previewHand){@{main=$previewHand.main;count=$previewHand.count;busterFirst=$previewHand.busterFirst}});cleanupServantPriority=$settings.cleanupServantPriority;busterCleanupStartTurn=$settings.busterCleanupStartTurn;busterCleanupAfterMainHand=[bool]$settings.busterCleanupAfterMainHand;resumeCleanup=[bool]$resumeCleanup;presetName=$settings.name;presetPath=$settings.presetPath;limitSeconds=$MaxSeconds;environment=$context.control.Environment;evidence=$dir}|ConvertTo-Json -Depth 6;exit 0
 }
 Screenshot 'before'
 $turnAttacks=[Collections.Generic.List[object]]::new()
 function Invoke-ConfiguredTurn {
 $script:keys=@()
 if(-not $resumeCleanup){
 $turnSettings=$settings;$branch=$null
 if($settings.handBranch){
  $script:step='hand-branch';$null=Ready-Control
  $branch=Read-HandBranch
  if($resumeTurnTwoAttack -and -not $branch.busterFirst){throw 'Resumed turn two no longer matches the unavailable-MS2 normal attack'}
  $steps=$branch.steps;$turnSettings=$branch.settings
  Record 'hand-branch' @{turn=$context.control.Turn;count=$branch.count;main=$branch.main;steps=$steps.token;attackSelection=$turnSettings.attackSelection;busterFirst=$branch.busterFirst}
 }
 foreach($s in $steps){
  $script:step=$s.token;$null=Ready-Control;$before=Party
  $command=Get-FgoSkillCommand $before $s.position $s.number $s.plan.skillId $s.target
  if($command.uniqueId -ne $s.plan.uniqueId -or $command.servantId -ne $s.plan.servantId -or ($s.target -and $command.targetUniqueId -ne $s.plan.targetUniqueId)){throw 'Planned skill actor or target changed'}
  if($s.position -eq 'master'){
   $menu=Poll {$context.session.Reader.ReadMasterMenu($context.environment)} {param($v)$v.WindowState -in @(2,3)} 5
   Record 'master-menu-before' $menu
   if($menu.WindowState -eq 2){Tap 1187 319 {
    $null=Ready-Control
    $freshMenu=$context.session.Reader.ReadMasterMenu($context.environment)
    if($freshMenu.WindowState -ne $menu.WindowState -or $freshMenu.MasterPhase -cne $menu.MasterPhase){throw 'Master menu changed before opening'}
   }}
   $openedMenu=Poll {$context.session.Reader.ReadMasterMenu($context.environment)} {param($v)$v.WindowState -eq 3} 5
   Record 'master-menu-opened' $openedMenu
  }
  Record 'skill-start' $command
  Tap $command.x $command.y {
   $c=Control;if($c.BattlePhase -ne 'Faze_Tactical' -or $c.PlayerPhase -ne 'Wait_Select' -or $c.TargetWindowState -eq 3){throw 'Skill UI changed before tap'}
   if($s.position -eq 'master' -and $context.session.Reader.ReadMasterMenu($context.environment).WindowState -ne 3){throw 'Master skill menu is not open'}
   $freshCommand=Get-FgoSkillCommand (Party) $s.position $s.number $command.skillId $s.target
   foreach($identity in @('uniqueId','servantId','targetUniqueId','targetServantId')){if($freshCommand[$identity] -ne $command[$identity]){throw 'Skill actor or target changed before input'}}
  }
  if($s.target){
   $dialog=Poll {Target-State} {param($v) $v.status -eq 'matched'} 10
   $targetPlan=Get-FgoSkillTargetCommand $dialog $command
   Tap $targetPlan.x $targetPlan.y {
    $fresh=Get-FgoSkillTargetCommand (Target-State) $command
    foreach($key in @('useObjectAddress','windowAddress','dialogIndex','targetUniqueId')){if($fresh.$key -ne $targetPlan.$key){throw 'Target changed before tap'}}
   }
   $receipt=Poll {Target-State} {param($v) Test-FgoSkillTargetReceipt $v $targetPlan} 15
   Record 'target-confirmed' $receipt
  }
  $after=Poll {Party} {param($v)
   $actor=@(if($s.position -eq 'master'){@{skills=$v.masterSkills}}else{$v.members|Where-Object {$_.uniqueId -eq $command.uniqueId -and $_.servantId -eq $command.servantId}})
   $skill=@($actor.skills|Where-Object Number -eq $s.number)
   $actor.Count -eq 1 -and $skill.Count -eq 1 -and (Test-FgoSkillUseSuccess $skill[0] $command)
  } 15
  Record 'skill-used' @{command=$s.token;members=$after.members;masterSkills=$after.masterSkills}
  $script:step=$s.token+'-animation'
  $null=Wait-FgoSkillAnimation -Expected $context.control -Command $command -AllowInputWait:([bool]$settings.skipSkillAnimations) -ReadControl {Control} -ReadAnimation {
   $context.session.Reader.ReadSkillAnimation($context.environment,[bool]$settings.skipSkillAnimations)
  } -Elapsed {Elapsed} -CheckLimit {Limit} -Record {param($name,$data) Record $name $data} -CheckInput {
   Limit;Assert-FgoFlowInputTarget $context
  } -SendTap {
   param($x,$y,$animation)
   Limit;$script:tapCount++;Record 'tap-attempt' @{operation='skill-animation';command=$s.token;x=$x;y=$y;animation=$animation}
   Send-FgoFlowTap $context $x $y
  }
  Write-Output (@{status='progress';step=$s.token;elapsedSeconds=(Elapsed)}|ConvertTo-Json -Compress)
 }
 $script:step='Attack';$null=Ready-Control
 Tap 1129 609 {$c=Control;if($c.BattlePhase -ne 'Faze_Tactical' -or $c.PlayerPhase -ne 'Wait_Select'){throw 'Attack UI not ready'}}
 if($branch){
  $null=Poll {$context.session.Reader.ReadCommandInput($context.environment)} {param($v)
   $v.Ready -and $v.SelectedCount -eq 0 -and $v.Environment -ceq $context.control.Environment -and
   $v.DataAddress -ceq $context.control.DataAddress -and $v.Turn -eq $context.control.Turn -and $v.Wave -eq $context.control.Wave
  } 10
 }
 $hand=Poll {Party $true} {param($v) $v.cardsStatus -eq 'matched'} 10
 if($branch -and -not (Test-FgoCardPrefix (Get-FgoHandOwnerIds $hand.cards) $branch.owners)){throw 'Displayed hand owners differ from the tactical hand'}
 $resolved=if($branch.busterFirst){@{order=(Resolve-FgoCleanupCards $hand $settings.cleanupServantPriority -BusterFirst)}}else{Resolve-FgoConfiguredCardSelection $hand $turnSettings}
 $script:keys=$resolved.order;$plan=Get-FgoAttackPlan $hand $keys
 if($resolved.usedFallback){Record 'attack-fallback' $resolved}
 if($resolved.priorityRule){Record 'attack-priority' @{turn=$context.control.Turn;rule=$resolved.priorityRule;order=$keys}}
 Record 'attack-plan' $plan
 for($i=0;$i -lt 3;$i++){
  $readyCardInput=Poll {$context.session.Reader.ReadCommandInput($context.environment)} {param($v) $v.Ready -and $v.SelectedCount -eq $i} 10
  $script:step='card-'+($i+1);$prefix=@();if($i -gt 0){$prefix=@($keys[0..($i-1)])}
  Tap $plan[$i].x $plan[$i].y {
   $freshInput=$context.session.Reader.ReadCommandInput($context.environment)
   if(-not $freshInput.Ready -or $freshInput.Environment -cne $context.control.Environment -or $freshInput.DataAddress -cne $context.control.DataAddress -or $freshInput.Turn -ne $context.control.Turn -or $freshInput.Wave -ne $context.control.Wave -or $freshInput.CommandAddress -cne $readyCardInput.CommandAddress -or $freshInput.SelectedCount -ne $i){throw 'Card input is not ready'}
   $fresh=Party $true;if(-not(Test-FgoCardPrefix @($fresh.selectedCards) $prefix)){throw 'Card selection prefix changed'}
   foreach($entry in $plan){$current=@($fresh.cards|Where-Object Key -eq $entry.key);if($current.Count -ne 1 -or $current[0].OwnerUniqueId -ne $entry.ownerUniqueId -or $current[0].ServantId -ne $entry.servantId -or $current[0].TreasureDeviceId -ne $entry.treasureDeviceId -or $current[0].Type -ne $entry.type){throw 'Card identity changed'}}
   $card=@($fresh.cards|Where-Object Key -eq $keys[$i])[0];if(-not $card.CanSelect -or $card.Selected){throw 'Card unavailable'}
  }
  $expected=@($keys[0..$i])
  $receipt=Poll {$context.session.Reader.ReadCommandReceipt($context.environment)} {param($v) $v.Environment -eq $context.control.Environment -and $v.Turn -eq $context.control.Turn -and $v.Wave -eq $context.control.Wave -and (Test-FgoCardPrefix @($v.SelectedCards) $expected)} 10
  Record 'card-confirmed' $receipt
 }
 Write-Output (@{status='progress';step='attack-submitted';order=$keys;elapsedSeconds=(Elapsed)}|ConvertTo-Json -Compress)
 $turnAttacks.Add(@{turn=$context.control.Turn;skillCommands=@($steps | ForEach-Object token);cardOrder=$keys;priorityRule=$resolved.priorityRule;mainHand=$(if($branch){$branch.main});busterFirst=[bool]$branch.busterFirst})
 if($branch.main){$cleanupState.mainHandSubmitted=$true}
 }
 }
 $openingTurn=if($settings.expectedTurn -and -not $resumeTurnTwoAttack){$settings.expectedTurn}else{$context.control.Turn}
 $cleanupState=@{initial=$context.control;openingTurn=$openingTurn;lastSubmittedTurn=$openingTurn;mainHandSubmitted=$false;turns=[Collections.Generic.List[object]]::new()}
 Invoke-ConfiguredTurn
 $step='result-navigation'
 $advanced=Invoke-FgoResultSequence -Deadline $MaxSeconds -Elapsed {Elapsed} -Record {param($name,$data) Record $name $data} -CheckLimit {
   Limit
   $c=$null;try{$c=Control}catch{
    if($_.Exception.GetBaseException().Message -cnotin @('Control state changed','Control state changed during read','Pointer outside supported user address space')){throw}
   }
   if($c -and $c.BattlePhase -in @('Faze_Tactical','Tactical_Command') -and $c.Turn -gt $cleanupState.openingTurn){
    if(Test-FgoUsePlannedTurn $settings $cleanupState $c.Turn){
     $next=Get-FgoNextTurnPlan $settings $cleanupState $c
     if($next){
      # Claim before the first input. A partial/uncertain turn is never replayed.
      $cleanupState.lastSubmittedTurn=$c.Turn
      $context.control=$c
      $nextParty=Party
      Assert-FgoTurnPartyIdentity $initial $nextParty
      if($settings.turnPlans){
       $script:steps=Get-FgoTurnSkillBindings $next.steps $nextParty
       Record 'planned-turn-start' @{turn=$c.Turn;steps=$steps}
      }
      Invoke-ConfiguredTurn | Out-Host
      $script:step='result-navigation'
     }
     return
    }
    $script:step='cleanup-attack'
    Invoke-FgoCleanupTurn -Settings $settings -State $cleanupState -Control $c -ReadControl {Control} -ReadParty {
     param($cards)
     $readDisplayedTypes=[bool]$settings.handBranch
     $party=ConvertTo-FgoAutomationBattle ($context.session.Reader.ReadParty([uint64[]]@($context.environment),$false,$cards,$readDisplayedTypes,(-not $readDisplayedTypes))) $context
     if($settings.handBranch){
      Assert-FgoFastRunParty $settings $party $c.Turn
      Assert-FgoTurnPartyIdentity $initial $party
     }
     $party
    } -ReadReceipt {$context.session.Reader.ReadCommandReceipt($context.environment)} -ReadInput {$context.session.Reader.ReadCommandInput($context.environment)} -SendTap {
     param($x,$y,$guard) Tap $x $y $guard
    } -CheckLimit {Limit} -Elapsed {Elapsed} -Deadline $MaxSeconds -Record {param($name,$data) Record $name $data}
    $script:step='result-navigation'
   }
  } -Read {
   $context.session.Reader.ReadResultNavigation($context.environment)
  } -Tap {param($action,$screen)
   Tap $action.x $action.y {
    if($screen.ScreenState -eq 'showEq'){Assert-FgoEquipmentRewardUncovered $repo}
    $fresh=$context.session.Reader.ReadResultNavigation($context.environment);Assert-FgoSameResult $fresh $screen
    $current=Get-FgoResultAction $fresh
    if(-not $current -or $current.kind -cne $action.kind -or $current.key -cne $action.key -or $fresh.DialogWindow -cne $screen.DialogWindow){throw 'Result input changed before tap'}
   }
   if($screen.ScreenState -ceq 'showEq'){Record 'equipment-detail-closed' (Complete-FgoEquipmentRewardDetail $repo $screen)}
  }
 $finished=Elapsed;Assert-FgoAutomationProcess $context;Screenshot 'completed';Save-FgoAutomationMetadata $context
 $result=@{status='completed';elapsedSeconds=$finished;withinTwoMinutes=($finished -le 120);limitSeconds=$MaxSeconds;presetName=$settings.name;presetPath=$settings.presetPath;skillCommands=@($turnAttacks|ForEach-Object {$_.skillCommands});cardOrder=$keys;plannedTurnAttacks=@($turnAttacks.ToArray());cleanupTurns=@($cleanupState.turns.ToArray());tapCount=$tapCount;finalScreenState=$advanced.ScreenState;environment=$context.control.Environment;evidence=$dir}
 $result|ConvertTo-Json -Depth 5|Set-Content -Encoding utf8 (Join-Path $dir 'result.json');$result|ConvertTo-Json -Depth 5
}catch{
 $failureReason=$_.Exception.Message;$stoppedControlReadError=$null
 $failureDetails=@{reason=$failureReason;exception=$_.Exception.ToString();scriptStack=$_.ScriptStackTrace;step=$step;tapCount=$tapCount}
 try{$failureDetails|ConvertTo-Json -Depth 5|Set-Content -Encoding utf8 (Join-Path $dir 'failure-details.json')}catch{}
 if($context){try{$null=Control}catch{$stoppedControlReadError=$_.Exception.GetBaseException().Message}}
 if($context){try{Screenshot 'stopped';Save-FgoAutomationMetadata $context}catch{}}
 $result=@{status='stopped';step=$step;reason=$failureReason;elapsedSeconds=(Elapsed);tapCount=$tapCount;plannedTurnAttacks=@(if($turnAttacks){$turnAttacks.ToArray()});cleanupTurns=@(if($cleanupState){$cleanupState.turns.ToArray()});lastControl=$lastControlObservation;stoppedControlReadError=$stoppedControlReadError;evidence=$dir}
 $result|ConvertTo-Json -Depth 5|Set-Content -Encoding utf8 (Join-Path $dir 'result.json');$result|ConvertTo-Json -Depth 5;exit 2
}finally{if($context){$context.session.Dispose()};if($locked){$mutex.ReleaseMutex()};$mutex.Dispose()}
