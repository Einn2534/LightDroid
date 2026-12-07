# A separate two-servant combat policy. All ordinary battle settings stay intact.
function Get-FgoTenthIoriBattleSettings($Settings,$Expected,$Quest){
 if(-not (Test-FgoTenthIoriScope $Expected $Quest)){return $Settings}
 if($Settings.waves -or @($Settings.skillSteps).Count -gt 0){throw 'Tenth Iori combat policy cannot override explicit skill or wave instructions'}
 $copy=$Settings.Clone();$copy.autoChargeAndBuffSkills=$false;return $copy
}
function Assert-FgoTenthIoriSkillPending($State,$Expected){
 $p=$State.pending;$i=$p.data
 if(-not (Test-FgoTenthIoriScope $Expected $State.activeQuest) -or $State.activeQuestKind -cne 'main' -or $p.action -cne 'battle-input-attempt' -or $i.action -cne 'CS3-L' -or $i.questId -ne 94162310 -or $i.phase -ne 4 -or $i.turn -ne 1 -or $i.wave -ne 0 -or $i.x -ne 583 -or $i.y -ne 581 -or $i.environment -notmatch '^0x[0-9A-F]+$'){throw 'No matching tenth Iori cancelled skill input'}
 Assert-FgoTenthIoriBaseline $State.before
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $null -ne $State[$key]){throw 'Another action prevents tenth Iori skill reconciliation'}}
}
function Read-FgoTenthIoriSkillOrigin($Repo,[string]$Run,$State,$Flow){
 $runs=[IO.Path]::GetFullPath((Join-Path $Repo 'artifacts/runtime/fgo-event-main/runs'))+[IO.Path]::DirectorySeparatorChar;$path=[IO.Path]::GetFullPath($Run)
 if(-not $path.StartsWith($runs,[StringComparison]::OrdinalIgnoreCase) -or (Split-Path $path -Leaf) -notmatch '^[a-f0-9]{32}$'){throw 'Tenth Iori skill evidence is outside its event run'}
 $rows=@(Get-Content -LiteralPath (Join-Path $path 'events.jsonl')|ForEach-Object {$_|ConvertFrom-Json -AsHashtable});$intent=$State.pending.data
 $sent=@($rows|Where-Object {$_.action -ceq 'battle-input-attempt' -and $_.data.action -ceq 'CS3-L'})
 if($sent.Count -ne 1){throw 'Tenth Iori skill has no unique original input'}
 foreach($key in @('questId','environment','phase','x','y','wave','action','turn')){if($sent[0].data.$key -cne $intent.$key){throw 'Tenth Iori original input differs from saved pending'}}
 $plans=@($rows|Where-Object {$_.action -ceq 'automatic-skill-plan' -and [DateTimeOffset]$_.at -lt [DateTimeOffset]$sent[0].at});$verified=@($rows|Where-Object {$_.action -ceq 'event-battle-verified' -and [DateTimeOffset]$_.at -lt [DateTimeOffset]$sent[0].at});$auto=@($rows|Where-Object action -ceq 'tenth-iori-auto-input-attempt')
 if($plans.Count -ne 1 -or $verified.Count -ne 1 -or $auto.Count -ne 1){throw 'Tenth Iori skill has no unique saved plan, battle and session'}
 $plan=$plans[0].data;$v=$verified[0].data
 if($plan.token -cne 'CS3-L' -or $plan.skillId -ne 2317451 -or $plan.uniqueId -ne 2 -or $plan.position -cne 'center' -or $plan.number -ne 3 -or $plan.target -cne 'left' -or $plan.useKey -cne '1/0/2/3' -or $v.questId -ne 94162310 -or $v.phase -ne 4 -or $v.environment -cne $intent.environment -or $v.owner -ne $State.before.Owner -or $v.proof -cne 'same-live-owned-battle-quest-and-phase-twice' -or $v.inputSent -ne 0){throw 'Tenth Iori saved skill plan or battle differs'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$auto[0].data.target.$key -cne [string]$Flow.target.$key){throw 'Tenth Iori cancelled skill belongs to another session'}}
 return @{run=(Split-Path $path -Leaf);battle=$v;plan=$plan;target=$auto[0].data.target}
}
function Set-FgoTenthIoriSkillOrigin($Repo,$Expected,$State,[string]$Run){
 Assert-FgoTenthIoriSkillPending $State $Expected
 $source=if($State.pending.data.originRun){[string]$State.pending.data.originRun}else{$Run}
 $runs=[IO.Path]::GetFullPath((Join-Path $Repo 'artifacts/runtime/fgo-event-main/runs'))+[IO.Path]::DirectorySeparatorChar;$path=[IO.Path]::GetFullPath($source)
 if(-not $path.StartsWith($runs,[StringComparison]::OrdinalIgnoreCase) -or (Split-Path $path -Leaf) -notmatch '^[a-f0-9]{32}$'){throw 'Tenth Iori original skill run is invalid'}
 $State.pending.data.originRun=$path
}
function Confirm-FgoTenthIoriCancelledSkill($Flow,$Expected,$State,$Origin,$Battle,[scriptblock]$CheckLimit={}){
 Assert-FgoTenthIoriSkillPending $State $Expected;$held=$State.pending;$last=$null;$env=[Convert]::ToUInt64($held.data.environment.Substring(2),16)
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Origin.target.$key -cne [string]$Flow.target.$key -or [string]$Battle.target.$key -cne [string]$Flow.target.$key){throw 'Tenth Iori reconciliation process changed'}}
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9206,80632)) $Expected
  $identity=$Flow.reader.ReadEventBattleIdentity([ulong[]]@($env))
  if($identity.QuestId -ne 94162310 -or $identity.Phase -ne 4 -or $identity.Root -ne $Origin.battle.root -or $identity.Setup -ne $Origin.battle.data -or $Origin.battle.owner -ne $State.before.Owner){throw 'Tenth Iori cancelled skill belongs to another battle'}
  $native=$Battle.session.Reader.ReadTenthIoriCancelledSkill($env)
  if(-not $native.ClosedUncommitted -or $native.Environment -cne $held.data.environment -or [Convert]::ToUInt64($native.DataAddress.Substring(2),16) -ne $identity.Setup){throw 'Tenth Iori closed skill has another source'}
  $progress=$Flow.reader.ReadEventProgress(94162310)
  if($progress.QuestId -ne 94162310 -or $progress.Owner -ne $State.before.Owner -or -not $progress.Entity -or $progress.Phase -ne 3 -or $progress.ClearCount -ne 0 -or $progress.ChallengeCount -ne 4 -or $progress.Status -ne 16){throw 'Tenth Iori battle progressed before closed skill reconciliation'}
  $inventory=$Flow.reader.ReadSilverApInventory();if($inventory.Owner -ne $State.before.Owner){throw 'Tenth Iori cancelled skill inventory owner changed'}
  $ui=$Flow.reader.Read()
  if($ui.Scene -cne 'BattleRootComponent' -or $ui.SceneChanging -or $ui.SceneRoot -ne $identity.Root -or @($ui.Widgets|Where-Object {$_.CenterVisible -and $_.PanelDepth -gt 5}).Count){throw 'Tenth Iori closed skill battle is covered'}
  $signature=@{native=$native;progress=$progress;inventory=$inventory}|ConvertTo-Json -Depth 6 -Compress
  if($last -and $last -cne $signature){throw 'Tenth Iori closed skill changed during confirmation'};$last=$signature
  if($pass -eq 0){Start-Sleep -Milliseconds 250}
 }
 return @{kind='tenth-iori-cancelled-skill';questId=94162310;phase=4;action='CS3-L';origin=$Origin;identity=$identity;native=$native;progress=$progress;inventory=$inventory;proof='same-owned-tenth-Iori-closed-uncommitted-skill-and-progress-twice';inputSent=0}
}
function Assert-FgoTenthIoriCancelledProof($State,$Expected,$Proof){
 Assert-FgoTenthIoriSkillPending $State $Expected;$n=$Proof.native;$v=$Proof.origin.battle
 if($Proof.kind -cne 'tenth-iori-cancelled-skill' -or $Proof.questId -ne 94162310 -or $Proof.phase -ne 4 -or $Proof.action -cne 'CS3-L' -or $Proof.inputSent -ne 0 -or $Proof.proof -cne 'same-owned-tenth-Iori-closed-uncommitted-skill-and-progress-twice' -or -not $n.ClosedUncommitted -or $n.Environment -cne $State.pending.data.environment -or $n.SkillId -ne 2317451 -or $n.SourceUniqueId -ne 2 -or $n.SourceServantId -ne 505400 -or $n.Cooldown -ne 0 -or $n.WindowState -ne 1 -or $n.Turn -ne 1 -or $n.Wave -ne 0 -or $Proof.identity.Root -ne $v.root -or $Proof.identity.Setup -ne $v.data -or $v.owner -ne $State.before.Owner -or $Proof.progress.Owner -ne $State.before.Owner){throw 'Invalid tenth Iori cancelled skill proof'}
 if($n.Status -cne 'not-open' -or $n.BattlePhase -cne 'Faze_Tactical' -or $n.PlayerPhase -cne 'Wait_Select' -or -not $n.IsSelected -or $n.SourcePosition -cne 'center' -or $n.SkillNumber -ne 3 -or @($n.SelectedTargetIds).Count -ne 1 -or $n.SelectedTargetIds[0] -ne -1 -or $n.ExecutionMatchesPending -or $n.ExecutionObjectAddress -or @($n.ExecutedTargetIds).Count -ne 0 -or @($n.Targets).Count -ne 0 -or -not $n.UseObjectAddress -or -not $n.WindowAddress -or $Proof.identity.QuestId -ne 94162310 -or $Proof.identity.Phase -ne 4 -or -not $Proof.identity.Root -or -not $Proof.identity.Setup -or [Convert]::ToUInt64($n.DataAddress.Substring(2),16) -ne $Proof.identity.Setup -or $v.environment -cne $n.Environment -or $Proof.progress.QuestId -ne 94162310 -or $Proof.progress.Phase -ne 3 -or $Proof.progress.ClearCount -ne 0 -or $Proof.progress.ChallengeCount -ne 4 -or $Proof.progress.Status -ne 16 -or -not $Proof.progress.Entity -or $Proof.inventory.Owner -ne $State.before.Owner){throw 'Incomplete tenth Iori cancelled skill proof'}
}
