. (Join-Path $PSScriptRoot 'SilverAp.ps1')
function Wait-FgoFlowAppleConsumption {
 param($Context,$BeforeInventory,[ValidateSet(100,101)][int]$ItemId,[scriptblock]$CheckLimit)
 $until=[DateTimeOffset]::UtcNow.AddSeconds(40)
 # Only reread the receipt. Never repeat the item selection or use input.
 for($attempt=1;$attempt -le 134 -and [DateTimeOffset]::UtcNow -lt $until;$attempt++){
  & $CheckLimit
  Assert-FgoFlowReadTarget $Context
  $afterInventory=$null
  try{$afterInventory=$Context.reader.ReadSilverApInventory()}
  catch{
   $reason=$_.Exception.GetBaseException().Message
   if($Context.pendingAppleUse){$Context.pendingAppleUse.lastReadError=$reason}
   if($reason -cne 'Flow changed before snapshot validation'){throw}
   Write-FgoFlowEvent $Context 'apple-inventory-read-wait' @{attempt=$attempt;itemId=$ItemId;reason=$reason;inputSent=$false}
  }
  if($null -ne $afterInventory){
   Assert-FgoFlowReadTarget $Context
   if(Test-FgoAppleApConsumed $BeforeInventory $afterInventory $ItemId){return $afterInventory}
  }
  Start-Sleep -Milliseconds 300
 }
 throw 'Apple recovery did not produce a verified inventory change; no retry'
}
function Invoke-FgoFlowSilverAp {
 param($Context,[string]$QuestName,[int]$QuestId,[int]$QuestCost,[scriptblock]$CheckLimit,$SelectionReceipt,[switch]$AllowGoldFallback,[switch]$GoldOnly)
 if($Context.pendingAppleUse){throw 'Previous apple use is unconfirmed; no retry'}
 if($null -eq $Context.appleReceipts){$Context.appleReceipts=[Collections.Generic.List[object]]::new()}
 $screen=Read-FgoFlowSnapshot $Context
 $entry=Get-FgoSilverApEntry $screen
 if($entry -cnotin @('quest-confirmation','item-list') -or $QuestCost -le 0){throw 'Apple AP recovery requires a verified quest preparation screen and cost'}
 $verifyQuest={
  if($entry -ceq 'item-list'){
   Assert-FgoSilverApQuestSelection ($Context.reader.ReadGrandQuestApCost($QuestId)) $SelectionReceipt $QuestName $QuestId $QuestCost
  }
 }
 & $verifyQuest
 if($entry -ceq 'quest-confirmation'){$null=Get-FgoMemoryButton $screen 'APを回復する' -RequiredText $QuestName}
 $commonUiClass=Resolve-FgoFlowCommonUiClass $Context
 $beforeInventory=$Context.reader.ReadSilverApInventory()
 $recoveryItem=Get-FgoApRecoveryApple $beforeInventory -AllowGoldFallback:$AllowGoldFallback -GoldOnly:$GoldOnly
 $eventPrefix=$recoveryItem.kind+'-apple-'
 if($entry -ceq 'quest-confirmation'){
  $null=Invoke-FgoMemoryButton $Context 'APを回復する' -RequiredText $QuestName -SnapshotValidator {
   param($v) & $CheckLimit
   $ap=Get-FgoConfirmationAp $v 'APを回復する'
   return (Get-FgoSilverApEntry $v) -ceq 'quest-confirmation' -and -not $ap.enough -and $ap.cost -eq $QuestCost
  }
 }
 $null=Wait-FgoFlow $Context {param($v)& $CheckLimit;(Get-FgoSilverApEntry $v) -ceq 'item-list'} 30
 $null=Invoke-FgoMemoryButton $Context $recoveryItem.name -SnapshotValidator {
  param($v) & $CheckLimit; & $verifyQuest
  Assert-FgoSilverApInventorySame $beforeInventory ($Context.reader.ReadSilverApInventory())
  return (Get-FgoSilverApEntry $v) -ceq 'item-list'
 } -BeforeSend {Write-FgoFlowEvent $Context ($eventPrefix+'selection') @{questId=$QuestId;itemId=$recoveryItem.id}}
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30)
 do {
  & $CheckLimit;$confirmation=$Context.reader.ReadAppleApConfirmation($commonUiClass,$recoveryItem.id)
  if($confirmation){break};Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 if(-not $confirmation){Write-FgoFlowEvent $Context 'apple-confirmation-timeout' @{itemId=$recoveryItem.id;questId=$QuestId;seconds=30;useSent=$false}}
 Assert-FgoAppleApConfirmation $confirmation $beforeInventory $QuestCost $recoveryItem.id -GoldOnly:$GoldOnly
 $null=Invoke-FgoMemoryButton $Context $confirmation.Button.Text -RequiredText $recoveryItem.name -SnapshotValidator {
  param($v) & $CheckLimit; & $verifyQuest
  $fresh=$Context.reader.ReadAppleApConfirmation($commonUiClass,$recoveryItem.id)
  Assert-FgoAppleApConfirmation $fresh $beforeInventory $QuestCost $recoveryItem.id -GoldOnly:$GoldOnly
  foreach($field in @('Root','Dialog','ItemId','UseCount','CurrentAp','MaxAp','ItemEntity','DialogKind','Owner','Callback','RecoveryRow','RecoveryDialog','QuestCost','RecoveredAp','AfterAp','MaxCount')){if($fresh.$field -cne $confirmation.$field){throw 'Apple confirmation changed before use'}}
  Assert-FgoSilverApInventorySame $beforeInventory ($Context.reader.ReadSilverApInventory())
  return (Get-FgoMemoryButton $v $confirmation.Button.Text -RequiredText $recoveryItem.name).Address -eq $fresh.Button.Address
 } -BeforeSend {
  & $CheckLimit
  Write-FgoFlowEvent $Context ($eventPrefix+'use-pending') @{questId=$QuestId;itemId=$recoveryItem.id;before=$beforeInventory;confirmation=$confirmation}
  $Context.pendingAppleUse=@{questId=$QuestId;itemId=$recoveryItem.id;count=1;before=$beforeInventory;inputStatus='may-have-been-sent';at=[DateTimeOffset]::UtcNow.ToString('o')}
 }
 $Context.pendingAppleUse.inputStatus='sent'
 $afterInventory=Wait-FgoFlowAppleConsumption $Context $beforeInventory $recoveryItem.id $CheckLimit
 $receipt=@{questId=$QuestId;itemId=$recoveryItem.id;count=1;before=$beforeInventory;after=$afterInventory}
 # Register confirmed consumption before logging or later navigation can fail.
 $Context.appleReceipts.Add($receipt)
 $Context.pendingAppleUse=$null
 Write-FgoFlowEvent $Context ($eventPrefix+'consumed') $receipt
 return $receipt
}
