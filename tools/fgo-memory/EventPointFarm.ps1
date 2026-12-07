function Read-FgoPointFarmProgress($Flow,[int]$QuestId){
 return Read-FgoPointMapObservation {$Flow.reader.ReadEventProgress($QuestId)} {}
}
function Assert-FgoPointNinthAvailableAp($Flow,$Settings,$Context,$Source){
 if($Context.gate.QuestId -ne 94164009){return}
 $observations=@();$previous=$null
 for($pass=0;$pass -lt 2;$pass++){
  $sourceNow=if($pass -eq 0){$Source}else{Assert-FgoPointFarmContext $Flow $Settings $Context}
  $rows=@($sourceNow.Candidates|ForEach-Object {$_.Quest}|Sort-Object QuestId)
  if(-not $rows.Count -or @($rows|Where-Object {$_.ConsumeType -ne 1 -or $_.Cost -le 0}).Count){return}
  $identity=@($rows|Select-Object QuestId,Name,Cost,ConsumeType)|ConvertTo-Json -Compress
  if($previous -and $identity -cne $previous){throw 'Point AP candidates changed'};$previous=$identity
  $minimum=[int](($rows|Measure-Object Cost -Minimum).Minimum);$ui=Read-FgoEventSnapshot $Flow {};$inv=$Flow.reader.ReadSilverApInventory()
  if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $sourceNow.Root -or $inv.Owner -ne $Context.owner){throw 'Point AP source changed'}
  $ap=@($ui.Widgets|Where-Object {$_.CenterVisible -and $_.Type -ceq 'UILabel' -and $_.Text -match ('^\d+/'+$inv.MaxAp+'$')}|Select-Object -ExpandProperty Text)
  if($ap.Count -ne 1){throw 'Point AP HUD is ambiguous'};$current=[int]$ap[0].Split('/')[0]
  if($current -ge $minimum){return}
  $observations+=@{at=[DateTimeOffset]::Now.ToString('o');currentAp=$current;minimumCost=$minimum;root=$ui.SceneRoot;gate=$sourceNow.Quest;gateProgress=$sourceNow.Progress;candidates=$rows;inventory=$inv}
  if($pass -eq 0){Start-Sleep -Milliseconds 300}
 }
 Assert-FgoSilverApInventorySame $observations[0].inventory $observations[1].inventory
 $Flow.pointApStopProof=@{proof='same-owned-locked-ninth-main-and-no-affordable-free-quest-twice';inputSent=0;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target);observations=$observations}
 throw 'AP is insufficient for every unlocked point-event quest'
}
function Assert-FgoPointFarmContextShape($Context){
 if($Context.gate.QuestId -eq 94164009){
  if($Context.kind -cne 'point-farm-context' -or -not $Context.owner -or $Context.gate.WarId -ne 9208 -or $Context.gate.Name -cne '' -or $Context.gate.Phase -ne 0 -or $Context.gate.PhaseCount -ne 1 -or $Context.gate.Type -ne 1 -or $Context.gate.AfterClear -ne 1 -or $Context.gate.TouchType -ne 0 -or $Context.gate.DisplayType -ne 2 -or $Context.gate.Flags -ne 2 -or $Context.gate.Cost -ne 0 -or $Context.gate.ConsumeType -ne 1 -or $Context.gate.UnlockMessage -cnotin @("GUNMA温泉ポイント140,000以上獲得`n＆11月14日18時00分以降に開放",'11月14日18時00分に開放')){throw 'Unsupported ninth-main point-farm gate context'}
  return
 }
 if($Context.kind -cne 'point-farm-context' -or -not $Context.owner -or $Context.gate.QuestId -ne 94164006 -or $Context.gate.WarId -ne 9208 -or $Context.gate.Name -cnotin @('','第６話 わけありダンジョン') -or $Context.gate.Phase -ne 0 -or $Context.gate.PhaseCount -ne 2 -or $Context.gate.Type -ne 1 -or $Context.gate.AfterClear -ne 1 -or $Context.gate.TouchType -ne 0 -or $Context.gate.DisplayType -ne 2 -or $Context.gate.Flags -ne 2 -or $Context.gate.Cost -ne 0 -or $Context.gate.ConsumeType -ne 1 -or $Context.gate.UnlockMessage -cne "GUNMA温泉ポイント75,000以上獲得`n＆11月13日18時00分以降に開放"){throw 'Unsupported point-farm gate context'}
}
function Assert-FgoPointFarmContext($Flow,$Settings,$Context){
 Assert-FgoPointMapRuntime $Flow $Settings;Assert-FgoPointFarmContextShape $Context
 if($Context.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Flow.target)){throw 'Point-farm context belongs to another process'}
 $source=Read-FgoPointMapObservation {$Flow.reader.ReadPointFarmGate505([ulong]$Context.owner)} {}
 foreach($field in @('QuestId','WarId','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Flags','ConsumeType','Cost')){if($source.Quest.$field -cne $Context.gate.$field){throw "Point-farm locked gate changed: $field"}}
 if($source.Quest.Name -cne $Context.gate.Name -and -not ($Context.gate.Name -ceq '' -and $source.Quest.Name -ceq '第６話 わけありダンジョン')){throw 'Point-farm locked gate changed: Name'}
 return $source
}
function New-FgoPointFarmContext($Flow,$Settings,$Terminal,$Selection){
 if($Selection.kind -cne 'waiting' -or -not $Selection.pointGate){throw 'Point-farm route requires a verified point gate'}
 $gate=@{};foreach($field in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Flags','ConsumeType','Cost','UnlockMessage')){$gate[$field]=$Selection.pointGate.$field}
 $before=$Flow.reader.ReadEventProgress([int]$gate.QuestId)
 $context=@{kind='point-farm-context';owner=$before.Owner;gate=$gate;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target)}
 $source=Assert-FgoPointFarmContext $Flow $Settings $context
 if($source.Root -ne $Terminal.Terminal.Root -or $source.ListRoot -ne $Terminal.Terminal.ListRoot){throw 'Point-farm condition came from another terminal'}
 return $context
}
function Assert-FgoPointFarmRetirementProof($Context,$Proof,$Target){
 Assert-FgoPointFarmContextShape $Context;$q=$Proof.source.Quest;$p=$Proof.source.Progress
 if($Proof.proof -ceq 'same-owned-ninth-main-completed-twice'){
  if($Target.versionCode -ne 506 -or $Context.gate.QuestId -ne 94164009 -or $Proof.inputSent -ne 0 -or
     -not $Context.processIdentity -or $Proof.previousProcessIdentity -cne $Context.processIdentity -or $Proof.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Target) -or
     $Proof.source.Owner -ne $Context.owner -or -not $Proof.source.Root -or $p.Owner -ne $Context.owner -or
     $p.QuestId -ne 94164009 -or -not $p.Entity -or $p.Phase -ne 1 -or $p.ClearCount -lt 1 -or
     $p.ChallengeCount -lt $p.ClearCount -or $p.Status -ne 0){throw 'Invalid completed ninth-main retirement proof'}
  return
 }
 if($Proof.proof -cne 'same-owned-sixth-main-unlocked-unstarted-twice' -or $Proof.inputSent -ne 0 -or $Target.versionCode -ne 505 -or $Proof.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Target) -or $Context.processIdentity -cne $Proof.processIdentity -or $Proof.source.Owner -ne $Context.owner -or -not $Proof.source.Root -or -not $Proof.source.ListRoot -or -not $Proof.source.Map -or -not $q.Row.Info -or -not $q.Row.Entity -or $q.Row.Button){throw 'Invalid point-farm retirement owner or proof'}
 foreach($key in @('QuestId','WarId','Phase','PhaseCount','Type','AfterClear','ConsumeType','Cost','Flags')){if($q.$key -cne $Context.gate.$key){throw 'Point-farm retirement quest changed'}}
 if($q.Name -cne '第６話 わけありダンジョン' -or $q.TouchType -ne 1 -or $q.DisplayType -ne 1 -or $p.Owner -ne $Context.owner -or $p.QuestId -ne $q.QuestId -or $p.Phase -ne 0 -or $p.ClearCount -ne 0 -or $p.ChallengeCount -ne 0 -or $p.Status -ne 0){throw 'Main is not the verified newly unlocked unstarted sixth quest'}
}
function Confirm-FgoCompletedPointNinthMain($Flow,$Settings,$Context,[scriptblock]$CheckLimit={}){
 Assert-FgoPointFarmContextShape $Context
 $previous=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit
  Assert-FgoPointMapRuntime $Flow $Settings
  $ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or -not $ui.SceneRoot){throw 'Ninth-main retirement requires an idle terminal'}
  $progress=Read-FgoEventProgress $Flow 94164009 $CheckLimit
  if($pass -eq 0 -and $progress.Owner -eq $Context.owner -and $progress.Phase -eq 0 -and $progress.ClearCount -eq 0){return $null}
  $inventory=$Flow.reader.ReadSilverApInventory()
  if($inventory.Owner -ne $Context.owner){throw 'Ninth-main retirement inventory belongs to another account'}
  $source=@{Root=$ui.SceneRoot;Owner=$inventory.Owner;Progress=$progress}
  $proof=@{proof='same-owned-ninth-main-completed-twice';inputSent=0;previousProcessIdentity=$Context.processIdentity;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target);source=$source}
  Assert-FgoPointFarmRetirementProof $Context $proof $Flow.target
  if($previous){
   if($source.Root -ne $previous.source.Root){throw 'Ninth-main retirement terminal changed between observations'}
   foreach($field in @('Entity','Phase','ClearCount','ChallengeCount','Status')){
    if($progress.$field -ne $previous.source.Progress.$field){throw 'Ninth-main progress changed between observations'}
   }
   Assert-FgoSilverApInventorySame $previous.inventory $inventory
  }
  $previous=@{source=$source;inventory=$inventory}
 }
 return $proof
}
function Confirm-FgoPointFarmMainUnlocked($Flow,$Settings,$Context,[scriptblock]$CheckLimit={}){
 Assert-FgoPointMapRuntime $Flow $Settings;Assert-FgoPointFarmContextShape $Context
 if($Context.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Flow.target)){throw 'Point-farm retirement process changed'}
 $last=$null;$inventory=$Flow.reader.ReadSilverApInventory()
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;$source=Read-FgoPointMapObservation {$Flow.reader.ReadPointFarmMainUnlock505([ulong]$Context.owner)} $CheckLimit
  if(-not $source){if($pass -eq 0){return $null};throw 'Main relocked during retirement confirmation'}
  $proof=@{proof='same-owned-sixth-main-unlocked-unstarted-twice';inputSent=0;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target);source=$source}
  Assert-FgoPointFarmRetirementProof $Context $proof $Flow.target
  Assert-FgoSilverApInventorySame $inventory ($Flow.reader.ReadSilverApInventory())
  if($last){foreach($key in @('Root','ListRoot','Map','War','Spot','Info','Entity','Owner')){if($source.$key -ne $last.$key){throw 'Point-farm retirement source changed between observations'}}}
  $last=$source
 }
 return $proof
}
function Add-FgoPointFarmGate($Flow,$Settings,$Terminal,$Context){
 $source=Assert-FgoPointFarmContext $Flow $Settings $Context
 Assert-FgoPointNinthAvailableAp $Flow $Settings $Context $source
 if(-not $Terminal.Terminal.InputEnabled -or $Terminal.WarId -ne 9208 -or $Terminal.EventId -ne 80639 -or $Terminal.Terminal.Root -ne $source.Root -or $Terminal.Terminal.ListRoot -ne $source.ListRoot){throw 'Point-farm gate and local board have different owners'}
 $gates=@($Terminal.Quests|Where-Object QuestId -eq $Context.gate.QuestId)
 if($gates.Count -gt 1){throw 'Ambiguous point-farm gate on board'}
 if($gates.Count -eq 1){if($gates[0].UnlockMessage -cne $Context.gate.UnlockMessage -or -not (Test-FgoEventPointGate $gates[0])){throw 'Point-farm visible condition changed'}}
 # Merge the current map-owned gate with this actual local board. The gate
 # has no board row, view or button; only the free quest's live row can input.
 $gate=$source.Quest;$gate.UnlockMessage=$Context.gate.UnlockMessage
 if($gate.Row.Button -or $gate.Row.View -or $gate.Row.Row){throw 'Map-owned point gate unexpectedly has an input row'}
 $quests=@($Terminal.Quests);if(-not $gates.Count){$quests+=@($gate)}
 $result=@{Terminal=$Terminal.Terminal;WarId=$Terminal.WarId;EventId=$Terminal.EventId;WarName=$Terminal.WarName;Quests=$quests}
 if($Settings.farmBestPointEfficiencyWhilePointLocked){
  $result.PointFarmPlan=Get-FgoPointEfficiencyChoice @($source.Candidates|ForEach-Object {$_.Quest}) $Settings {param($id)Read-FgoPointFarmProgress $Flow ([int]$id)} $Context.owner
  if(-not $result.PointFarmPlan){throw 'No supported point efficiency candidates on the current map'}
 }
 return $result
}
function Test-FgoPointFarmLocalBoard($Terminal,$Settings=$null){
 if($Settings.farmBestPointEfficiencyWhilePointLocked){
  if(-not $Terminal.PointFarmPlan){throw 'Point-farming board has no global efficiency plan'}
  return @($Terminal.Quests|Where-Object QuestId -EQ $Terminal.PointFarmPlan.questId).Count -eq 1
 }
 return @($Terminal.Quests|Where-Object {$_.WarId -eq 9208 -and $_.Type -in @(2,5) -and $_.AfterClear -eq 3 -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.PhaseCount -eq 1 -and $_.Phase -in @(0,1) -and $_.ConsumeType -eq 1 -and $_.Cost -eq 40 -and ($_.Flags -band 16396) -eq 0 -and $_.Name -notmatch '高難易度|超高難易度|チャレンジ|おまけ|ボーナスクエスト'}).Count -gt 0
}
function Get-FgoPointFarmMapSelection($Flow,$Settings,$Map,$Context){
 $source=Assert-FgoPointFarmContext $Flow $Settings $Context
 Assert-FgoPointNinthAvailableAp $Flow $Settings $Context $source
 if(-not $Map.InputEnabled -or $Map.ListInputEnabled -or $Map.Root -ne $source.Root -or $Map.ListRoot -ne $source.ListRoot -or $Map.Map -ne $source.Map -or $Map.WarId -ne 9208 -or $Map.EventId -ne 80639){throw 'Point-farm map changed owner'}
 $spots=@($Map.Spots|Where-Object {$_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.LayerId -eq $Map.LayerId -and $_.State -ceq 'StateMapMain' -and $_.Button.GeometrySupportsInput -and ($Settings.farmBestPointEfficiencyWhilePointLocked -or ($_.Button.FullyVisible -and $_.Button.CenterVisible))})
 $candidates=@($spots|ForEach-Object {$_.Quests}|Where-Object {$_.WarId -eq 9208 -and $_.Type -in @(2,5) -and $_.AfterClear -eq 3 -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.PhaseCount -eq 1 -and $_.Phase -in @(0,1) -and $_.ConsumeType -eq 1 -and $_.Cost -eq 40 -and ($_.Flags -band 16396) -eq 0 -and $_.Name -notmatch '高難易度|超高難易度|チャレンジ|おまけ|ボーナスクエスト'}|Sort-Object Chapter,Priority,QuestId)
 if(-not $candidates.Count){throw 'No supported visible point-farming board; no map input sent'}
 $chosen=$null
 if($Settings.farmBestPointEfficiencyWhilePointLocked){
  $plan=Get-FgoPointEfficiencyChoice @($source.Candidates|ForEach-Object {$_.Quest}) $Settings {param($id)Read-FgoPointFarmProgress $Flow ([int]$id)} $Context.owner
  $matches=@($candidates|Where-Object QuestId -EQ $plan.questId)
  if($matches.Count -ne 1){throw 'Preferred point/AP quest has no supported visible spot; no lower-ranked sortie'}
  $chosen=$matches[0]
  foreach($field in @('Name','Cost','Phase','PhaseCount','ConsumeType','Type','AfterClear')){if($chosen.$field -cne $plan.quest.$field){throw 'Point efficiency map quest source changed'}}
 }else{
  foreach($quest in $candidates){$p=$Flow.reader.ReadEventProgress([int]$quest.QuestId);Assert-FgoEventUnclearedProgress $quest $p $Context.owner;if($p.ClearCount -eq 0){$chosen=$quest;break}}
  if(-not $chosen){$chosen=$candidates[-1]}
 }
 $owners=@($spots|Where-Object {@($_.Quests|Where-Object QuestId -eq $chosen.QuestId).Count -eq 1})
 if($owners.Count -ne 1){throw 'Point-farming quest has no unique spot owner'}
 return @{quest=$chosen;spot=$owners[0];locked=$false;pointEfficiency=$(if($Settings.farmBestPointEfficiencyWhilePointLocked){$plan}else{$null})}
}
