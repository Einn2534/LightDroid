# Explicit later-turn skills share the guarded skill/card executor with turn 1.
# Bind identities now; availability is checked immediately before EACH skill.
# Cooldown-reduction skills can therefore enable later skills in this sequence.
function Assert-FgoTurnPartyIdentity($Initial,$Current){
 foreach($position in @('left','center','right')){
  $before=@($Initial.members|Where-Object position -CEQ $position)
  $after=@($Current.members|Where-Object position -CEQ $position)
  if($before.Count -ne 1 -or $after.Count -ne 1 -or $before[0].uniqueId -ne $after[0].uniqueId -or $before[0].servantId -ne $after[0].servantId -or $after[0].hp -le 0){throw 'Planned frontline identity changed between turns'}
 }
}
function Get-FgoTurnSkillBindings($Steps,$Battle){
 $bound=@()
 foreach($step in $Steps){
  $actors=@(if($step.position -ceq 'master'){@{uniqueId=0;servantId=0;hp=1;skills=$Battle.masterSkills}}else{$Battle.members|Where-Object position -CEQ $step.position})
  if($actors.Count -ne 1 -or $actors[0].hp -le 0){throw 'Planned skill actor is missing'}
  $skills=@($actors[0].skills|Where-Object number -EQ $step.number)
  if($skills.Count -ne 1 -or $skills[0].skillId -le 0){throw 'Planned skill identity is missing or ambiguous'}
  $target=$null
  if($step.target){
   $targets=@($Battle.members|Where-Object position -CEQ $step.target)
   if($targets.Count -ne 1 -or $targets[0].hp -le 0){throw 'Planned skill target is missing'}
   $target=$targets[0]
  }
  $copy=@{};foreach($key in $step.Keys){$copy[$key]=$step[$key]}
  $copy.plan=@{skillId=$skills[0].skillId;uniqueId=$actors[0].uniqueId;servantId=$actors[0].servantId;targetUniqueId=$target.uniqueId;targetServantId=$target.servantId}
  $bound+=,$copy
 }
 return ,$bound
}
function Test-FgoUsePlannedTurn($Settings,$State,[int]$Turn){
 if($Settings.turnPlans){return $true}
 if(-not $Settings.handBranch){return $false}
 if($Settings.busterCleanupAfterMainHand){return (-not $State.mainHandSubmitted)}
 return (-not $Settings.busterCleanupStartTurn -or $Turn -lt $Settings.busterCleanupStartTurn)
}
function Get-FgoNextTurnPlan($Settings,$State,$Control){
 foreach($key in @('Environment','DataAddress','LogicAddress','PerformanceAddress','Wave')){
  if($null -eq $Control.$key -or $Control.$key -cne $State.initial.$key){throw "Planned battle changed: $key"}
 }
 if($Control.Turn -lt $State.lastSubmittedTurn){throw 'Planned battle turn moved backwards'}
 if($Control.Turn -eq $State.lastSubmittedTurn){return $null}
 if($Control.Turn -ne ($State.lastSubmittedTurn+1)){throw 'Planned battle skipped a turn'}
 $plans=@(if($Settings.handBranch){$Settings.handBranch}else{$Settings.turnPlans|Where-Object turn -EQ $Control.Turn})
 if($plans.Count -ne 1){throw 'The battle exceeded the explicitly configured turns'}
 if($Control.BattlePhase -ceq 'Tactical_Command'){throw 'A planned skill turn already has open cards; no skills replayed'}
 if($Control.BattlePhase -cne 'Faze_Tactical' -or $Control.PlayerPhase -cne 'Wait_Select' -or $Control.TargetWindowState -notin @(1,2)){return $null}
 return $plans[0]
}

function Get-FgoHandOwnerIds($Cards){
 $normal=@($Cards | Where-Object kind -CEQ 'normal')
 if($normal.Count -ne 5){throw 'Hand branch requires exactly five normal cards'}
 return ,@($normal | ForEach-Object { "$($_.OwnerUniqueId):$($_.ServantId)" } | Sort-Object)
}

function Resolve-FgoHandBranch($Settings,$Party,$Cards){
 $branch=$Settings.handBranch
 $owners=Get-FgoHandOwnerIds $Cards
 $front=@($Party.members | Where-Object position -CIn @('left','center','right'))
 $frontIds=@($front | ForEach-Object { "$($_.uniqueId):$($_.servantId)" })
 if(@($owners | Where-Object {$_ -cnotin $frontIds}).Count){throw 'Hand branch contains an unverified frontline owner'}
 $actor=@($front | Where-Object position -CEQ $branch.position)
 if($actor.Count -ne 1){throw 'Hand branch attacker is missing or ambiguous'}
 $masterS2=$null
 for($i=0;$i -lt $branch.masterSkillIds.Count;$i++){
  $master=@($Party.masterSkills | Where-Object number -EQ ($i+1))
  if($master.Count -ne 1 -or $master[0].skillId -ne $branch.masterSkillIds[$i]){throw 'Hand branch requires the configured Mystic Code'}
  if($i -eq 1){$masterS2=$master[0]}
 }
 $actorKey="$($actor[0].uniqueId):$($actor[0].servantId)"
 $count=@($owners | Where-Object {$_ -ceq $actorKey}).Count
 $main=$count -ge $branch.minimum
 $selected=if($main){$Settings}else{$branch}
 $busterFirst=$branch.busterOnUnavailableMasterSkill -and $Party.turn -eq 2 -and -not $main -and
  (-not $masterS2.canExecute -or $masterS2.cooldown -gt 0 -or $masterS2.sealedTurns -gt 0)
 $steps=@()
 if(-not $busterFirst){$steps=Get-FgoTurnSkillBindings $selected.steps $Party}
 return @{main=$main;count=$count;owners=$owners;settings=$selected;steps=$steps;busterFirst=$busterFirst}
}
