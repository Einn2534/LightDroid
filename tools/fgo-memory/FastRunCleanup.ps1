# Follow-up normal attacks within the same verified battle. Opening skills are never replayed.
. (Join-Path $PSScriptRoot 'AttackCommand.ps1')
function Assert-FgoCleanupControl($Current,$Expected){
 foreach($key in @('Environment','DataAddress','LogicAddress','PerformanceAddress','Turn','Wave')){
  if($null -eq $Current.$key -or $Current.$key -cne $Expected.$key){throw "Cleanup battle changed: $key"}
 }
}
function Assert-FgoCleanupParty($Battle,$Expected,[int[]]$Priority,[switch]$AllowAnyRight){
 if($Battle.status -cne 'auto-discovered' -or $Battle.environment -cne $Expected.Environment -or $Battle.dataAddress -cne $Expected.DataAddress -or $Battle.turn -ne $Expected.Turn -or $Battle.wave -ne $Expected.Wave){throw 'Cleanup party belongs to another battle or turn'}
 $living=@($Battle.members|Where-Object {$_.position -cin @('left','center','right') -and $_.hp -gt 0})
 if($living.Count -notin 1..3 -or @($living.position|Sort-Object -Unique).Count -ne $living.Count -or @($living.uniqueId|Sort-Object -Unique).Count -ne $living.Count){throw 'Cleanup frontline is missing or ambiguous'}
 foreach($actor in $living){
  $anyRight=$AllowAnyRight -and $actor.position -ceq 'right'
  if($actor.uniqueId -le 0 -or $actor.servantId -le 0 -or (-not $anyRight -and $actor.servantId -notin $Priority)){throw 'An unconfigured servant is deployed during cleanup'}
 }
}
function Resolve-FgoCleanupCards($Battle,[int[]]$Priority,[switch]$AllowAnyRight,[switch]$BusterFirst){
 if($Battle.status -cne 'auto-discovered' -or $Battle.battlePhase -cne 'Tactical_Command' -or $Battle.cardsStatus -cne 'matched' -or $Battle.cardSelectionLimit -ne 3 -or @($Battle.selectedCards).Count){throw 'Cleanup requires an unselected verified hand'}
 if(-not $Priority.Count -or @($Priority|Sort-Object -Unique).Count -ne $Priority.Count -or @($Battle.cards.key|Sort-Object -Unique).Count -ne $Battle.cards.Count){throw 'Cleanup priority or card keys are ambiguous'}
 $candidates=@($Battle.cards|Where-Object {$_.kind -ceq 'normal' -and $_.canSelect -and -not $_.selected})
 foreach($card in $candidates){
  $owner=@($Battle.members|Where-Object {$_.position -cin @('left','center','right') -and $_.position -ceq $card.ownerPosition -and $_.uniqueId -eq $card.ownerUniqueId -and $_.servantId -eq $card.servantId -and $_.hp -gt 0})
  $anyRight=$AllowAnyRight -and $card.ownerPosition -ceq 'right'
  if($owner.Count -ne 1 -or $card.ownerUniqueId -le 0 -or $card.servantId -le 0 -or
     (-not $anyRight -and $card.servantId -notin $Priority) -or $card.type -cnotin @('Buster','Arts','Quick')){throw 'Cleanup card owner or type is unsupported'}
 }
 if($BusterFirst){
  $ordered=@($candidates|Sort-Object @{Expression={[int]($_.type -cne 'Buster')}},index)
 }else{
  $rank=@{};for($i=0;$i -lt $Priority.Count;$i++){$rank[$Priority[$i]]=$i}
  $ordered=@($candidates|Sort-Object @{Expression={if($AllowAnyRight -and $_.ownerPosition -ceq 'right'){$Priority.Count}else{$rank[[int]$_.servantId]}}},@{Expression={switch -CaseSensitive ($_.type){Buster{0} Arts{1} Quick{2}}}},index)
 }
 if($ordered.Count -lt 3){throw 'Fewer than three selectable cleanup normal cards'}
 return ,([string[]]@($ordered[0..2].key))
}
function Wait-FgoCleanupRead {
 param([scriptblock]$Read,[scriptblock]$Ready,[scriptblock]$CheckLimit,[scriptblock]$Elapsed,[double]$Deadline,
  [scriptblock]$Delay={param($Milliseconds) Start-Sleep -Milliseconds $Milliseconds})
 $until=[Math]::Min($Deadline,((& $Elapsed)+10))
 do{
  & $CheckLimit;$value=$null
  try{$value=& $Read}catch{
   # Only the reader's known changing-card observations can be polled. Unknown
   # schemas, process changes and other unsupported states leave this battle stopped.
   if($_.Exception.GetBaseException().Message -cnotin @('Card state changed during read','Card selection is changing','Card list changed during read')){throw}
  }
  if($null -ne $value -and (& $Ready $value)){return $value}
  & $Delay 75
 }while((& $Elapsed) -lt $until)
 throw 'Cleanup input transition was not confirmed; no retry'
}
function Invoke-FgoCleanupTurn {
 param($Settings,$State,$Control,[scriptblock]$ReadControl,[scriptblock]$ReadParty,[scriptblock]$ReadReceipt,
  [scriptblock]$SendTap,[scriptblock]$CheckLimit,[scriptblock]$Elapsed,[double]$Deadline,[scriptblock]$Record,
  [scriptblock]$Delay={param($Milliseconds) Start-Sleep -Milliseconds $Milliseconds},[Parameter(Mandatory)][scriptblock]$ReadInput)
 if($Control.BattlePhase -cnotin @('Faze_Tactical','Tactical_Command') -or $Control.Turn -le $State.openingTurn){return}
 if($Settings.busterCleanupStartTurn -and $Control.Turn -lt $Settings.busterCleanupStartTurn){throw 'The battle has not reached the configured Buster cleanup turn'}
 if($Settings.busterCleanupAfterMainHand -and -not $State.mainHandSubmitted){throw 'Buster cleanup requires a confirmed main attack'}
 if(-not $Settings.cleanupServantPriority){throw 'The specified attack did not end the battle'}
 foreach($key in @('Environment','DataAddress','LogicAddress','PerformanceAddress','Wave')){
  if($null -eq $Control.$key -or $Control.$key -cne $State.initial.$key){throw "Cleanup battle changed: $key"}
 }
 if($Control.Turn -lt $State.lastSubmittedTurn){throw 'Cleanup turn moved backwards'}
 if($Control.Turn -eq $State.lastSubmittedTurn){return}
 if($Control.BattlePhase -ceq 'Faze_Tactical' -and ($Control.PlayerPhase -cne 'Wait_Select' -or $Control.TargetWindowState -notin @(1,2))){return}
 $expected=$Control;$priority=[int[]]$Settings.cleanupServantPriority
 $allowAnyRight=$Settings.expectedActors.right -ceq 'any'
 & $CheckLimit
 $party=& $ReadParty $false;Assert-FgoCleanupParty $party $expected $priority -AllowAnyRight:$allowAnyRight
 & $Record 'cleanup-start' @{turn=$expected.Turn;wave=$expected.Wave;priority=$priority;members=$party.members}
 # Claim this turn before the first input. An uncertain delivery must propagate
 # to the caller and cannot cause the opening tap or any card to be replayed.
 $State.lastSubmittedTurn=$expected.Turn
 if($Control.BattlePhase -ceq 'Faze_Tactical'){& $SendTap 1129 609 {
  & $CheckLimit;$fresh=& $ReadControl;Assert-FgoCleanupControl $fresh $expected
  if($fresh.BattlePhase -cne 'Faze_Tactical' -or $fresh.PlayerPhase -cne 'Wait_Select' -or $fresh.TargetWindowState -notin @(1,2)){throw 'Cleanup attack UI is not ready'}
  Assert-FgoCleanupParty (& $ReadParty $false) $expected $priority -AllowAnyRight:$allowAnyRight
 }}
 $wait=@{CheckLimit=$CheckLimit;Elapsed=$Elapsed;Deadline=$Deadline;Delay=$Delay}
 $readyCardInput=Wait-FgoCleanupRead @wait -Read $ReadInput -Ready {param($v)
  if($v.Environment -cne $expected.Environment -or $v.DataAddress -cne $expected.DataAddress -or $v.Turn -ne $expected.Turn -or $v.Wave -ne $expected.Wave){throw 'Cleanup input belongs to another battle or turn'}
  # The previous turn's draw count can remain until the next hand accepts input.
  if(-not $v.Ready){return $false}
  if($v.SelectedCount -ne 0){throw 'Cleanup requires an unselected verified hand'}
  return $true
 }
 & $Record 'cleanup-input-ready' $readyCardInput
 $hand=Wait-FgoCleanupRead @wait -Read {& $ReadParty $true} -Ready {param($v) Assert-FgoCleanupParty $v $expected $priority -AllowAnyRight:$allowAnyRight; $v.cardsStatus -ceq 'matched' -and $v.battlePhase -ceq 'Tactical_Command'}
 $keys=Resolve-FgoCleanupCards $hand $priority -AllowAnyRight:$allowAnyRight -BusterFirst:($Settings.busterCleanupStartTurn -or $Settings.busterCleanupAfterMainHand)
 $plan=Get-FgoAttackPlan $hand $keys
 & $Record 'cleanup-attack-plan' @{turn=$expected.Turn;wave=$expected.Wave;order=$keys;cards=$hand.cards;plan=$plan}
 for($i=0;$i -lt 3;$i++){
  $null=Wait-FgoCleanupRead @wait -Read $ReadInput -Ready {param($v)
   if($v.Environment -cne $expected.Environment -or $v.DataAddress -cne $expected.DataAddress -or $v.Turn -ne $expected.Turn -or $v.Wave -ne $expected.Wave -or $v.CommandAddress -cne $readyCardInput.CommandAddress){throw 'Cleanup input owner changed'}
   if($v.SelectedCount -ne $i){throw 'Cleanup selected prefix changed'}
   $v.Ready
  }
  $prefix=@();if($i -gt 0){$prefix=@($keys[0..($i-1)])}
  & $SendTap $plan[$i].x $plan[$i].y {
   & $CheckLimit;Assert-FgoCleanupControl (& $ReadControl) $expected
   $freshInput=& $ReadInput
   if(-not $freshInput.Ready -or $freshInput.Environment -cne $expected.Environment -or $freshInput.DataAddress -cne $expected.DataAddress -or $freshInput.Turn -ne $expected.Turn -or $freshInput.Wave -ne $expected.Wave -or $freshInput.CommandAddress -cne $readyCardInput.CommandAddress -or $freshInput.SelectedCount -ne $i){throw 'Cleanup card input is not ready'}
   $fresh=& $ReadParty $true;Assert-FgoCleanupParty $fresh $expected $priority -AllowAnyRight:$allowAnyRight
   if($fresh.cardsStatus -cne 'matched' -or $fresh.battlePhase -cne 'Tactical_Command' -or $fresh.cardSelectionLimit -ne 3 -or -not (Test-FgoCardPrefix @($fresh.selectedCards) $prefix)){throw 'Cleanup hand or selected prefix changed'}
   foreach($entry in $plan){
    $current=@($fresh.cards|Where-Object key -ceq $entry.key)
    if($current.Count -ne 1 -or $current[0].ownerUniqueId -ne $entry.ownerUniqueId -or $current[0].servantId -ne $entry.servantId -or $current[0].treasureDeviceId -ne $entry.treasureDeviceId -or $current[0].type -cne $entry.type){throw 'Cleanup card identity changed'}
   }
   $next=@($fresh.cards|Where-Object key -ceq $keys[$i])[0]
   if(-not $next.canSelect -or $next.selected){throw 'Cleanup card is no longer selectable'}
  }
  $prefixExpected=@($keys[0..$i])
  $receipt=Wait-FgoCleanupRead @wait -Read {& $ReadReceipt} -Ready {param($v)
   if($v.Environment -cne $expected.Environment -or $v.Turn -ne $expected.Turn -or $v.Wave -ne $expected.Wave){throw 'Cleanup receipt belongs to another battle or turn'}
   Test-FgoCardPrefix @($v.SelectedCards) $prefixExpected
  }
  & $Record 'cleanup-card-confirmed' $receipt
 }
 $submitted=@{turn=$expected.Turn;wave=$expected.Wave;order=$keys}
 $State.turns.Add($submitted)
 & $Record 'cleanup-attack-submitted' $submitted
}
