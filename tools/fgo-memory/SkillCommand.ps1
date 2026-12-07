function Get-FgoSkillCommand {
 param($Battle,[ValidateSet('left','center','right','master')][string]$Position,[ValidateRange(1,3)][int]$Skill,[int]$ExpectedSkillId=0,[string]$Target='')
 if($Battle.status -ne 'auto-discovered' -or $Battle.battlePhase -ne 'Faze_Tactical'){throw 'Battle is not at the tactical phase'}
 $actor=@(if($Position -eq 'master'){@([pscustomobject]@{hp=1;uniqueId=0;servantId=0;skills=$Battle.masterSkills})}else{@($Battle.members|Where-Object position -eq $Position)})
 if($actor.Count -ne 1 -or $actor[0].hp -le 0){throw 'No living actor at the requested position'}
 $selected=@($actor[0].skills|Where-Object number -eq $Skill)
 if($selected.Count -ne 1){throw 'Skill slot is missing or ambiguous'}
 $selected=$selected[0]
 if(-not $selected.canExecute -or $selected.cooldown -ne 0 -or $selected.sealedTurns -ne 0){throw 'Skill is unavailable, sealed or on cooldown'}
 if($ExpectedSkillId -and $ExpectedSkillId -ne $selected.skillId){throw 'Skill ID changed'}
 $targetActor=$null;$dataAddress=$null
 if($Target){
  if($Target -notin @('left','center','right')){throw 'Automatic targets require one frontline ally'}
  $found=@($Battle.members|Where-Object position -eq $Target);if($found.Count -ne 1 -or $found[0].hp -le 0){throw 'Requested target is missing, ambiguous or dead'};$targetActor=$found[0]
  $owners=@($Battle.environments|Where-Object {$_.Address -eq $Battle.environment -and $_.Status -eq 'live'})
  if($owners.Count -ne 1 -or -not $owners[0].DataAddress){throw 'Target command needs a unique live battle data address'};$dataAddress=$owners[0].DataAddress
 }
 $columns=@{left=@(80,175,267);center=@(395,489,583);right=@(707,802,895);master=@(902,991,1080)}
 @{position=$Position;number=$Skill;skillId=$selected.skillId;uniqueId=$actor[0].uniqueId;servantId=$actor[0].servantId;x=$columns[$Position][$Skill-1];y=$(if($Position -eq 'master'){312}else{581});environment=$Battle.environment;dataAddress=$dataAddress;turn=$Battle.turn;wave=$Battle.wave;guestPid=$Battle.guestPid;target=$Target;targetUniqueId=$targetActor.uniqueId;targetServantId=$targetActor.servantId}
}
function Get-FgoSkillTargetCommand {
 param($State,$Command)
 if(-not $Command.target){throw 'Explicit target required'}
 $targetPhases=if($Command.position -eq 'master'){@('UseSkill','UseSkill 2')}else{@('useSkill 2')}
 if($State.status -ne 'matched' -or $State.windowState -ne 3 -or $State.isSelected -or $State.battlePhase -ne 'Faze_Tactical' -or $State.playerPhase -cnotin $targetPhases -or $State.cooldown -ne 0){throw 'Target dialog is not ready'}
 if($State.environment -ne $Command.environment -or $State.dataAddress -ne $Command.dataAddress -or $State.guestPid -ne $Command.guestPid -or $State.turn -ne $Command.turn -or $State.wave -ne $Command.wave){throw 'Target dialog battle changed'}
 if($State.sourcePosition -ne $Command.position -or $State.sourceUniqueId -ne $Command.uniqueId -or $State.sourceServantId -ne $Command.servantId -or $State.skillId -ne $Command.skillId -or $State.skillNumber -ne $Command.number){throw 'Pending skill differs from requested skill'}
 if(@($State.selectedTargetIds).Count -ne 1 -or $State.selectedTargetIds[0] -ne -1){throw 'Target already selected or unsupported selection count'}
 $choices=@($State.targets)
 if($choices.Count -ne 3 -or @($choices.dialogIndex|Sort-Object -Unique).Count -ne 3 -or @($choices.uniqueId|Sort-Object -Unique).Count -ne 3 -or @($choices|Where-Object {$_.dialogIndex -notin @(0,1,2)}).Count){throw 'Unsupported target layout'}
 $target=@($choices|Where-Object {$_.position -eq $Command.target -and $_.uniqueId -eq $Command.targetUniqueId -and $_.servantId -eq $Command.targetServantId})
 if($target.Count -ne 1 -or $target[0].hp -le 0){throw 'Requested target identity is unavailable'}
 @{target=$Command.target;targetUniqueId=$Command.targetUniqueId;targetServantId=$Command.targetServantId;dialogIndex=$target[0].dialogIndex;x=@(320,640,960)[$target[0].dialogIndex];y=400;environment=$State.environment;dataAddress=$State.dataAddress;guestPid=$State.guestPid;turn=$State.turn;wave=$State.wave;useObjectAddress=$State.useObjectAddress;windowAddress=$State.windowAddress;sourceUniqueId=$State.sourceUniqueId;sourceServantId=$State.sourceServantId;skillId=$State.skillId;skillNumber=$State.skillNumber}
}
function Test-FgoSkillTargetReceipt {
 param($State,$Plan)
 if($State.status -notin @('matched','not-open') -or -not $State.isSelected -or $State.cooldown -le 0 -or -not $State.executionMatchesPending -or -not $State.executionObjectAddress){return $false}
 foreach($key in @('environment','dataAddress','guestPid','turn','wave','useObjectAddress','windowAddress','sourceUniqueId','sourceServantId','skillId','skillNumber')){if($null -eq $State.$key -or $State.$key -ne $Plan.$key){return $false}}
 return (@($State.executedTargetIds).Count -eq 1 -and $State.executedTargetIds[0] -eq $Plan.targetUniqueId)
}
function Test-FgoSkillUseSuccess {
 param($State,$Command)
 if($null -eq $State -or $State.number -ne $Command.number -or $State.cooldown -le 0){return $false}
 if($State.skillId -eq $Command.skillId){return $true}
 # Observed current-build transformation, not a general acceptance of changed IDs.
 return ($Command.servantId -eq 304800 -and $Command.number -eq 3 -and $Command.skillId -eq 888550 -and $State.skillId -eq 888575)
}


