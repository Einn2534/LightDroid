# Map-only policy; list event selection stays in EventPolicy.ps1.
function Get-FgoEventMapSelection($Map,[switch]$IncludeLocked){
 if(-not $Map.InputEnabled -or $Map.WarId -lt 8000 -or $Map.EventId -le 0){throw 'The event map is not accepting spot input'}
 $spots=@($Map.Spots|Where-Object {$_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.Next -and $_.LayerId -eq $Map.LayerId -and $_.State -ceq 'StateMapMain'})
 $quests=@($spots|ForEach-Object {$_.Quests})
 $adapter=@{Terminal=@{InputEnabled=$true};WarId=$Map.WarId;EventId=$Map.EventId;Quests=$quests}
 $quest=Get-FgoEventNextQuest $adapter $Map.WarId -MainTypeOnly
 $locked=$false
 if(-not $quest -and $IncludeLocked){
  # Open the owned spot list to read its actual unlock text. This never
  # authorizes pressing the locked quest or starting a repeatable quest.
  $candidates=@($quests|Where-Object {$_.WarId -eq $Map.WarId -and $_.Type -eq 1 -and $_.AfterClear -in @(1,5) -and $_.TouchType -eq 0 -and $_.DisplayType -eq 2 -and $_.Phase -lt $_.PhaseCount -and ($_.Flags -band 16396) -eq 0}|Sort-Object Chapter,Priority,QuestId)
  if($candidates.Count){$quest=$candidates[0];$locked=$true}
 }
 if(-not $quest){return $null}
 $owners=@($spots|Where-Object {@($_.Quests|Where-Object QuestId -eq $quest.QuestId).Count -eq 1})
 if($owners.Count -ne 1){throw 'The next map quest has no unique spot owner'}
 return @{quest=$quest;spot=$owners[0];locked=$locked}
}
function Assert-FgoEventMapSelectionSame($CurrentMap,$Current,$BeforeMap,$Before){
 if(-not $Current -or -not $Before -or -not $CurrentMap.InputEnabled){throw 'Map selection is no longer available'}
 foreach($key in @('Root','ListRoot','Map','Camera','CameraObject','Fsm','MapInfo','MapEntity','FocusSpot','WarId','EventId','MapId','LayerId','State')){
  if($CurrentMap.$key -cne $BeforeMap.$key){throw "Event map owner changed: $key"}
 }
 for($index=0;$index -lt 4;$index++){if([Math]::Abs($CurrentMap.CameraRect[$index]-$BeforeMap.CameraRect[$index]) -gt 0.05){throw 'Event map camera moved before input'}}
 foreach($key in @('Address','Info','Entity','StateManager','StateMachine','CurrentState','ClickRoot','SpotId','LayerId','Name','State','Next','TouchType','DisplayType','QuestCount')){
  if($Current.spot.$key -cne $Before.spot.$key){throw "Event map spot changed: $key"}
 }
 foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost')){
  if($Current.quest.$key -cne $Before.quest.$key){throw "Event map quest changed: $key"}
 }
 foreach($key in @('Info','Entity')){if($Current.quest.Row.$key -ne $Before.quest.Row.$key){throw 'Event map quest source changed'}}
 foreach($key in @('Address','Panel','Text','Type')){if($Current.spot.Button.$key -cne $Before.spot.Button.$key){throw 'Event map spot button changed'}}
 foreach($key in @('X','Y','Left','Top','Right','Bottom')){if([Math]::Abs($Current.spot.Button.$key-$Before.spot.Button.$key) -gt 0.5){throw 'Event map spot geometry moved before input'}}
}
function Assert-FgoEventMapSpotUncovered($Map,$Selection,$Snapshot){
 $button=$Selection.spot.Button
 if($Snapshot.Status -cne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -cne 'TerminalSceneComponent' -or $Snapshot.SceneState -cne 'Idle' -or $Snapshot.SceneRoot -ne $Map.Root){throw 'Event map scene changed before input'}
 if(-not $button -or -not $button.CenterVisible -or -not $button.FullyVisible){throw 'The next event map spot is outside the verified viewport; map scrolling is not supported'}
 Assert-FgoWidgetUncovered $Snapshot $button
 $overlaps=@($Map.Spots|Where-Object {$_.SpotId -ne $Selection.spot.SpotId -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.Button -and $_.Button.CenterVisible -and
  $_.Button.Left -lt $button.X -and $_.Button.Right -gt $button.X -and $_.Button.Top -lt $button.Y -and $_.Button.Bottom -gt $button.Y})
 if($overlaps.Count){throw 'Another selectable map spot overlaps the requested spot'}
}
function Test-FgoEventMapOpenedList($Terminal,$Map,$Selection){
 if($Terminal.WarId -ne $Map.WarId -or $Terminal.EventId -ne $Map.EventId -or $Terminal.Terminal.Root -ne $Map.Root -or -not $Terminal.Terminal.InputEnabled){return $false}
 $rows=@($Terminal.Quests|Where-Object QuestId -eq $Selection.quest.QuestId)
 if($rows.Count -ne 1){return $false}
 foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Flags','ConsumeType','Cost')){if($rows[0].$key -cne $Selection.quest.$key){return $false}}
 return $true
}
