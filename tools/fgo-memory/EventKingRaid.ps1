function Initialize-FgoKingRaidSettings($Settings){
 if(-not $Settings.Contains('raidTarget')){return}
 if($Settings.raidTarget -cne 'kinmega-nebaneba' -or $Settings.navigationType -cne 'list' -or $Settings.pointMapNavigation -or $Settings.expectedEvent.warId -ne 9208 -or $Settings.expectedEvent.eventId -ne 80639 -or $Settings.expectedQuest.questId -ne 94164234 -or $Settings.expectedQuest.phase -ne 0 -or -not $Settings.partyRouting -or $Settings.partyRouting.normal.partyNumber -ne 4 -or $Settings.supportServantId -ne 700600 -or $Settings.supportLevel -ne 120 -or $Settings.clearUnclearedQuestsWhilePointLocked -or $Settings.farmBestPointEfficiencyWhilePointLocked -or $Settings.farmBottomQuestWhilePointLocked -or $Settings.raidBattleProcedureReady -isnot [bool]){throw 'Unsupported or mixed king-raid policy'}
 if($Settings.raidBattleProcedureReady -and (-not $Settings.waves -or $Settings.waves.Count -ne 1 -or $Settings.expectedActors.Count -ne 3)){throw 'King raid party4 needs a validated one-wave procedure'}
 if($Settings.waves){
  if($Settings.waves.Count -ne 1 -or $Settings.expectedActors.Count -ne 3 -or $Settings.expectedActors.left -ne 202400 -or $Settings.expectedActors.center -ne 2800100 -or $Settings.expectedActors.right -ne 700600 -or
   $Settings.waves[0].wave -ne 1 -or ($Settings.waves[0].skills -join ',') -cnotin @('LS1,CS1,CS3-R,RS1,RS2','LS1,CS1,CS3-R,RS1,RS2,MS2') -or
   ($Settings.waves[0].cards -join ',') -cnotin @('RNP,RBuster,RBuster','RNP,AnyBuster,AnyBuster','RNP,AnyNormal,AnyNormal') -or
   $Settings.autoChargeAndBuffSkills -or $Settings.openingSkills.Count -or $Settings.partyRouting.normal.openingSkills.Count -or $Settings.repeatCards){throw 'King raid procedure differs from the requested Nobunaga/Oberon/Kintoki NPBB plan'}
 }
}
function Test-FgoKingRaidQuest($Quest){
 return $Quest.QuestId -eq 94164234 -and $Quest.WarId -eq 9208 -and $Quest.Name -ceq 'キンメガスラノッブ ぷにぷに戦〔ねばねば級〕' -and $Quest.Phase -in @(0,1) -and $Quest.PhaseCount -eq 1 -and $Quest.Type -eq 5 -and $Quest.AfterClear -eq 3 -and $Quest.TouchType -eq 1 -and $Quest.DisplayType -eq 1 -and $Quest.Flags -eq 33554444 -and $Quest.Cost -eq 40 -and $Quest.ConsumeType -eq 1
}
function Get-FgoKingRaidResumeSteps($Settings,$Wave,$Resume,$Control,$Battle,$Quest,$ProcessIdentity,$Progress){
 if($Settings.raidTarget -cne 'kinmega-nebaneba' -or -not $Resume -or $Resume.proof -cne 'same-owned-king-hand-and-five-confirmed-skills-twice' -or
  $Resume.processIdentity -cne $ProcessIdentity -or $Resume.environment -cne $Control.Environment -or $Resume.dataAddress -cne $Control.DataAddress -or
  $Resume.questId -ne $Quest.QuestId -or $Quest.QuestId -ne 94164234 -or $Resume.phase -ne ($Quest.Phase+1) -or $Resume.turn -ne $Control.Turn -or $Resume.wave -ne $Control.Wave -or
  $Control.Turn -ne 1 -or $Control.Wave -ne 0 -or ($Resume.usedSkills -join ',') -cne 'LS1,CS1,CS3-R,RS1,RS2' -or
  ($Wave.steps.token -join ',') -cne 'LS1,CS1,CS3-R,RS1,RS2,MS2' -or $Control.BattlePhase -cnotin @('Faze_Tactical','Tactical_Command')){throw 'King raid resume proof does not match this battle'}
 foreach($k in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Resume.progress[$k] -ne $Progress.$k){throw 'King raid resume progress changed'}}
 if(@($Resume.members).Count -ne 3){throw 'King raid resume members are incomplete'}
 foreach($old in $Resume.members){$actor=@($Battle.members|Where-Object position -ceq $old.position);if($actor.Count -ne 1 -or $actor[0].uniqueId -ne $old.uniqueId -or $actor[0].servantId -ne $old.servantId -or $actor[0].hp -le 0){throw 'King raid resume actor changed'}}
 foreach($step in $Wave.steps[0..4]){
  $actor=@($Battle.members|Where-Object position -ceq $step.position);$skill=@($actor.skills|Where-Object number -eq $step.number)
  $old=@($Resume.members|Where-Object position -ceq $step.position);$oldSkill=@($old.skills|Where-Object Number -eq $step.number)
  if($skill.Count -ne 1 -or $oldSkill.Count -ne 1 -or $skill[0].skillId -ne $oldSkill[0].SkillId -or $skill[0].cooldown -le 0){throw "Previously used king raid skill no longer matches its receipt: $($step.token); liveCount=$($skill.Count), savedCount=$($oldSkill.Count), liveId=$($skill[0].skillId), savedId=$($oldSkill[0].SkillId), cooldown=$($skill[0].cooldown)"}
 }
 $master=@($Battle.masterSkills|Where-Object number -eq 2);if($master.Count -ne 1 -or $master[0].skillId -ne 980005 -or $master[0].cooldown -ne 0 -or -not $master[0].canExecute){throw 'Requested master skill2 is unavailable or changed'}
 return ,@($Wave.steps[5])
}
function Assert-FgoKingRaidRuntime($Flow,$Settings){
 Initialize-FgoKingRaidSettings $Settings
 if($Flow.target.versionCode -ne 505){throw 'King raid requires verified build505'}
 Assert-FgoFlowReadTarget $Flow
 Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9208,80639)) $Settings.expectedEvent
}
function Read-FgoKingRaidStatus($Flow,$Settings,[scriptblock]$CheckLimit={}){
 & $CheckLimit;Assert-FgoKingRaidRuntime $Flow $Settings
 $status=Read-FgoPointMapObservation {$Flow.reader.ReadKingRaidStatus505()} $CheckLimit
 $now=[DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
 if($now -lt $status.StartedAt -or $now -gt $status.EndedAt){throw 'The requested king raid is outside its opening period'}
 if($status.Remaining -le 0 -or $status.DefeatedAt -ne 0){throw 'The requested king raid has ended; no new sortie'}
 return $status
}
function Test-FgoKingRaidGoldBudget($Policy,$Inventory){
 if(-not $Policy){return $false}
 if($Policy.enabled -cne $true -or $Policy.epoch -cnotmatch '^[0-9a-f]{32}$' -or $Policy.owner -ne $Inventory.Owner -or
  $Policy.limit -isnot [int] -or $Policy.limit -lt 1 -or $Policy.limit -gt 100 -or $Policy.used -isnot [int] -or $Policy.used -lt 0 -or $Policy.used -gt $Policy.limit){throw 'Invalid king raid gold recovery budget'}
 return $Policy.used -lt $Policy.limit -and $Inventory.Gold -gt 0
}
function Read-FgoKingRaidTerminal($Flow,$Settings,[scriptblock]$CheckLimit={},$GoldRecoveryPolicy=$null){
 $status=Read-FgoKingRaidStatus $Flow $Settings $CheckLimit
 $terminal=Read-FgoPointMapObservation {$Flow.reader.ReadKingRaidSource505()} $CheckLimit
 if($terminal.Owner -ne $status.Owner -or -not (Test-FgoKingRaidQuest $terminal.Quest)){throw 'King raid source does not match the requested quest'}
 $observations=@()
 for($pass=0;$pass -lt 2;$pass++){
  $apObservation=Read-FgoKingRaidApObservation $Flow $terminal $CheckLimit;$inv=$apObservation.inventory;$current=$apObservation.currentAp
  if($current -ge 40){return $terminal.Terminal}
  $observations+=@{at=[DateTimeOffset]::Now.ToString('o');currentAp=$current;minimumCost=40;inventory=$inv;raid=$status;quest=$terminal.Quest}
  $status=Read-FgoKingRaidStatus $Flow $Settings $CheckLimit
 }
 Assert-FgoSilverApInventorySame $observations[0].inventory $observations[1].inventory
 if(Test-FgoKingRaidGoldBudget $GoldRecoveryPolicy $observations[-1].inventory){
  $Flow.kingRaidLowApRecoveryProof=@{proof='same-owned-live-king-raid-and-low-ap-before-budgeted-gold';observations=$observations;policy=$GoldRecoveryPolicy.Clone();inputSent=0}
  return $terminal.Terminal
 }
 $Flow.kingRaidApStopProof=@{proof='same-owned-requested-live-king-raid-and-insufficient-ap-twice';inputSent=0;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target);observations=$observations}
 throw 'AP is insufficient for the requested king raid'
}
function Get-FgoKingRaidAp($Snapshot,$Inventory){
 $rows=@($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UILabel' -and $_.CenterVisible}|ForEach-Object {([string]$_.Text -replace '\[(?:[0-9a-fA-F]{6}|[0-9a-fA-F]{8}|-)\]','')}|Where-Object {$_ -cmatch ('^\d+/'+$Inventory.MaxAp+'$')})
 if($rows.Count -eq 0){throw 'King raid AP HUD is not ready'}
 if($rows.Count -ne 1){throw 'King raid AP HUD is ambiguous'};$current=[int]$rows[0].Split('/')[0]
 if($Inventory.CarryAp -lt 0 -or ($current -gt $Inventory.MaxAp -and $current-$Inventory.MaxAp -ne $Inventory.CarryAp) -or ($current -le $Inventory.MaxAp -and $Inventory.CarryAp -ne 0)){throw 'King raid AP HUD differs from carry-over inventory'}
 return $current
}
function Read-FgoKingRaidApObservation($Flow,$Source,[scriptblock]$CheckLimit={}){
 $until=[DateTimeOffset]::UtcNow.AddSeconds(10);$last=$null;$ui=$null;$inv=$null;$attempt=0
 try{
  do{
   & $CheckLimit;$attempt++;$ui=Read-FgoEventSnapshot $Flow $CheckLimit;$inv=Read-FgoPointMapObservation {$Flow.reader.ReadSilverApInventory()} $CheckLimit
   if($ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneChanging -or $ui.SceneRoot -ne $Source.Terminal.Terminal.Root -or $inv.Owner -ne $Source.Owner){throw 'King raid AP source changed'}
   $current=$null
   try{$current=Get-FgoKingRaidAp $ui $inv}catch{if($_.Exception.GetBaseException().Message -cne 'King raid AP HUD is not ready'){throw}}
   if($null -ne $current){
    $now=@{currentAp=$current;inventory=$inv}
    if($last -and $last.currentAp -eq $current){Assert-FgoSilverApInventorySame $last.inventory $inv;return $now}
    $last=$now
   }else{$last=$null}
   if($attempt -ge 20 -or [DateTimeOffset]::UtcNow -ge $until){throw 'King raid AP HUD did not become stable before the read deadline'}
   Start-Sleep -Milliseconds 150
  }while($true)
 }catch{
  $Flow.kingRaidApReadFailure=@{at=[DateTimeOffset]::Now.ToString('o');reason=$_.Exception.GetBaseException().Message;attempts=$attempt;expectedRoot=$Source.Terminal.Terminal.Root;expectedOwner=$Source.Owner;snapshot=$ui;inventory=$inv;inputSent=0};throw
 }
}
function Assert-FgoKingRaidPreparedSupport($Flow,$Settings,$Before,$Candidate){
 if(-not $Candidate -or $Candidate.servantId -ne 700600 -or $Candidate.level -ne 120 -or $Candidate.npc -or $Candidate.identity -cnotmatch '^[0-9A-Fa-f]+:[0-9A-Fa-f]+:[0-9A-Fa-f]+:[0-9A-Fa-f]+$'){throw 'King raid has no verified selected Kintoki120 support'}
 $ids=$Candidate.identity.Split(':');$follower=[Convert]::ToUInt64($ids[1],16);$leader=[Convert]::ToUInt64($ids[2],16);$user=[Convert]::ToUInt64($ids[3],16)
 $proof=Read-FgoPointMapObservation {$Flow.reader.ReadKingRaidPreparedSupport505($follower,$leader,$user,[string]$Candidate.source,[int]$Candidate.supportDeckId)} {}
 if($proof.Party.Owner -ne $Before.Owner -or $proof.Party.QuestId -ne 94164234 -or $proof.Party.Phase -ne 1){throw 'Prepared king raid party owner changed'}
 if($Settings.expectedActors){
  $positions=@('left','center','right');foreach($m in @($proof.Party.Members|Where-Object Position -lt 3)){$id=if($m.Follower){$proof.ServantId}else{$m.ServantId};if($id -ne $Settings.expectedActors[$positions[$m.Position]]){throw 'Prepared party4 frontline differs from the battle procedure'}}
 }
 return $proof
}
