# No.8's result can close before its reward scene departs. Confirm the owned
# terminal destination before allowing another mission-list/filter pass.
function Read-FgoKingMissionReceiptState($Context,$Expected,[ulong]$Owner){
 Assert-FgoEventMapRuntime $Context
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or -not $Owner){throw 'Unsupported king receipt event or owner'}
 Assert-FgoEventTarget ($Context.reader.ReadEventTarget(9206,80632)) $Expected
 $mission=$Context.reader.ReadEventMissionProgress(80632,80632008);Assert-FgoMissionReceived $mission $Expected 80632008 $Owner
 $objective=$Context.reader.ReadEventKingMissionObjective(9206,80632,94162806)
 if($objective.Owner -ne $Owner -or $objective.MissionId -ne 80632008 -or $objective.QuestId -ne 94162806 -or $objective.GateQuestId -ne 94162311 -or $objective.Target -ne 5 -or $objective.Count -ne 5 -or -not $objective.CounterPresent -or -not $objective.UserCounter -or -not $objective.GateEntity){throw 'King receipt lacks its completed native objective'}
 $quest=$Context.reader.ReadEventProgress(94162806);$gate=$Context.reader.ReadEventProgress(94162311);$release=$Context.reader.ReadEventProgress(94162310)
 if($quest.Owner -ne $Owner -or $quest.QuestId -ne 94162806 -or $quest.Phase -ne 1 -or $quest.ClearCount -ne 5 -or $quest.ChallengeCount -ne 5 -or $quest.Status -ne 0 -or -not $quest.Entity -or
  $gate.Owner -ne $Owner -or $gate.QuestId -ne 94162311 -or $gate.Phase -ne 0 -or $gate.ClearCount -ne 0 -or $gate.ChallengeCount -ne 0 -or $gate.Status -ne 0 -or
  $release.Owner -ne $Owner -or $release.QuestId -ne 94162310 -or $release.Phase -ne 5 -or $release.ClearCount -ne 1 -or $release.ChallengeCount -ne 5 -or $release.Status -ne 0){throw 'King receipt quest/release progress changed'}
 return @{mission=$mission;objective=$objective;quest=$quest;gate=$gate;release=$release}
}
function Complete-FgoKingMissionTerminalReceipt {
 param($Context,$Expected,$Mission,[ulong]$Owner,$ClosePending,[ulong]$CommonClass,[scriptblock]$CheckLimit={},[scriptblock]$Record)
 if($Mission.Id -ne 80632008 -or $Mission.EventId -ne 80632 -or $Mission.Number -ne 8 -or $Mission.Status -ne 3 -or $Mission.Target -ne 5 -or $Mission.Progress -ne 5 -or -not $Mission.Root -or -not $Mission.Manager -or -not $Mission.Entity){throw 'King receipt has no supported saved claim'}
 & $CheckLimit;$kingReceiptBefore=Read-FgoKingMissionReceiptState $Context $Expected $Owner
 $kingReceiptContext=$Context;$kingReceiptExpected=$Expected;$kingReceiptOwner=$Owner;$kingReceiptRecord=$Record;$kingReceiptLimit=$CheckLimit
 Complete-FgoEventMissionTerminalReceipt $Context $Expected $Mission $Owner $ClosePending $CommonClass $CheckLimit {
  param($name,$data)
  & $kingReceiptLimit
  $current=Read-FgoKingMissionReceiptState $kingReceiptContext $kingReceiptExpected $kingReceiptOwner
  foreach($key in @('Owner','Entity','Id','EventId','Status')){if($current.mission.$key -ne $kingReceiptBefore.mission.$key){throw 'King received-user record changed during terminal return'}}
  foreach($key in @('Condition','Detail','QuestEntity','SpotEntity','UserCounter','GateEntity','Count')){if($current.objective.$key -ne $kingReceiptBefore.objective.$key){throw 'King objective changed during terminal return'}}
  $map=$kingReceiptContext.reader.ReadEventMap(9206)
  if($map.Root -ne $data.root -or $map.WarId -ne 9206 -or $map.EventId -ne 80632){throw 'King receipt returned to another map'}
  if($map.ListInputEnabled){
   $terminal=$kingReceiptContext.reader.ReadEventMapQuestList()
   if(-not $terminal.Terminal.InputEnabled -or $terminal.Terminal.Root -ne $map.Root -or $terminal.Terminal.ListRoot -ne $map.ListRoot -or $terminal.WarId -ne 9206 -or $terminal.EventId -ne 80632){throw 'King receipt list is no longer owned'}
   $gates=@($terminal.Quests|Where-Object QuestId -eq 94162311)
  }elseif($map.InputEnabled){$gates=@($map.Spots|Where-Object {$_.SpotId -eq 920600 -and $_.LayerId -eq $map.LayerId -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.State -ceq 'StateMapMain'}|ForEach-Object {$_.Quests}|Where-Object QuestId -eq 94162311)}else{throw 'King receipt destination is not accepting input'}
  if($gates.Count -ne 1){throw 'King receipt lacks its unique unlocked eleventh act'};$gate=$gates[0]
  if($gate.Row.Entity -ne $current.objective.GateEntity -or $gate.WarId -ne 9206 -or $gate.Phase -ne 0 -or $gate.PhaseCount -ne 3 -or $gate.Type -ne 1 -or $gate.AfterClear -ne 1 -or $gate.TouchType -ne 1 -or $gate.DisplayType -ne 1 -or $gate.Flags -ne 2 -or $gate.ConsumeType -ne 1 -or $gate.Cost -ne 0){throw 'King receipt gate is not the supported unlocked eleventh act'}
  $scene=$kingReceiptContext.reader.ReadScene()
  if($scene.SceneChanging -or $scene.Scene -cne 'TerminalSceneComponent' -or $scene.SceneState -cne 'Idle' -or $scene.SceneRoot -ne $map.Root){throw 'King receipt destination changed before confirmation'}
  & $kingReceiptRecord $name $data
 }
}
