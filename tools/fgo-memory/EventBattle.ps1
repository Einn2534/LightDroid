function Read-FgoEventBattleControl($Context,[scriptblock]$CheckLimit={},[ValidateRange(1,30)][int]$Seconds=10){
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)
 $transientErrors=@('Control state changed','Control state changed during read','Pointer outside supported user address space')
 do{
  & $CheckLimit
  try{return $Context.session.Reader.ReadControl($Context.environment)}catch{
   # Scene transitions can invalidate an observed pointer before the next read.
   # Retry the observation on the same environment within the existing limit.
   if($_.Exception.GetBaseException().Message -cnotin $transientErrors -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 150
  }
 }while($true)
}
function Invoke-FgoEventBattle {
 param($Flow,$Quest,$Settings,[scriptblock]$CheckLimit,[scriptblock]$Record,$ResumeHand=$null,$WaveReceipts=@(),$WaveSkillResume=$null,
  [scriptblock]$CreateContext={param($Repo) New-FgoAutomationContext $Repo -InspectRuntime},
  [scriptblock]$SaveContext={param($Context) Save-FgoAutomationMetadata $Context},[scriptblock]$ReadAlternativeCompletion,
  [ValidateRange(15,180)][int]$ResultTransitionSeconds=15,[switch]$RequireAlternativeCompletion)
 if($RequireAlternativeCompletion -and -not $ReadAlternativeCompletion){throw 'Required alternative battle completion reader is missing'}
 . (Join-Path $PSScriptRoot 'Start-FgoAutomationSession.ps1')
 . (Join-Path $PSScriptRoot 'SkillCommand.ps1')
 . (Join-Path $PSScriptRoot 'AttackCommand.ps1')
 . (Join-Path $PSScriptRoot 'ResultFlow.ps1')
 . (Join-Path $PSScriptRoot 'EventAutoSkills.ps1')
 $context=$null;$lock=[Threading.Mutex]::new($false,'Local\LightDroid-FgoSkill');$locked=$false
 $effects=@{};$usedSkills=[Collections.Generic.HashSet[string]]::new()
 $clock=[Diagnostics.Stopwatch]::StartNew();$submitted=[Collections.Generic.HashSet[string]]::new();$turns=0;$checkEventRun=$CheckLimit
 $submittedWaves=[Collections.Generic.HashSet[int]]::new()
 function Event-BattleLimit {
  & $checkEventRun
  if($clock.Elapsed.TotalSeconds -ge $Settings.battleSeconds){throw 'Event battle reached its time limit'}
 }
 function Event-Control {
  $v=Read-FgoEventBattleControl $context {Event-BattleLimit}
  Assert-FgoEventBattleOwner $v $context.control
  return $v
 }
 function Event-CommandReady {
  $v=$Flow.reader.ReadEventCommandReadiness($context.environment)
  if($v.Environment -ne $context.environment -or $v.Data -ne [Convert]::ToUInt64($context.control.DataAddress.Substring(2),16) -or $v.QuestId -ne $Quest.QuestId -or $v.Phase -ne ($Quest.Phase+1)){throw 'Event command readiness belongs to another battle'}
  return $v
 }
 function Event-Poll([scriptblock]$Read,[scriptblock]$Ready,[int]$Seconds=20){
  $deadline=[Math]::Min($Settings.battleSeconds,$clock.Elapsed.TotalSeconds+$Seconds);$last='No stable state'
  do {
   Event-BattleLimit;$v=$null
   try{$v=& $Read;$last='State not ready'}catch{$last=$_.Exception.GetBaseException().Message}
   if($null -ne $v -and (& $Ready $v)){return $v}
   Start-Sleep -Milliseconds 150
  }while($clock.Elapsed.TotalSeconds -lt $deadline)
  throw "Event battle transition was not confirmed: $last"
 }
 function Event-Party([bool]$Cards=$false){
  $readUntil=[DateTimeOffset]::UtcNow.AddSeconds(10)
  do{
   Event-BattleLimit
   try{$v=$context.session.Reader.ReadParty([ulong[]]@($context.environment),$true,$Cards);break}catch{
    if($_.Exception.GetBaseException().Message -notin @('Critical display is changing or unsupported','Card state changed during read','Card selection is changing','Card list changed during read') -or [DateTimeOffset]::UtcNow -ge $readUntil){throw}
    Start-Sleep -Milliseconds 150
   }
  }while($true)
  if($v.Status -ne 'matched' -or $v.DataAddress -cne $context.control.DataAddress -or $v.Turn -ne $turn.Turn -or $v.Wave -ne $turn.Wave){throw 'Event party or turn changed'}
  $party=ConvertTo-FgoAutomationBattle $v $context
  Assert-FgoEventRepeatActors $Settings $party
  if($Settings.useOwnedAttacker){Assert-FgoOwnedWaveActors $Settings $party}
  if(-not $Cards){$party=Set-FgoEventVisibleSkillAvailability $party (Read-FgoEventSnapshot $Flow {Event-BattleLimit})}
  return $party
 }
 function Event-Tap([int]$X,[int]$Y,[string]$Name,[scriptblock]$Guard,$Details=@{}){
  Event-BattleLimit;Assert-FgoFlowInputTarget $context
  & $Guard|Out-Null;Event-BattleLimit
  Assert-FgoFlowInputTarget $context;Event-BattleLimit
  $intent=@{action=$Name;questId=$Quest.QuestId;phase=($Quest.Phase+1);environment=$context.control.Environment;turn=$turn.Turn;wave=$turn.Wave;x=$X;y=$Y}
  foreach($field in $Details.Keys){$intent[$field]=$Details[$field]}
  & $Record 'battle-input-attempt' $intent
  Send-FgoFlowTap $context $X $Y
 }
 function Event-Skill($Skill){
     $party=Event-Party
     if($Skill.expectedServantId){$bound=@($party.members|Where-Object position -ceq $Skill.position);if($bound.Count -ne 1 -or $bound[0].servantId -ne $Skill.expectedServantId){throw 'Explicit skill source servant changed before input'}}
     if($Skill.expectedTargetServantId){$boundTarget=@($party.members|Where-Object position -ceq $Skill.target);if($boundTarget.Count -ne 1 -or $boundTarget[0].servantId -ne $Skill.expectedTargetServantId){throw 'Explicit skill target servant changed before input'}}
     $command=Get-FgoSkillCommand $party $skill.position $skill.number ([int]$skill.skillId) $skill.target
     if($skill.position -ceq 'master'){
      Assert-FgoEventMasterSkill $Settings $Quest $skill $command $turn $context.target.versionCode
      $readMasterButton={
       if($Settings.raidTarget){return $Flow.reader.ReadKingRaidBattleButton505($context.environment,'master')}
       return $Flow.reader.ReadEventMasterSkillButton($context.environment,[int]$Quest.QuestId,[int]($Quest.Phase+1))
      }
      $menu=$context.session.Reader.ReadMasterMenu($context.environment)
      if($menu.WindowState -notin @(2,3)){throw 'Master menu is not ready'}
      if($menu.WindowState -eq 2){
       $button=& $readMasterButton;$point=Get-FgoButtonTouchPoint $button
       Event-Tap $point.X $point.Y 'open-master-menu' {
        Assert-FgoEventTurn (Event-Control) $turn
        if($context.session.Reader.ReadMasterMenu($context.environment).WindowState -ne 2){throw 'Master menu changed before opening'}
        $fresh=& $readMasterButton;foreach($k in @('Address','Panel','X','Y')){if($fresh.$k -ne $button.$k){throw 'Owned master menu control changed'}}
       }
       $null=Event-Poll {$context.session.Reader.ReadMasterMenu($context.environment)} {param($v)$v.WindowState -eq 3}
       & $Record 'input-confirmed' @{kind='master-menu-open'}
      }
     }
     if($Skill.uniqueId -and $command.uniqueId -ne $Skill.uniqueId){throw 'Automatic skill actor changed before input'}
     if(-not $Skill.explicit){$null=Get-FgoEventSkillEffects $Flow.repo @([int]$command.skillId) $effects {Event-BattleLimit}}
     $effect=$effects[[int]$command.skillId]
     $actor=@(if($skill.position -ceq 'master'){@{skills=$party.masterSkills}}else{$party.members|Where-Object uniqueId -eq $command.uniqueId})
     if($actor.Count -ne 1){throw 'The event skill actor is ambiguous'}
     if(-not $Skill.explicit -and (-not $effect -or $effect.id -ne $command.skillId -or -not (Test-FgoEventNpChargeAllowed $party $actor[0] $effect $skill.target))){
      & $Record 'event-skill-skipped' @{token=$skill.token;skillId=$command.skillId;reason='NP charge requires verified recipients at or below 100 percent'}
      return
     }
     Event-Tap $command.x $command.y $skill.token {
      $current=Event-Control;Assert-FgoEventTurn $current $turn
      if($current.BattlePhase -ne 'Faze_Tactical' -or $current.PlayerPhase -ne 'Wait_Select' -or $current.TargetWindowState -eq 3){throw 'Event skill input is not ready'}
      if($skill.position -ceq 'master' -and $context.session.Reader.ReadMasterMenu($context.environment).WindowState -ne 3){throw 'Master skill menu closed before input'}
      $freshParty=Event-Party
      $fresh=Get-FgoSkillCommand $freshParty $skill.position $skill.number $command.skillId $skill.target
      foreach($field in @('uniqueId','servantId','targetUniqueId')){if($fresh.$field -ne $command.$field){throw 'Event skill actor changed'}}
      $freshActor=@(if($skill.position -ceq 'master'){@{skills=$freshParty.masterSkills}}else{$freshParty.members|Where-Object uniqueId -eq $command.uniqueId})
      if($freshActor.Count -ne 1 -or (-not $Skill.explicit -and -not (Test-FgoEventNpChargeAllowed $freshParty $freshActor[0] $effect $skill.target))){throw 'NP charge recipient exceeds 100 percent or changed before input'}
     }
     if($skill.target){
      $targetState=Event-Poll {ConvertTo-FgoAutomationTarget ($context.session.Reader.ReadSkillTarget($context.environment)) $context} {param($v)$v.status -eq 'matched'}
      $target=Get-FgoSkillTargetCommand $targetState $command
      Event-Tap $target.x $target.y 'skill-target' {
       $fresh=Get-FgoSkillTargetCommand (ConvertTo-FgoAutomationTarget ($context.session.Reader.ReadSkillTarget($context.environment)) $context) $command
       foreach($field in @('useObjectAddress','windowAddress','targetUniqueId','dialogIndex')){if($fresh.$field -ne $target.$field){throw 'Event skill target changed'}}
      }
      $null=Event-Poll {ConvertTo-FgoAutomationTarget ($context.session.Reader.ReadSkillTarget($context.environment)) $context} {param($v)Test-FgoSkillTargetReceipt $v $target}
     }
     $null=Event-Poll {Event-Party} {param($v)
      $actor=@(if($skill.position -ceq 'master'){@{skills=$v.masterSkills}}else{$v.members|Where-Object uniqueId -eq $command.uniqueId})
      $slot=@($actor.skills|Where-Object Number -eq $skill.number)
      $actor.Count -eq 1 -and $slot.Count -eq 1 -and (Test-FgoSkillUseSuccess $slot[0] $command)
     } 60
     $null=Event-Poll {Event-Control} {param($v)$v.BattlePhase -eq 'Faze_Tactical' -and $v.PlayerPhase -eq 'Wait_Select' -and $v.TargetWindowState -ne 3}
     & $Record 'input-confirmed' @{kind='skill';token=$skill.token;skillId=$command.skillId;turn=$turn.Turn;wave=$turn.Wave;targetServantId=$command.targetServantId}
  $null=$usedSkills.Add("$($turn.Turn)/$($turn.Wave)/$($command.uniqueId)/$($Skill.number)")
 }
 try {
  try{$locked=$lock.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true};if(-not $locked){throw 'Another battle operation is running'}
  $context=& $CreateContext $Flow.repo
  if($null -ne $context.readinessSeconds){$clock.Restart()}
  if($context.battle.Status -ne 'matched'){throw 'One readable event battle is required'}
  $context.environment=[Convert]::ToUInt64($context.battle.EnvironmentAddress.Substring(2),16)
  $context.control=Read-FgoEventBattleControl $context {Event-BattleLimit}
  $identity=$Flow.reader.ReadEventBattleIdentity([ulong[]]@($context.environment))
  if($identity.QuestId -ne $Quest.QuestId -or $identity.Phase -ne ($Quest.Phase+1)){throw 'The live battle belongs to a different event quest or phase'}
  if($Settings.expectedMasterSkill){
   $support=$Flow.reader.ReadBattleSupport([ulong[]]@($context.environment))
   $masters=@($context.battle.MasterSkills | Where-Object Number -eq 3)
   if($support.Quest.QuestId -ne $Quest.QuestId -or (-not $Settings.useOwnedAttacker -and $support.ServantId -ne $Settings.supportServantId) -or
      $masters.Count -ne 1 -or $masters[0].SkillId -ne $Settings.expectedMasterSkill.skillId){throw 'The battle support or equipped master skill differs from the farming plan'}
   if($Settings.useOwnedAttacker){$Settings=Resolve-FgoOwnedWavePlan $Settings $context.battle $support}
  }
  if($Settings.waves){foreach($receipt in $WaveReceipts){
   if(-not $receipt -or $receipt.environment -cne $context.control.Environment -or $receipt.questId -ne $Quest.QuestId -or $receipt.phase -ne ($Quest.Phase+1) -or $receipt.wave -lt 0 -or $receipt.wave -ge $Settings.waves.Count){throw 'The saved wave receipt belongs to another battle'}
   $null=$submittedWaves.Add([int]$receipt.wave)
   $null=$submitted.Add("$($receipt.turn)/$($receipt.wave)");$turns++
  }}
  foreach($key in @('deviceId','hostPid','guestPid','guestStartTicks')){if($context.target.$key -ne $Flow.target.$key){throw 'Event battle process differs from the navigation process'}}
  $battleProgress=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) {Event-BattleLimit}
  if($Quest.RepeatProgress){Assert-FgoEventRepeatProgress $Quest $battleProgress $Quest.RepeatProgress}
  elseif($battleProgress.Phase -ne $Quest.Phase){throw 'Event battle progress differs from its selected quest phase'}
  for($verify=0;$verify -lt 2;$verify++){
   $freshIdentity=$Flow.reader.ReadEventBattleIdentity([ulong[]]@($context.environment))
   foreach($key in @('Root','Setup','QuestId','Phase')){if($identity.$key -ne $freshIdentity.$key){throw 'Event battle identity changed before entry confirmation'}}
  }
  $proof=@{questId=$identity.QuestId;phase=$identity.Phase;owner=$battleProgress.Owner;root=$identity.Root;data=$identity.Setup;environment=$context.control.Environment;proof='same-live-owned-battle-quest-and-phase-twice';inputSent=0}
  if($null -ne $context.readinessSeconds){$proof.readinessSeconds=$context.readinessSeconds;$proof.runtimeSource=$context.cacheDecision}
  & $Record 'event-battle-verified' $proof
  $turn=$context.control
  if($Settings.openingActorSkills.Count){$Settings=$Settings.Clone();$Settings.skillSteps=Resolve-FgoRoutedOpeningSkills $Settings (Event-Party);& $Record 'party-opening-plan' @{role=$Settings.routedRole;steps=$Settings.skillSteps}}
  if($ResumeHand){Assert-FgoEventResumeHand (ConvertTo-FgoAutomationBattle ($context.session.Reader.ReadParty([ulong[]]@($context.environment),$true,$true)) $context) $context.control $ResumeHand}
  $openingDone=$false;$turn=$context.control
  while($true){
   Event-BattleLimit
   $ui=Read-FgoEventSnapshot $Flow {Event-BattleLimit}
   if(Test-FgoEventBattleEndScreen $ui){return @{status='ended-without-result';questId=$Quest.QuestId;phase=($Quest.Phase+1);turns=$turns}}
   if(Test-FgoEventRecoveryDecision $ui){throw 'The party was defeated or a continue decision is required'}
   $control=Event-Control
   if($control.BattlePhase -eq 'ShowResult'){break}
   if($control.BattlePhase -notin @('Faze_Tactical','Tactical_Command') -or ($control.BattlePhase -eq 'Faze_Tactical' -and ($control.PlayerPhase -ne 'Wait_Select' -or $control.TargetWindowState -eq 3))){Start-Sleep -Milliseconds 250;continue}
   $turn=$control;$key="$($turn.Turn)/$($turn.Wave)"
   if(-not $openingDone){Assert-FgoEventExpectedFrontline $Settings (Event-Party)}
   if($submitted.Contains($key)){throw 'The submitted event turn returned without advancing; no retry'}
   if($turns -ge $Settings.maxTurns){throw 'Event battle reached maxTurns'}
   $waveStep=$null
   if($Settings.waves){
    $waveStep=Get-FgoWaveStep $Settings $turn (Event-Party) @($submittedWaves)
    $remainingSkills=$waveStep.steps
    if($WaveSkillResume){
     $remainingSkills=Get-FgoKingRaidResumeSteps $Settings $waveStep $WaveSkillResume $turn (Event-Party) $Quest (Get-FgoEventStoryProcessIdentity $Flow.target) $battleProgress
     & $Record 'king-raid-skill-resume-verified' @{usedSkills=$WaveSkillResume.usedSkills;remainingSkills=@($remainingSkills.token);environment=$turn.Environment;turn=$turn.Turn;wave=$turn.Wave}
     if($turn.BattlePhase -ceq 'Tactical_Command'){
      $hand=Event-Party $true;if($hand.selectedCards.Count){throw 'Cannot return a selected hand to master skill input'}
      $button=$Flow.reader.ReadKingRaidBattleButton505($context.environment,'back');$point=Get-FgoButtonTouchPoint $button
      Event-Tap $point.X $point.Y 'close-attack-for-master-skill' {
       Assert-FgoEventTurn (Event-Control) $turn
       if((Event-Party $true).selectedCards.Count){throw 'Selected hand changed before returning to skills'}
       $fresh=$Flow.reader.ReadKingRaidBattleButton505($context.environment,'back');foreach($k in @('Address','Panel','X','Y')){if($fresh.$k -ne $button.$k){throw 'Owned return-to-skills control changed'}}
      }
      $turn=Event-Poll {Event-Control} {param($v)$v.BattlePhase -ceq 'Faze_Tactical' -and $v.PlayerPhase -ceq 'Wait_Select'}
      & $Record 'input-confirmed' @{kind='return-to-skills';environment=$turn.Environment;turn=$turn.Turn;wave=$turn.Wave}
     }
    }
    if($turn.BattlePhase -cne 'Faze_Tactical' -and $remainingSkills.Count){throw 'Explicit wave skills require the unopened command hand'}
    & $Record 'wave-plan' @{wave=$waveStep.wave;turn=$turn.Turn;skills=$waveStep.skills;cards=$waveStep.cards}
    foreach($skill in $remainingSkills){Event-Skill $skill};$WaveSkillResume=$null
   }
   if(-not $openingDone -and $Settings.skillSteps.Count -and $turn.Turn -ne 1){throw 'Opening skills require the first battle turn'}
   if(-not $openingDone -and $turn.BattlePhase -eq 'Faze_Tactical'){
    foreach($skill in $Settings.skillSteps){Event-Skill $skill}
    $openingDone=$true
   }elseif(-not $openingDone -and $Settings.skillSteps.Count){throw 'The hand is already open before configured opening skills'}
   if($Settings.autoChargeAndBuffSkills -and $turn.BattlePhase -eq 'Faze_Tactical'){
    for($skillIndex=0;$skillIndex -lt 9;$skillIndex++){
     $party=Event-Party
     $ids=[int[]]@($party.members.skills|Where-Object canExecute|ForEach-Object {$_.skillId})
     $null=Get-FgoEventSkillEffects $Flow.repo $ids $effects {Event-BattleLimit}
     $usage=if($Settings.autoSkillUsage){$Settings.autoSkillUsage}else{'charge-and-buffs'}
     $automatic=Get-FgoEventAutomaticSkillPlan $party $usedSkills $effects $usage
     if(-not $automatic){break}
     & $Record 'automatic-skill-plan' $automatic
     Event-Skill $automatic
    }
   }
   if($turn.BattlePhase -eq 'Faze_Tactical'){
    Event-Tap 1129 609 'open-attack' {
     $fresh=Event-Control;Assert-FgoEventTurn $fresh $turn
     if($fresh.BattlePhase -ne 'Faze_Tactical' -or $fresh.PlayerPhase -ne 'Wait_Select' -or $fresh.TargetWindowState -eq 3){throw 'Event attack input is not ready'}
    }
   }
   $hand=Event-Poll {Event-Party $true} {param($v)$v.cardsStatus -eq 'matched' -and $v.battlePhase -eq 'Tactical_Command'}
   $null=Event-Poll {Event-CommandReady} {param($v)$v.Ready} 30
   $hand=Event-Party $true
   $prefix=@()
   if($ResumeHand){Assert-FgoEventResumeHand $hand $turn $ResumeHand;$prefix=@($ResumeHand.prefix);$ResumeHand=$null}
   & $Record 'input-confirmed' @{kind='attack-open';turn=$turn.Turn;wave=$turn.Wave;prefix=$prefix;environment=$turn.Environment}
   $npOrder=if($Settings.npOrder){$Settings.npOrder}else{'display'}
   $keys=if($waveStep){Resolve-FgoWaveCards $hand $waveStep $prefix}elseif($Settings.repeatCards){Resolve-FgoEventRepeatCards $Settings $hand $prefix}else{Get-FgoEventCardOrder $hand $Settings.cardPriority $prefix -NpOrder $npOrder};$plan=Get-FgoEventAttackPlan $hand $keys
   & $Record 'event-turn-plan' @{turn=$turn.Turn;wave=$turn.Wave;order=$keys}
   for($i=$prefix.Count;$i -lt 3;$i++){
    $prefix=@();if($i -gt 0){$prefix=@($keys[0..($i-1)])}
    Event-Tap $plan[$i].x $plan[$i].y ('card-'+($i+1)) {
     Assert-FgoEventTurn (Event-Control) $turn
     if(-not (Event-CommandReady).Ready){throw 'Event command card input is not ready'}
     $fresh=Event-Party $true
     if(-not (Test-FgoCardPrefix @($fresh.selectedCards) $prefix)){throw 'Event card prefix changed'}
     foreach($entry in $plan){
      $card=@($fresh.cards|Where-Object key -eq $entry.key)
      if($card.Count -ne 1){throw 'Event card is missing'}
      foreach($field in @('ownerUniqueId','servantId','treasureDeviceId','type')){if($card[0].$field -cne $entry.$field){throw 'Event card identity changed'}}
     }
     $next=@($fresh.cards|Where-Object key -eq $keys[$i])[0]
     if((-not $next.canSelect -and -not ($next.kind -eq 'normal' -and $next.canSelectInactiveNormal)) -or $next.selected){throw 'Event card became unavailable'}
    } @{kind='card';card=$keys[$i];prefix=@($keys[0..$i]);ownerUniqueId=$plan[$i].ownerUniqueId}
    $expected=@($keys[0..$i])
    $null=Event-Poll {$context.session.Reader.ReadCommandReceipt($context.environment)} {param($v)
     $v.Environment -ceq $context.control.Environment -and $v.Turn -eq $turn.Turn -and $v.Wave -eq $turn.Wave -and (Test-FgoCardPrefix @($v.SelectedCards) $expected)
    } 60
    & $Record 'input-confirmed' @{kind='card';turn=$turn.Turn;wave=$turn.Wave;prefix=$expected;environment=$turn.Environment}
   }
   $null=$submitted.Add($key);$null=$submittedWaves.Add([int]$turn.Wave);$turns++
   & $Record 'event-turn-submitted' @{turn=$turn.Turn;wave=$turn.Wave;order=$keys;environment=$context.control.Environment;questId=$Quest.QuestId;phase=($Quest.Phase+1)}
   $null=Event-Poll {
    $v=Event-Control
    if($v.BattlePhase -eq 'CheckContinue'){
     $decision=Read-FgoEventSnapshot $Flow {Event-BattleLimit}
     if(Test-FgoEventBattleEndScreen $decision){return @{BattlePhase='EventEndNotice'}}
     if(Test-FgoEventRecoveryDecision $decision){return @{BattlePhase='EventRecoveryDecision'}}
    }
    return $v
   } {param($v)$v.BattlePhase -in @('ShowResult','EventEndNotice','EventRecoveryDecision') -or $v.Turn -gt $turn.Turn -or $v.Wave -gt $turn.Wave} 180
  }
  $final=Invoke-FgoResultSequence -TransitionSeconds $ResultTransitionSeconds -Deadline $Settings.battleSeconds -Elapsed {$clock.Elapsed.TotalSeconds} -Record $Record -CheckLimit {Event-BattleLimit} -ReadCompletion {
   param($owner)
   if($ReadAlternativeCompletion){$completion=& $ReadAlternativeCompletion $Flow $Quest $identity $battleProgress $context $owner {Event-BattleLimit};if($completion){return $completion}}
   # A map's in-flight return is not a list-event terminal. Keep waiting on
   # its dedicated proof; do not read legacy list geometry after it returns null.
   if($RequireAlternativeCompletion){return $null}
   if(-not $owner){return $null}
   $ui=Read-FgoEventSnapshot $Flow {Event-BattleLimit}
   if($ui.SceneChanging -or $ui.Scene -eq 'BattleRootComponent'){return $null}
   $after=Read-FgoEventProgress $Flow ([int]$Quest.QuestId) {Event-BattleLimit}
   if(-not (Test-FgoEventProgressAdvanced $battleProgress $after)){return $null}
   $owned=$false;$terminal=$null;$story=$null
   if($ui.Scene -eq 'TerminalSceneComponent'){
    if($ui.SceneState -cne 'Idle'){return $null}
    $terminal=Read-FgoEventTerminal $Flow {Event-BattleLimit}
    if($terminal.WarId -le 0){return $null}
    $owned=$terminal.WarId -eq $Quest.WarId
   }
   elseif($ui.Scene -eq 'EventRewardRootComponent'){$reward=$Flow.reader.ReadEventRewardPanel([int]$Quest.WarId);$owned=$reward.Root -eq $ui.SceneRoot}
   else{$story=Read-FgoEventStory $Flow (Get-FgoEventStoryClass $Flow) {Event-BattleLimit} $Quest;$owned=$story.Active -and $story.SceneRoot -eq $ui.SceneRoot -and $story.QuestId -eq $Quest.QuestId -and $story.Phase -eq ($Quest.Phase+1)}
   if(-not $owned){
    & $Record 'event-return-rejected' @{questId=$Quest.QuestId;phase=($Quest.Phase+1);scene=$ui.Scene;sceneState=$ui.SceneState;root=$ui.SceneRoot;terminalWarId=$terminal.WarId;storyQuestId=$story.QuestId;storyPhase=$story.Phase;storyActive=$story.Active}
    throw 'Completed event battle returned to an unowned scene'
   }
   return @{Status='completed';ScreenState='quest-progress-confirmed';BattleId=$owner.BattleId;questId=$Quest.QuestId;phase=($Quest.Phase+1);before=$battleProgress;after=$after;scene=$ui.Scene;root=$ui.SceneRoot;proof='live-quest-progress-and-owned-return-scene'}
  } -Read {
   Event-BattleLimit;$context.session.Reader.ReadResultNavigation($context.environment)
  } -Tap {param($action,$screen)
   Event-Tap $action.x $action.y ('result-'+$action.kind) {
    if($screen.ScreenState -eq 'showEq'){Assert-FgoEquipmentRewardUncovered $Flow.repo}
    $fresh=$context.session.Reader.ReadResultNavigation($context.environment);Assert-FgoSameResult $fresh $screen
    $current=Get-FgoResultAction $fresh
    if(-not $current -or $current.key -cne $action.key -or $current.kind -cne $action.kind -or $fresh.DialogWindow -cne $screen.DialogWindow){throw 'Event result input changed'}
   }
   if($screen.ScreenState -eq 'showEq'){& $Record 'equipment-detail-closed' (Complete-FgoEquipmentRewardDetail $Flow.repo $screen)}
  }
  & $SaveContext $context
  return @{status='completed';questId=$Quest.QuestId;phase=($Quest.Phase+1);turns=$turns;resultState=$final.ScreenState}
 }finally{if($context){$context.session.Dispose()};if($locked){$lock.ReleaseMutex()};$lock.Dispose()}
}
