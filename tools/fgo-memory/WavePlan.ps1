# Explicit farming commands. No automatic skills or replacement cards are added.
. (Join-Path $PSScriptRoot 'FastRunConfig.ps1')
function Get-FgoQuestFarmStateRoot($Root,$Settings){
 if($Settings.expectedMasterSkill){return Join-Path $Root ([string]$Settings.expectedQuest.questId)}
 return $Root
}
function Assert-FgoEventMasterSkill($Settings,$Quest,$Skill,$Command,$Control,[int]$VersionCode){
 if($Settings.raidTarget -ceq 'kinmega-nebaneba' -and $Command.skillId -eq 980005 -and $Skill.number -eq 2){return}
 $target=if($Settings.useOwnedAttacker){$Settings.ownedAttackerPosition}else{'left'}
 if($VersionCode -ne 506 -or -not $Settings.expectedMasterSkill -or $Quest.QuestId -ne 94164108 -or $Quest.Phase -ne 0 -or
    $Control.Wave -ne 2 -or $Skill.position -cne 'master' -or $Skill.number -ne 3 -or -not $target -or
    $Skill.target -cne $target -or $Command.skillId -ne 980012 -or $Command.targetServantId -ne 4000100){
  throw 'Unsupported event master skill'
 }
}
function Initialize-FgoWavePlan($Settings){
 if($Settings.Contains('useOwnedAttacker') -and ($Settings.useOwnedAttacker -isnot [bool] -or
    ($Settings.useOwnedAttacker -and (-not $Settings.expectedMasterSkill -or $Settings.expectedActors.Count -ne 2 -or
     $Settings.Contains('supportServantId') -or $Settings.Contains('supportLevel') -or $Settings.supportServant -or $Settings.supportEquipment.Count)))){
  throw 'Owned attacker requires the fixed wave plan and unrestricted support'
 }
 if($Settings.Contains('expectedMasterSkill')){
  $master=$Settings.expectedMasterSkill
  if($master -isnot [Collections.IDictionary] -or $master.Count -ne 2 -or $master.number -ne 3 -or $master.skillId -ne 980012 -or
     $Settings.expectedQuest.questId -ne 94164108 -or $Settings.expectedQuest.phase -ne 0 -or
     $Settings.expectedEvent.warId -ne 9208 -or $Settings.expectedEvent.eventId -ne 80639 -or
     (-not $Settings.useOwnedAttacker -and $Settings.supportServantId -ne 4000100) -or
     $Settings.expectedActors.left -ne 4000100 -or $Settings.expectedActors.center -ne 2801400 -or
     $Settings.raidTarget -or $Settings.waves.Count -ne 3 -or $Settings.finishLastWaveWithNormalCards){
   throw 'Unsupported fixed-quest event master skill profile'
  }
  $masterWaves=@($Settings.waves | Where-Object { $_.skills -cmatch '^MS' })
  if($masterWaves.Count -ne 1 -or $masterWaves[0].wave -ne 3 -or
     @($masterWaves[0].skills -cmatch '^MS').Count -ne 1 -or $masterWaves[0].skills[0] -cne 'MS3-L'){
   throw 'The event master skill must open wave 3 and target the attacker'
  }
 }
 if(-not $Settings.waves){return}
 if(-not $Settings.expectedQuest -or $Settings.waves -isnot [array] -or $Settings.waves.Count -notin 1..9 -or $Settings.autoChargeAndBuffSkills -or $Settings.openingSkills.Count){throw 'Wave plans require a fixed quest and exclusive explicit skills'}
 if($Settings.expectedActors -isnot [Collections.IDictionary] -or $Settings.expectedActors.Count -lt 1){throw 'Wave plans require expectedActors'}
 foreach($position in $Settings.expectedActors.Keys){if($position -cnotin @('left','center','right') -or ($Settings.expectedActors[$position] -isnot [int] -and $Settings.expectedActors[$position] -isnot [long]) -or $Settings.expectedActors[$position] -le 0){throw 'Invalid expected wave actor'}}
 for($i=0;$i -lt $Settings.waves.Count;$i++){
  $wave=$Settings.waves[$i]
  if($wave -isnot [Collections.IDictionary] -or $wave.Count -ne 3 -or $wave.wave -ne ($i+1) -or $wave.skills -isnot [array] -or $wave.cards -isnot [array] -or $wave.cards.Count -ne 3){throw 'Waves must be consecutive with skills and exactly three cards'}
  $validated=ConvertTo-FgoFastRunSettings $wave.skills @('LNP','LBuster','LBuster') 120
  $wave.steps=@($validated.steps|ForEach-Object { $_.explicit=$true;$_ })
  $wave.actorIds=$Settings.expectedActors.Clone()
  foreach($step in $wave.steps){
   if($step.position -ne 'master'){if(-not $Settings.expectedActors[$step.position]){throw 'Wave skill source requires an expected actor'};$step.expectedServantId=$Settings.expectedActors[$step.position]}
   if($step.target){if(-not $Settings.expectedActors[$step.target]){throw 'Wave skill target requires an expected actor'};$step.expectedTargetServantId=$Settings.expectedActors[$step.target]}
  }
  if($Settings.raidTarget -ceq 'kinmega-nebaneba'){foreach($step in $wave.steps){if($step.position -ceq 'master'){$step.skillId=980005}}}
  if($Settings.expectedMasterSkill){foreach($step in $wave.steps){if($step.position -ceq 'master'){$step.skillId=$Settings.expectedMasterSkill.skillId}}}
  $np=[Collections.Generic.HashSet[string]]::new()
  foreach($token in $wave.cards){
   if($token -isnot [string] -or ($token -cnotin @('AnyNormal','AnyBuster') -and $token -cnotmatch '^[LCR](NP|Buster|Arts|Quick)$')){throw 'Invalid wave card command'}
   if($token -cmatch '^[LCR]NP$' -and -not $np.Add($token)){throw 'Duplicate wave NP'}
  }
 }
}
function Resolve-FgoOwnedWavePlan($Settings,$NativeBattle,$Support){
 $bound=$Settings.Clone()
 $bound.expectedActors=@{}
 $bound.expectedActorUniqueIds=@{}
 $positionByTemplate=@{}
 $letterByPosition=@{left='L';center='C';right='R'}
 $letterByTemplate=@{}
 $supportAddress='0x{0:X}' -f $Support.Actor
 foreach($position in $Settings.expectedActors.Keys){
  $id=$Settings.expectedActors[$position]
  $members=@($NativeBattle.Members | Where-Object {$_.Position -cin @('left','center','right') -and $_.Hp -gt 0 -and
   $_.ServantId -eq $id -and $_.VirtualAddress -cne $supportAddress})
  if($members.Count -ne 1){throw "The battle frontline does not have the owned servant $id"}
  $member=$members[0];$actual=$member.Position
  $positionByTemplate[$position]=$actual
  $letterByTemplate[$letterByPosition[$position]]=$letterByPosition[$actual]
  $bound.expectedActors[$actual]=$id
  $bound.expectedActorUniqueIds[$actual]=$member.UniqueId
 }
 $bound.ownedAttackerPosition=$positionByTemplate.left
 $bound.waves=@(foreach($wave in $Settings.waves){
  $mapped=$wave.Clone()
  $mapped.actorIds=$bound.expectedActors
  $mapped.steps=@(foreach($step in $wave.steps){
   $resolved=$step.Clone()
   if($step.position -cne 'master'){$resolved.position=$positionByTemplate[$step.position]}
   if($step.target){$resolved.target=$positionByTemplate[$step.target]}
   $source=if($step.position -ceq 'master'){'M'}else{$letterByPosition[$resolved.position]}
   $resolved.token=$source+'S'+$step.number
   if($resolved.target){$resolved.token+='-'+$letterByPosition[$resolved.target]}
   $resolved
  })
  $mapped.skills=@($mapped.steps | ForEach-Object token)
  $mapped.cards=@(foreach($token in $wave.cards){
   if($token -cmatch '^[LCR]'){$letterByTemplate[$token.Substring(0,1)]+$token.Substring(1)}else{$token}
  })
  $mapped
 })
 return $bound
}
function Assert-FgoOwnedWaveActors($Settings,$Battle){
 foreach($position in $Settings.expectedActorUniqueIds.Keys){
  $actors=@($Battle.members | Where-Object position -ceq $position)
  if($actors.Count -ne 1 -or $actors[0].uniqueId -ne $Settings.expectedActorUniqueIds[$position] -or
     $actors[0].servantId -ne $Settings.expectedActors[$position] -or $actors[0].hp -le 0){
   throw "The owned wave actor at $position is missing or changed"
  }
 }
}
function Get-FgoWaveStep($Settings,$Control,$Battle,[int[]]$SubmittedWaves=@()){
 # Choose by the observed wave, not an assumed relationship to turnCount.
 # Completed-wave receipts prevent replaying a wave's skills and card recipe.
 $number=[int]$Control.Wave+1
 if($Settings.finishLastWaveWithNormalCards -and $Control.Turn -gt 1 -and $number -eq $Settings.waves.Count -and @(0..($Settings.waves.Count-1)|Where-Object {$_ -notin $SubmittedWaves}).Count -eq 0){
  return @{wave=$number;skills=@();steps=@();cards=@('AnyNormal','AnyNormal','AnyNormal');cleanup=$true}
 }
 if($number -lt 1 -or $number -gt $Settings.waves.Count -or $Control.Turn -lt 1 -or [int]$Control.Wave -in $SubmittedWaves -or ($Settings.raidTarget -ceq 'kinmega-nebaneba' -and $Control.Turn -gt 1)){throw 'The battle differs from the specified one-attack-per-wave plan'}
 if($Settings.expectedMasterSkill -and $SubmittedWaves.Count -ne [int]$Control.Wave){throw 'A previous wave has no confirmed attack'}
 foreach($position in $Settings.expectedActors.Keys){
  $actor=@($Battle.members|Where-Object position -ceq $position)
  if($actor.Count -ne 1 -or $actor[0].hp -le 0 -or $actor[0].servantId -ne $Settings.expectedActors[$position]){throw "The planned actor at $position is missing or changed"}
 }
 return $Settings.waves[$number-1]
}
function Resolve-FgoWaveCards($Battle,$Wave,[string[]]$ConfirmedPrefix=@()){
 if($Battle.cardsStatus -cne 'matched' -or $Battle.battlePhase -cne 'Tactical_Command' -or $Battle.cardSelectionLimit -ne 3 -or $ConfirmedPrefix.Count -gt 2 -or -not(Test-FgoCardPrefix @($Battle.selectedCards) $ConfirmedPrefix)){throw 'Wave cards need a verified current hand'}
 if(@($Battle.cards.key|Sort-Object -Unique).Count -ne $Battle.cards.Count){throw 'Duplicate wave card keys'}
 $positions=@{L='left';C='center';R='right'};$order=@()
 for($i=0;$i -lt 3;$i++){
  $token=$Wave.cards[$i]
  $candidates=@($Battle.cards|Where-Object {
   $_.key -cnotin $order -and ($_.canSelect -or ($i -lt $ConfirmedPrefix.Count -and $_.selected))
  })
  if($token -ceq 'AnyNormal'){$candidates=@($candidates|Where-Object kind -ceq 'normal'|Sort-Object @{Expression={switch($_.type){Buster{0} Arts{1} Quick{2} default{9}}}},index)}
  elseif($token -ceq 'AnyBuster'){$candidates=@($candidates|Where-Object {$_.kind -ceq 'normal' -and $_.type -ceq 'Buster'}|Sort-Object index)}
  else{
   $position=$positions[$token.Substring(0,1)];$type=$token.Substring(1)
   $candidates=@($candidates|Where-Object {$_.ownerPosition -ceq $position -and (-not $Wave.actorIds -or $_.servantId -eq $Wave.actorIds[$position]) -and $(if($type -ceq 'NP'){$_.kind -ceq 'np'}else{$_.kind -ceq 'normal' -and $_.type -ceq $type})}|Sort-Object index)
  }
  if($i -lt $ConfirmedPrefix.Count){$candidates=@($candidates|Where-Object {$_.key -ceq $ConfirmedPrefix[$i] -and $_.selected})}
  if(-not $candidates.Count){throw "Specified card is unavailable: wave $($Wave.wave), card $($i+1), $token"}
  $order+=@([string]$candidates[0].key)
 }
 return ,([string[]]$order)
}
