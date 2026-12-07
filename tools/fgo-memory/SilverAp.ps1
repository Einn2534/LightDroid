function Get-FgoSilverApEntry($Snapshot){
 if($Snapshot.Status -cne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -cnotin @('TerminalSceneComponent','FollowerRootComponent','PartyOrganizationRootComponent')){return $null}
 $labels=@($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UILabel' -and $_.CenterVisible})
 if(@($labels|Where-Object Text -CEQ 'APを回復する').Count -eq 1){return 'quest-confirmation'}
 $title=@($labels|Where-Object Text -CEQ 'AP回復')
 if($title.Count -eq 1 -and @($labels|Where-Object Text -CEQ '白銀の果実').Count -eq 1 -and @($labels|Where-Object {$_.Panel -eq $title[0].Panel -and $_.Text -match 'アイテムを消費してAPを回復します'}).Count -eq 1){return 'item-list'}
 return $null
}
function Get-FgoApRecoveryApple($Inventory,[switch]$AllowGoldFallback,[switch]$GoldOnly){
 if($GoldOnly -and $AllowGoldFallback){throw 'Conflicting AP apple policies'}
 if($null -eq $Inventory.Silver -or $null -eq $Inventory.Gold -or $Inventory.Silver -lt 0 -or $Inventory.Gold -lt 0){throw 'AP apple inventory is unreadable'}
 if($GoldOnly){
  if($Inventory.Gold -gt 0){return Get-FgoApRecoveryItem 100}
  throw 'Allowed AP recovery apples are exhausted'
 }
 if($Inventory.Silver -gt 0){return Get-FgoApRecoveryItem 101}
 if($AllowGoldFallback -and $Inventory.Gold -gt 0){return Get-FgoApRecoveryItem 100}
 throw 'Allowed AP recovery apples are exhausted'
}
function Get-FgoApRecoveryItem([ValidateSet(100,101)][int]$ItemId){
 if($ItemId -eq 101){return @{id=101;name='白銀の果実';field='Silver';kind='silver'}}
 return @{id=100;name='黄金の果実';field='Gold';kind='gold'}
}
function Assert-FgoAppleApConfirmation($Confirmation,$Inventory,[int]$QuestCost,[ValidateSet(100,101)][int]$ItemId=101,[switch]$GoldOnly){
 if($GoldOnly -and $ItemId -ne 100){throw 'Gold-only recovery cannot select another item'}
 $item=Get-FgoApRecoveryItem $ItemId
 if(-not $Confirmation){throw 'AP recovery confirmation did not become available; no apple use was sent'}
 if(-not $Confirmation -or $Confirmation.ItemId -ne $item.id -or ($Confirmation.ItemName -replace '\[(?:[0-9a-fA-F]{6}|-)\]','') -cne $item.name){throw 'AP recovery did not select the requested apple'}
 if($Confirmation.UseCount -ne 1 -or $Confirmation.MaxCount -lt 1 -or $Inventory.($item.field) -lt 1){throw 'AP recovery must consume exactly one available apple'}
 if($ItemId -eq 100 -and -not $GoldOnly -and ($null -eq $Inventory.Silver -or $Inventory.Silver -ne 0)){throw 'Gold apples require verified exhausted silver stock'}
 if($ItemId -eq 100 -and ($Confirmation.DialogKind -cne 'common-gold' -or $Confirmation.Owner -ne $Inventory.Owner -or $Confirmation.MaxCount -ne $Inventory.Gold -or $Confirmation.QuestCost -ne $QuestCost)){throw 'Gold apple confirmation owner, stock, or quest cost changed'}
 if($Confirmation.MaxAp -ne $Inventory.MaxAp -or $Confirmation.CurrentAp -lt 0 -or $Confirmation.CurrentAp -ge $QuestCost){throw 'Apple recovery is only allowed below the selected quest AP cost'}
 if(-not $Confirmation.Button -or -not $Confirmation.Button.CenterVisible){throw 'Apple confirmation button is unavailable'}
}
function Assert-FgoSilverApConfirmation($Confirmation,$Inventory,[int]$QuestCost){
 Assert-FgoAppleApConfirmation $Confirmation $Inventory $QuestCost 101
}
function Assert-FgoSilverApQuestSelection($Current,$Selection,[string]$QuestName,[int]$QuestId,[int]$QuestCost=0){
 if(-not $Selection -or $Selection.status -cne 'sent' -or $Selection.action -cne 'select-quest' -or
  $Selection.questId -ne $QuestId -or $Selection.name -cne $QuestName){throw 'Direct AP recovery requires a verified quest selection from this run'}
 foreach($key in @('Root','Manager','Info','Entity','WarId','QuestId','Name')){
  if(-not $Selection.$key -or $Current.$key -cne $Selection.$key){throw "AP recovery quest changed: $key"}
 }
 if($Current.Cost -le 0 -or ($QuestCost -gt 0 -and $Current.Cost -ne $QuestCost)){throw 'AP recovery quest cost changed'}
}
function Assert-FgoSilverApInventorySame($Before,$After){
 foreach($field in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone','MaxAp','CarryAp','RecoverAt')){if($Before.$field -ne $After.$field){throw "AP inventory changed before apple use: $field"}}
}
function Test-FgoAppleApConsumed($Before,$After,[ValidateSet(100,101)][int]$ItemId=101){
 $item=Get-FgoApRecoveryItem $ItemId
 foreach($field in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone','MaxAp')){if($field -ne $item.field -and $Before.$field -ne $After.$field){throw "Unexpected AP resource change: $field"}}
 if($After.($item.field) -eq $Before.($item.field)){return $false}
 if($After.($item.field) -ne ($Before.($item.field)-1)){throw 'Apple consumption was not exactly one'}
 if($After.RecoverAt -ge $Before.RecoverAt -and $After.CarryAp -le $Before.CarryAp){throw 'Apple was consumed without verified AP recovery'}
 return $true
}
function Test-FgoSilverApConsumed($Before,$After){return Test-FgoAppleApConsumed $Before $After 101}
