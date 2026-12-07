# Kanda on the second map overshot after an ordinary short swipe. Keep the
# same registered swipe backend, with a smaller displacement and lower speed.
function Test-FgoSecondStageSlowCameraScope($Pending){
 $q=$Pending.selection.quest;$s=$Pending.selection.spot;$map=$Pending.source
 return $Pending.kind -ceq 'main-map-camera' -and $map.MapId -eq 9207 -and $map.WarId -eq 9206 -and $map.EventId -eq 80632 -and $q.QuestId -eq 94163006 -and $q.WarId -eq 9206 -and $q.Phase -eq 0 -and $q.PhaseCount -eq 1 -and $q.Type -eq 1 -and $q.AfterClear -eq 1 -and $q.Cost -eq 5 -and $q.ConsumeType -eq 1 -and $q.Flags -eq 0 -and $s.SpotId -eq 920634 -and -not $Pending.occlusion -and $Pending.axis -cne 'x'
}
function Assert-FgoSecondStageSlowCameraIntent($Pending){
 if($Pending.inputProfile -cne 'second-stage-slow-kanda' -or -not (Test-FgoSecondStageSlowCameraScope $Pending)){throw 'Unsupported second-stage slow camera scope'}
 $a=$Pending.action;$start=if($Pending.direction -eq 1){180}else{500};$end=$start+$Pending.direction*64
 if($a.kind -cne 'swipe' -or $a.x -notin @(Get-FgoMainMapVerticalColumns) -or $a.x2 -ne $a.x -or $a.y -ne $start -or $a.y2 -ne $end -or $a.durationMs -ne 8000 -or $a.timeoutSeconds -ne 60){throw 'Invalid second-stage slow camera path'}
}
function ConvertTo-FgoSecondStageSlowCameraPlan($Pending){
 if($Pending.inputProfile){Assert-FgoSecondStageSlowCameraIntent $Pending;return $Pending}
 if(-not (Test-FgoSecondStageSlowCameraScope $Pending)){return $Pending}
 Assert-FgoMainMapCameraIntent $Pending
 $copy=$Pending.Clone();$copy.inputProfile='second-stage-slow-kanda';$copy.action=$Pending.action.Clone();$copy.action.y=if($copy.direction -eq 1){180}else{500};$copy.action.y2=$copy.action.y+$copy.direction*64;$copy.action.durationMs=8000;$copy.action.timeoutSeconds=60
 # The new path must be wholly inside the path already inspected for widgets
 # and spots. Never extend a gesture into a region that was not checked.
 $oldTop=[Math]::Min($Pending.action.y,$Pending.action.y2);$oldBottom=[Math]::Max($Pending.action.y,$Pending.action.y2);$newTop=[Math]::Min($copy.action.y,$copy.action.y2);$newBottom=[Math]::Max($copy.action.y,$copy.action.y2)
 if($newTop -lt $oldTop -or $newBottom -gt $oldBottom){throw 'Slow camera path is outside the inspected clear region'}
 Assert-FgoMainMapCameraIntent $copy;return $copy
}
function Read-FgoSecondStageSlowCameraMap($Context,$Expected,$Pending,[DateTimeOffset]$Until,[scriptblock]$CheckLimit){
 Assert-FgoMainMapCameraIntent $Pending
 if($Pending.inputProfile -cne 'second-stage-slow-kanda'){throw 'Slow camera wait requires its specific profile'}
 $hadNonReady=$false
 do{
  & $CheckLimit;Assert-FgoEventMapRuntime $Context
  # Wait on a valid native non-ready snapshot, never on an exception. The
  # legacy wrapper's independent 30-second deadline must not cut this short.
  $map=$Context.reader.ReadEventMap([int]$Expected.warId)
  if($map.InputEnabled -or $map.ListInputEnabled){return @{map=$map;hadNonReady=$hadNonReady}}
  $hadNonReady=$true
  foreach($key in @('Root','ListRoot','Map','WarId','EventId','MapId','LayerId','MapInfo','MapEntity','Camera','CameraObject','Fsm')){
   if(-not $Pending.source.$key -or $map.$key -ne $Pending.source.$key){throw "Slow camera wait owner changed: $key"}
  }
  if($map.State -cne 'Map Touch Enable'){throw 'Unsupported state during slow camera wait'}
  if([DateTimeOffset]::UtcNow -ge $Until){throw 'Slow map camera did not settle; no retry'}
  Start-Sleep -Milliseconds 250
 }while($true)
}
