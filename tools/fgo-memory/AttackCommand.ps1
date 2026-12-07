function Resolve-FgoCardSelection {
 param($Battle,[string[]]$Selection)
 if($Selection.Count -ne 3 -or $Battle.cardsStatus -ne 'matched'){throw 'Three selections and a readable hand are required'}
 $positions=@{L='left';C='center';R='right'};$chosen=[Collections.Generic.List[string]]::new()
 foreach($token in $Selection){
  $preferCenterBuster=$token -ieq 'LBusterOrCBusterOrAnyBusterOrCNP'
  $alternateNpPosition=if($preferCenterBuster){'center'}elseif($token -match '^LBusterOrAnyBusterOr([CR])NP$'){$positions[$Matches[1]]}
  $alternateNpBusterCount=if($preferCenterBuster){0}else{1}
  $preferNormal=$token -ieq 'LNormalOrAnyNormal'
  $preferLeft=$token -ieq 'LBusterOrAnyBuster' -or $alternateNpPosition -or $preferNormal
  $remainingBusters=@($Battle.cards|Where-Object {$_.kind -eq 'normal' -and $_.type -eq 'Buster' -and $_.canSelect -and -not $_.selected -and $_.key -notin $chosen})
  if($preferNormal -or $token -ieq 'AnyNormal'){$position=$null;$type='Normal'}
  elseif($alternateNpPosition -and $remainingBusters.Count -eq $alternateNpBusterCount){$position=$alternateNpPosition;$type='NP';$preferLeft=$false}
  elseif($token -ieq 'AnyBuster' -or $preferLeft){$position=$null;$type='Buster'}
  elseif($token -match '^(L|C|R)(ほうぐ|宝具|NP|Buster|Arts|Quick)$'){$position=$positions[$Matches[1]];$type=$Matches[2]}
  else{throw "Unknown card selection: $token"}
  $candidates=@($Battle.cards|Where-Object {(-not $position -or $_.ownerPosition -eq $position) -and $_.canSelect -and -not $_.selected -and $_.key -notin $chosen -and $(if($type -in @('ほうぐ','宝具','NP')){$_.kind -eq 'np'}elseif($type -eq 'Normal'){$_.kind -eq 'normal' -and $_.type -in @('Buster','Arts','Quick')}else{$_.kind -eq 'normal' -and $_.type -eq $type})}|Sort-Object index)
  if($preferLeft){
   $candidates=@($candidates|Sort-Object @{Expression={
    if($_.ownerPosition -eq 'left'){0}
    elseif($preferCenterBuster -and $_.ownerPosition -eq 'center'){1}
    else{2}
   }},@{Expression={switch($_.type){Buster{0} Arts{1} Quick{2} default{3}}}},index)
  }
  if($candidates.Count -eq 0){throw "Requested card unavailable: $token"}
  $chosen.Add([string]$candidates[0].key)
 }
 return ,$chosen.ToArray()
}
function Resolve-FgoConfiguredCardSelection {
 param($Battle,$Settings)
 if($Settings.attackPriorityRules){return Resolve-FgoPriorityCardSelection $Battle $Settings}
 try {
  $keys=Resolve-FgoCardSelection $Battle $Settings.attackSelection
  return @{order=$keys;selection=$Settings.attackSelection;usedFallback=$false}
 }catch{
  # Only a fully read hand missing a requested card can use the explicit
  # fallback. Schema/read failures, selected prefixes and input receipts retain
  # their existing stop behavior; resolution sends no game input.
  if(-not $Settings.fallbackAttackSelection -or $_.Exception.Message -cnotlike 'Requested card unavailable: *'){throw}
  $primaryFailure=$_.Exception.Message
  $keys=Resolve-FgoCardSelection $Battle $Settings.fallbackAttackSelection
  return @{order=$keys;selection=$Settings.fallbackAttackSelection;usedFallback=$true;primaryFailure=$primaryFailure}
 }
}
function Resolve-FgoPriorityCardSelection {
 param($Battle,$Settings)
 if(($Settings.attackSelection -join ',') -cne 'LNP,PriorityNormal,PriorityNormal' -or
  ($Settings.attackPriorityRules -join ',') -cne 'Brave,OwnerBusterChain,BusterChain,OwnerBuster,Mighty'){throw 'Unsupported attack priority configuration'}
 if($Battle.status -cne 'auto-discovered' -or $Battle.battlePhase -cne 'Tactical_Command' -or $Battle.cardsStatus -cne 'matched' -or
  $Battle.cardSelectionLimit -ne 3 -or @($Battle.selectedCards).Count -or @($Battle.cards.key|Sort-Object -Unique).Count -ne $Battle.cards.Count){throw 'Priority attacks require an unselected verified hand'}
 foreach($position in @('left','center','right')){
  $actor=@($Battle.members|Where-Object position -CEQ $position)
  $anyRight=$position -ceq 'right' -and $Settings.expectedActors.right -ceq 'any'
  if($actor.Count -ne 1 -or $actor[0].hp -le 0 -or $actor[0].uniqueId -le 0 -or $actor[0].servantId -le 0 -or
     (-not $anyRight -and $actor[0].servantId -ne $Settings.expectedActors[$position])){throw 'Priority attack frontline changed'}
 }
 if(@($Battle.members|Where-Object position -CIn @('left','center','right')|Select-Object -ExpandProperty uniqueId -Unique).Count -ne 3){throw 'Priority attack actors are ambiguous'}
 foreach($card in $Battle.cards){
  $owner=@($Battle.members|Where-Object {$_.position -ceq $card.ownerPosition -and $_.uniqueId -eq $card.ownerUniqueId -and $_.servantId -eq $card.servantId -and $_.hp -gt 0})
  if($owner.Count -ne 1 -or $card.type -cnotin @('Buster','Arts','Quick') -or $card.kind -cnotin @('np','normal') -or $card.selected){throw 'Priority card owner or type is unsupported'}
 }
 $np=@($Battle.cards|Where-Object {$_.kind -ceq 'np' -and $_.ownerPosition -ceq 'left'})
 if($np.Count -ne 1 -or -not $np[0].canSelect -or $np[0].type -cne 'Buster'){throw 'The specified left Buster NP is unavailable'}
 $normal=@($Battle.cards|Where-Object {$_.kind -ceq 'normal' -and $_.canSelect})
 $candidates=@();$typeRank=@{Buster=0;Arts=1;Quick=2}
 for($i=0;$i -lt $normal.Count;$i++){
  for($j=$i+1;$j -lt $normal.Count;$j++){
   $pair=@($normal[$i],$normal[$j]|Sort-Object @{Expression={$typeRank[$_.type]}},index)
   $own=@($pair|Where-Object ownerUniqueId -EQ $np[0].ownerUniqueId).Count
   $ownB=@($pair|Where-Object {$_.ownerUniqueId -eq $np[0].ownerUniqueId -and $_.type -ceq 'Buster'}).Count
   $buster=@($pair|Where-Object type -CEQ 'Buster').Count -eq 2
   $rule=if($own -eq 2){'Brave'}elseif($buster -and $ownB){'OwnerBusterChain'}elseif($buster -and $own -eq 0){'BusterChain'}elseif($ownB){'OwnerBuster'}elseif(@(@($np[0].type)+@($pair.type)|Sort-Object -Unique).Count -eq 3){'Mighty'}else{$null}
   if($rule){$candidates+=@{rule=$rule;rank=[array]::IndexOf([string[]]$Settings.attackPriorityRules,$rule);ownerBusters=$ownB;ownerCards=$own;firstType=$typeRank[$pair[0].type];secondType=$typeRank[$pair[1].type];firstIndex=$pair[0].index;secondIndex=$pair[1].index;order=[string[]]@($np[0].key,$pair[0].key,$pair[1].key)}}
  }
 }
 if(-not $candidates.Count){throw 'No hand satisfies the specified chain priorities; no cards selected'}
 $best=@($candidates|Sort-Object rank,@{Expression={$_.ownerBusters};Descending=$true},@{Expression={$_.ownerCards};Descending=$true},firstType,secondType,firstIndex,secondIndex)[0]
 return @{order=$best.order;selection=$Settings.attackSelection;usedFallback=$false;priorityRule=$best.rule}
}
function Get-FgoAttackPlan {
 param($Battle,[string[]]$Order)
 if($Battle.status -ne 'auto-discovered' -or $Battle.battlePhase -ne 'Tactical_Command' -or $Battle.cardsStatus -ne 'matched'){throw 'Card selection is not ready'}
 if($Order.Count -ne 3 -or @($Order|Sort-Object -Unique).Count -ne 3){throw 'Specify three distinct cards'}
 if($Battle.cardSelectionLimit -ne 3 -or @($Battle.selectedCards).Count -ne 0){throw 'Unexpected selection limit or cards already selected'}
 $result=@(foreach($key in $Order){
  $card=@($Battle.cards|Where-Object key -eq $key);if($card.Count -ne 1 -or -not $card[0].canSelect -or $card[0].selected){throw "Card unavailable: $key"};$card=$card[0]
  if($key -match '^[1-5]$' -and $card.kind -eq 'normal' -and $card.index -eq ([int]$key-1)){$x=@(125,383,635,890,1140)[$card.index];$y=515}
  elseif($key -in @('np-left','np-center','np-right') -and $card.kind -eq 'np'){
   $slot=@{left=0;center=1;right=2}[$card.ownerPosition];if($null -eq $slot -or $card.index -ne 5+$slot -or $key -ne "np-$($card.ownerPosition)"){throw 'NP owner/slot mismatch'};$x=@(416,640,856)[$slot];$y=235
  }else{throw 'Unsupported card key/layout'}
  @{key=$key;x=$x;y=$y;index=$card.index;type=$card.type;ownerUniqueId=$card.ownerUniqueId;servantId=$card.servantId;treasureDeviceId=$card.treasureDeviceId}
 })
 return ,$result
}
function Test-FgoCardPrefix {param([string[]]$Actual,[string[]]$Expected) return (($Actual -join ',') -ceq ($Expected -join ','))}
