# A saved repeat-quest tap can have opened AP recovery without starting a
# challenge. Replan only from an idle owned map with unchanged counters.
function Assert-FgoPointFarmLoginReturn($State,$Settings,$Proof,$Target){
 $q=$State.activeQuest;$b=$State.before;$r=$State.partyRouteReceipt
 if(-not $Settings.pointMapNavigation -or $Settings.expectedEvent.eventId -ne 80639 -or $Settings.expectedEvent.warId -ne 9208 -or $State.warId -ne 9208 -or $State.activeQuestKind -cne 'point-farm' -or $q.QuestId -ne 94164105 -or $q.WarId -ne 9208 -or $q.Type -ne 5 -or $q.AfterClear -ne 3 -or $q.Phase -ne 0 -or $q.PhaseCount -ne 1 -or $q.Cost -ne 40 -or $q.ConsumeType -ne 1 -or $q.Name -cne '【GUNMA巡り】運動会の組分け会議' -or $q.Flags -ne 549755813888 -or $State.battleCompleted -or $State.battleEnded -or $State.pending -or -not $State.pointFarmContext){throw 'Unsupported point-farm login return'}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $State[$key]){throw 'Unresolved input prevents login-return reconciliation'}}
 if($Target.versionCode -ne 505 -or -not $b.Owner -or $b.Phase -ne 1 -or $b.ClearCount -lt 1 -or $b.ChallengeCount -lt $b.ClearCount -or $b.Status -ne 0 -or $Proof.proof -cne 'same-owned-idle-map-and-unstarted-routed-repeat-twice' -or $Proof.inputSent -ne 0 -or $Proof.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Target) -or -not $Proof.root -or -not $Proof.map -or -not $Proof.listRoot){throw 'Invalid point-farm login-return proof'}
 if(-not $r -or $r.questId -ne $q.QuestId -or $r.phase -ne 1 -or $r.owner -ne $b.Owner -or $r.partyNumber -ne 2 -or $r.restricted -or $r.proof -cne 'same-owned-selected-party-and-unchanged-quest-resources-twice' -or $r.processIdentity -cne $Proof.processIdentity){throw 'Login return lacks the matching routed sortie receipt'}
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Proof.progress.$key -ne $b.$key -or $r.before.$key -ne $b.$key -or $q.RepeatProgress.$key -ne $b.$key){throw 'Point-farm challenge may have started during login return'}}
 foreach($key in @('QuestId','WarId','Name','PhaseCount','Type','AfterClear','ConsumeType','Cost','Flags','TouchType','DisplayType')){if($Proof.quest.$key -cne $q.$key){throw 'Point-farm login-return quest changed'}}
 if($Proof.quest.Phase -notin @(0,1)){throw 'Point-farm login-return phase changed'}
 Assert-FgoSilverApInventorySame $r.inventory $Proof.inventory
}
function Confirm-FgoPointFarmLoginReturn($Flow,$Settings,$State,[ulong]$ScriptClass,[scriptblock]$CheckLimit={}){
 $last=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoPointMapRuntime $Flow $Settings
  $gate=Assert-FgoPointFarmContext $Flow $Settings $State.pointFarmContext;$map=Read-FgoPointMap $Flow $Settings $CheckLimit
  if(-not $map.InputEnabled -or $map.ListInputEnabled -or $map.Root -ne $gate.Root -or $map.Map -ne $gate.Map -or $map.ListRoot -ne $gate.ListRoot){throw 'Login return has no owned idle point map'}
  $rows=@($map.Spots|ForEach-Object {$_.Quests}|Where-Object QuestId -eq $State.activeQuest.QuestId)
  if($rows.Count -ne 1){throw 'Login-return quest is ambiguous'}
  $ui=Read-FgoEventSnapshot $Flow $CheckLimit;$story=Read-FgoEventStory $Flow $ScriptClass $CheckLimit
  if($ui.Status -cne 'matched' -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneChanging -or $ui.SceneRoot -ne $map.Root -or $story.Active -or -not $story.Manager -or $story.SceneRoot -ne $map.Root -or (Test-FgoEventRecoveryDecision $ui) -or @($ui.Widgets|Where-Object {$_.CenterVisible -and $_.PanelDepth -gt 32}).Count){throw 'Login-return map is covered or story is active'}
  $p=$Flow.reader.ReadEventProgress([int]$State.activeQuest.QuestId)
  $proof=@{proof='same-owned-idle-map-and-unstarted-routed-repeat-twice';inputSent=0;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target);root=$map.Root;map=$map.Map;listRoot=$map.ListRoot;quest=$rows[0];progress=$p;inventory=$Flow.reader.ReadSilverApInventory()}
  Assert-FgoPointFarmLoginReturn $State $Settings $proof $Flow.target
  $id=@($proof.root,$proof.map,$proof.listRoot,$p.Entity,$story.Manager,$rows[0].Row.Info,$rows[0].Row.Entity)|ConvertTo-Json -Compress
  if($last -and $last -cne $id){throw 'Login-return native owner changed between observations'};$last=$id
 }
 return $proof
}
function Assert-FgoPointFarmUnstartedState($State,$Settings){
 $q=$State.activeQuest;$b=$State.before
 if(-not $Settings.pointMapNavigation -or $Settings.expectedEvent.eventId -ne 80639 -or $Settings.expectedEvent.warId -ne 9208 -or $State.warId -ne 9208 -or $State.activeQuestKind -cne 'point-farm' -or $q.QuestId -ne 94164104 -or $q.WarId -ne 9208 -or $q.Type -ne 5 -or $q.AfterClear -ne 3 -or $q.Phase -ne 0 -or $q.PhaseCount -ne 1 -or $q.Cost -ne 40 -or $q.ConsumeType -ne 1 -or $q.TouchType -ne 1 -or $q.DisplayType -ne 1 -or ($q.Flags -band 16396) -ne 0 -or $State.battleCompleted -or $State.battleEnded -or $State.pending.action -cne 'input-attempt' -or $State.pending.data.kind -cne 'quest' -or $State.pending.data.questId -ne $q.QuestId -or $State.pending.data.phase -ne 1 -or -not $State.pointFarmContext){throw 'No supported unstarted point-farm selection'}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $null -ne $State[$key]){throw 'Another pending action prevents point-farm replanning'}}
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($q.RepeatProgress.$key -ne $b.$key){throw 'Saved point-farm baseline changed'}}
 if(-not $b.Owner -or $b.QuestId -ne $q.QuestId -or $b.Phase -ne 1 -or $b.ClearCount -lt 1 -or $b.ChallengeCount -lt $b.ClearCount -or $b.Status -ne 0){throw 'Invalid unstarted point-farm progress'}
}
function Assert-FgoPointFarmUnstartedProof($State,$Settings,$Proof,$Target){
 Assert-FgoPointFarmUnstartedState $State $Settings
 if($Target.versionCode -ne 505 -or $Proof.proof -cne 'owned-idle-point-map-unchanged-repeat-progress-twice' -or $Proof.inputSent -ne 0 -or $Proof.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Target) -or -not $Proof.root -or -not $Proof.map -or -not $Proof.listRoot){throw 'Invalid point-farm unstarted proof'}
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($Proof.progress.$key -ne $State.before.$key){throw 'Point-farm challenge may have started'}}
 foreach($key in @('QuestId','WarId','Name','PhaseCount','Type','AfterClear','ConsumeType','Cost','Flags','TouchType','DisplayType')){if($Proof.quest.$key -cne $State.activeQuest.$key){throw 'Unstarted point-farm source changed'}}
 if($Proof.quest.Phase -notin @(0,1) -or $Proof.quest.Row.Info -ne $State.activeQuest.Row.Info -or $Proof.quest.Row.Entity -ne $State.activeQuest.Row.Entity){throw 'Unstarted point-farm native source changed'}
}
function Confirm-FgoPointFarmUnstartedQuest($Flow,$Settings,$State,[ulong]$ScriptClass,[scriptblock]$CheckLimit={}){
 Assert-FgoPointFarmUnstartedState $State $Settings;$last=$null;$inventory=$Flow.reader.ReadSilverApInventory()
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoPointMapRuntime $Flow $Settings
  $gate=Assert-FgoPointFarmContext $Flow $Settings $State.pointFarmContext
  $map=Read-FgoPointMap $Flow $Settings $CheckLimit
  if(-not $map.InputEnabled -or $map.ListInputEnabled -or $map.Root -ne $gate.Root -or $map.ListRoot -ne $gate.ListRoot -or $map.Map -ne $gate.Map){throw 'Unstarted point farming has no ready owned map'}
  $rows=@($map.Spots|ForEach-Object {$_.Quests}|Where-Object QuestId -EQ $State.activeQuest.QuestId)
  if($rows.Count -ne 1){throw 'Unstarted point-farm quest is ambiguous'}
  $screen=Read-FgoEventSnapshot $Flow $CheckLimit;$story=Read-FgoEventStory $Flow $ScriptClass $CheckLimit
  if($screen.Status -cne 'matched' -or $screen.Scene -cne 'TerminalSceneComponent' -or $screen.SceneState -cne 'Idle' -or $screen.SceneChanging -or $screen.SceneRoot -ne $map.Root -or $story.Active -or -not $story.Manager -or $story.SceneRoot -ne $map.Root -or (Test-FgoEventRecoveryDecision $screen) -or @($screen.Widgets|Where-Object {$_.CenterVisible -and $_.PanelDepth -gt 32}).Count){throw 'Point-farm map is covered or a story is active'}
  $progress=$Flow.reader.ReadEventProgress([int]$State.activeQuest.QuestId)
  Assert-FgoSilverApInventorySame $inventory ($Flow.reader.ReadSilverApInventory())
  $proof=@{proof='owned-idle-point-map-unchanged-repeat-progress-twice';inputSent=0;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target);root=$map.Root;map=$map.Map;listRoot=$map.ListRoot;quest=$rows[0];progress=$progress}
  Assert-FgoPointFarmUnstartedProof $State $Settings $proof $Flow.target
  if($last -and ($last.root -ne $proof.root -or $last.map -ne $proof.map -or $last.listRoot -ne $proof.listRoot -or $last.progress.Entity -ne $progress.Entity -or $last.manager -ne $story.Manager)){throw 'Point-farm unstarted source changed between observations'}
  $last=@{root=$proof.root;map=$proof.map;listRoot=$proof.listRoot;progress=$progress;manager=$story.Manager}
  if($pass -eq 0){Start-Sleep -Milliseconds 250}
 }
 return $proof
}
