# Native item-selection guard for Kanda's ordinary party. No setting changes.
function Assert-FgoKandaNoPartyItems($Context,$Setup){
 $r=$Context.reader;$root=$Setup.Root
 if($Context.target.versionCode -ne 503 -or $Setup.QuestId -ne 94163006 -or $Setup.Phase -ne 1 -or $r.Object($root).Name -cne 'PartyOrganizationRootComponent' -or $r.P($root,'battleSetupInfo') -ne $Setup.Setup -or $r.N($Setup.Setup,'questId') -ne 94163006 -or $r.N($Setup.Setup,'questPhase') -ne 1 -or $r.N($Setup.Setup,'warId') -ne 9206 -or $r.N($Setup.Setup,'eventId') -ne 80632 -or $r.N($root,'menuKind') -ne 0){throw 'Unsupported Kanda item-selection owner'}
 $field=@($r.Object($root).Fields|Where-Object Name -ceq 'selectBoostItem')
 if($field.Count -ne 1 -or $Context.session.ReadVirtual([ulong]$field[0].Type+10,1)[0] -ne 8 -or $r.N($root,'selectBoostItem') -ne 0){throw 'Kanda has a selected or unsupported boost item'}
 $menu=$r.P($root,'partyListMenu');if($r.Object($menu).Name -cne 'PartyListMenu' -or -not $r.P($menu,'m_CachedPtr')){throw 'Foreign Kanda party menu'}
 $component=$r.P($menu,'friendshipUpItemSwitchComponent');if($r.Object($component).Name -cne 'FriendshipUpItemSwitchComponent' -or $r.N($component,'startCount') -ne 0){throw 'A friendship item is already being used'}
 $useItem=$r.P($component,'friendshipUpItemUseItem');if($r.Object($useItem).Name -cne 'FriendshipUpItemUseItem'){throw 'Foreign friendship item control'}
 $current=$r.P($useItem,'questUseItemInfo');$array=$r.P($component,'itemInfoArray');if($r.Object($array).Name -cne 'QuestUseItemInfo[]'){throw 'Unsupported quest item array'}
 $count=[int]$r.U($array+24);$rows=@($r.Vector($array,$count,16));if(-not $rows.Count -or $rows.Count -ne @($rows|Select-Object -Unique).Count -or $current -notin $rows){throw 'Quest item ownership is missing or ambiguous'}
 $items=@(foreach($a in $rows){
  if($r.Object($a).Name -cne 'QuestUseItemInfo' -or $r.Flag($a,'<UseFlag>k__BackingField') -or $r.Flag($a,'<InterruptionUseFlag>k__BackingField')){throw 'Automatic quest item use is enabled'}
  $id=$r.N($a,'<Id>k__BackingField');$num=$r.N($a,'<Num>k__BackingField');if($id -le 0 -or $num -lt 0){throw 'Invalid quest item inventory'}
  @{address=$a;id=$id;count=$num;use=$false;interruption=$false}
 })
 $r.VerifyEventKandaPartyItemsSnapshot()
 return @{root=$root;menu=$menu;component=$component;array=$array;current=$current;boostItem=0;items=$items}
}
function Get-FgoKandaNoPartyItemsSignature($Selection){
 # The displayed item rotates between the two owned entries even with both
 # use flags off. Each native snapshot verifies its current-entry membership;
 # stable comparison covers the entire array and every usage flag/count.
 return ([ordered]@{root=$Selection.root;menu=$Selection.menu;component=$Selection.component;array=$Selection.array;boostItem=$Selection.boostItem;items=$Selection.items}|ConvertTo-Json -Depth 5 -Compress)
}
