function Read-FgoFixedFarmApSource($Flow,$Settings,$Quest,$Before,[scriptblock]$CheckLimit,$Snapshot=$null){
 & $CheckLimit
 if($Flow.target.versionCode -ne 506 -or -not $Settings.expectedMasterSkill -or $Quest.QuestId -ne 94164108 -or
    $Quest.Phase -ne 0 -or $Quest.WarId -ne 9208 -or $Quest.Cost -ne 40 -or $Quest.ConsumeType -ne 1){
  throw 'Gold recovery is outside the verified 90++ quest'
 }
 Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9208,80639)) $Settings.expectedEvent
 $terminal=Read-FgoEventTerminal $Flow $CheckLimit
 $screen=if($Snapshot){$Snapshot}else{Read-FgoEventSnapshot $Flow $CheckLimit}
 $inventory=$Flow.reader.ReadSilverApInventory()
 $progress=Read-FgoEventProgress $Flow 94164108 $CheckLimit
 if($terminal.WarId -ne 9208 -or $terminal.EventId -ne 80639 -or -not $terminal.Terminal.InputEnabled -or
    $screen.Status -cne 'matched' -or $screen.Scene -cne 'TerminalSceneComponent' -or $screen.SceneState -cne 'Idle' -or $screen.SceneChanging -or
    $screen.SceneRoot -ne $terminal.Terminal.Root -or $inventory.Owner -ne $Before.Owner){
  throw '90++ AP recovery does not have its owned quest list'
 }
 $rows=@($terminal.Quests | Where-Object QuestId -eq 94164108)
 if($rows.Count -ne 1 -or $rows[0].Phase -ne $Before.Phase -or $rows[0].WarId -ne $Quest.WarId -or
    $rows[0].Cost -ne $Quest.Cost -or $rows[0].ConsumeType -ne 1 -or $rows[0].Name -cne $Quest.Name -or
    $rows[0].Type -ne $Quest.Type -or $rows[0].AfterClear -ne $Quest.AfterClear -or $rows[0].Flags -ne $Quest.Flags){
  throw 'The owned 90++ quest row changed before AP recovery'
 }
 Assert-FgoEventRepeatProgress $Quest $progress $Before
 if($progress.ChallengeCount -ne $Before.ChallengeCount -or $progress.Status -ne $Before.Status){
  throw 'The 90++ quest started or progressed before AP recovery'
 }
 return @{screen=$screen;inventory=$inventory;progress=$progress;root=$screen.SceneRoot;row=$rows[0]}
}

function Confirm-FgoFixedFarmApEntry($Flow,$Settings,$Quest,$Before,$Pending,[scriptblock]$CheckLimit,$Snapshot=$null){
 if($Pending.action -cne 'input-attempt' -or $Pending.data.kind -cne 'quest' -or
    $Pending.data.questId -ne $Quest.QuestId -or $Pending.data.phase -ne ($Quest.Phase+1)){
  throw 'No saved 90++ quest selection can own the AP recovery screen'
 }
 $initial=Read-FgoFixedFarmApSource $Flow $Settings $Quest $Before $CheckLimit $Snapshot
 $entry=Get-FgoSilverApEntry $initial.screen
 $ap=Get-FgoKingRaidAp $initial.screen $initial.inventory
 $fresh=Read-FgoFixedFarmApSource $Flow $Settings $Quest $Before $CheckLimit
 if(-not $entry){
  if($initial.root -ne $fresh.root -or (Get-FgoSilverApEntry $fresh.screen)){throw 'The 90++ quest list changed before reconciliation'}
  Assert-FgoEventQuestSame $fresh.row $initial.row
  foreach($source in @($initial,$fresh)){
   $button=$source.row.Row.Button
   if(-not $button){throw 'The unstarted 90++ row has no owned button'}
   $null=Get-FgoMemoryButton $source.screen $button.Text -Type $button.Type -OwnedAddress $button.Address -OwnedPanel $button.Panel
  }
  return @{kind='fixed-farm-unstarted';questId=$Quest.QuestId;phase=($Quest.Phase+1);ap=$ap;cost=$Quest.Cost;progress=$fresh.progress;inputSent=0}
 }
 if($initial.root -ne $fresh.root -or $entry -cne (Get-FgoSilverApEntry $fresh.screen) -or
    $ap -ne (Get-FgoKingRaidAp $fresh.screen $fresh.inventory) -or $ap -ge $Quest.Cost){
  throw 'The 90++ AP recovery screen did not confirm the same insufficient AP twice'
 }
 Assert-FgoSilverApInventorySame $initial.inventory $fresh.inventory
 return @{kind='fixed-farm-ap-entry';questId=$Quest.QuestId;phase=($Quest.Phase+1);ap=$ap;cost=$Quest.Cost;progress=$fresh.progress;inventory=$fresh.inventory;inputSent=0}
}

function Confirm-FgoFixedFarmSupportEntry($Flow,$Settings,$Quest,$Before,$Pending,[scriptblock]$CheckLimit){
 if($Flow.target.versionCode -ne 506 -or -not $Settings.farmMode -or -not $Settings.expectedMasterSkill -or
    $Settings.expectedEvent.eventId -ne 80639 -or $Quest.WarId -ne 9208 -or $Quest.QuestId -ne 94164108 -or
    $Quest.Phase -ne 0 -or $Pending.action -cne 'input-attempt' -or $Pending.data.kind -cne 'quest' -or
    $Pending.data.questId -ne $Quest.QuestId -or $Pending.data.phase -ne 1){
  throw 'No saved 90++ quest selection can own the support screen'
 }
 $first=$null
 for($i=0;$i -lt 2;$i++){
  & $CheckLimit
  $locator=$Flow.reader.ReadEventSupportLocator(94164108,1)
  $progress=Read-FgoEventProgress $Flow 94164108 $CheckLimit
  Assert-FgoEventRepeatProgress $Quest $progress $Before
  if($progress.ChallengeCount -ne $Before.ChallengeCount -or $progress.Status -ne $Before.Status -or
     ($first -and ($first.Root -ne $locator.Root -or $first.Manager -ne $locator.Manager))){
   throw '90++ support or quest progress changed before confirmation'
  }
  $first=$locator
 }
 Assert-FgoFlowReadTarget $Flow
 return @{kind='quest';questId=$Quest.QuestId;phase=1;proof='same-owned-support-list-and-unchanged-progress-twice';root=$locator.Root;manager=$locator.Manager;inputSent=0}
}

function Confirm-FgoFixedFarmGoldReceipt($Flow,$State,$Policy,[string]$RunRoot,[scriptblock]$CheckLimit){
 $saved=$State.apRecoveryPending
 if($Flow.target.versionCode -ne 506 -or $State.pending -or $State.activeQuestKind -cne 'fixed-farm' -or
    $State.activeQuest.QuestId -ne 94164108 -or $saved.questId -ne 94164108 -or $saved.itemId -ne 100 -or
    $saved.epoch -cne $Policy.epoch -or $saved.limit -ne $Policy.limit -or $saved.usedBefore -ne $Policy.used -or
    $saved.before.Owner -ne $State.before.Owner -or -not (Test-FgoKingRaidGoldBudget $Policy $saved.before)){
  throw 'The previous 90++ gold use has no matching recovery request'
 }
 Assert-FgoAppleApConfirmation $saved.confirmation $saved.before 40 100 -GoldOnly
 $origin=[IO.Path]::GetFullPath([string]$saved.originRun)
 $root=[IO.Path]::GetFullPath($RunRoot)+[IO.Path]::DirectorySeparatorChar
 if(-not $origin.StartsWith($root,[StringComparison]::OrdinalIgnoreCase) -or (Split-Path $origin -Leaf) -cnotmatch '^[0-9a-f]{32}$'){
  throw 'The saved gold use does not have an owned run log'
 }
 $sent=@(Get-Content -LiteralPath (Join-Path $origin 'events.jsonl') | ForEach-Object {$_ | ConvertFrom-Json} | Where-Object {
  $_.action -ceq 'input-confirmed' -and $_.data.status -ceq 'sent' -and $_.data.text -ceq $saved.confirmation.Button.Text -and
  $_.data.address -eq $saved.confirmation.Button.Address -and $_.data.panel -eq $saved.confirmation.Button.Panel
 })
 if($sent.Count -ne 1){throw 'Gold confirmation has no unique sent receipt; no retry'}
 $previous=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit
  $progress=Read-FgoEventProgress $Flow 94164108 $CheckLimit
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){
   if($progress.$key -ne $State.before.$key){throw 'The 90++ quest changed before checking gold consumption'}
  }
  $inventory=Read-FgoPointMapObservation {$Flow.reader.ReadSilverApInventory()} $CheckLimit
  if(-not (Test-FgoAppleApConsumed $saved.before $inventory 100) -or
     $inventory.CarryAp -ne [Math]::Max(0,$saved.confirmation.AfterAp-$saved.confirmation.MaxAp)){
   throw 'Gold consumption or AP recovery is unconfirmed; no retry'
  }
  if($previous){Assert-FgoSilverApInventorySame $previous $inventory}
  $previous=$inventory
 }
 return @{itemId=100;count=1;before=$saved.before;after=$inventory;questId=94164108;epoch=$saved.epoch;used=([int]$saved.usedBefore+1);
  limit=$saved.limit;proof='same-owned-quest-and-exact-gold-inventory-receipt-twice';originRun=$origin}
}
