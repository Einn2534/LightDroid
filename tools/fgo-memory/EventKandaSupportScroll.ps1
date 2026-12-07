# Keep Kanda's owned support-list drag path, but hold it across slow UI frames.
function Test-FgoKandaSupportScrollScope($Snapshot){
 return $Snapshot.status -ceq 'matched' -and $Snapshot.state -ceq 'WaitShowFriend' -and $Snapshot.versionCode -eq 503 -and $Snapshot.questId -eq 94163006 -and $Snapshot.questPhase -eq 1
}
function Assert-FgoKandaSupportScrollAction($Snapshot,$Action){
 foreach($key in @('x','y','x2','y2','durationMs','timeoutSeconds')){if($null -eq $Action.$key -or -not [double]::IsFinite([double]$Action.$key)){throw 'Invalid Kanda support drag number'}}
 $distance=[Math]::Abs($Action.y2-$Action.y)
 if(-not (Test-FgoKandaSupportScrollScope $Snapshot) -or $Action.kind -cne 'swipe' -or $Action.durationMs -ne 8000 -or $Action.timeoutSeconds -ne 60 -or $Action.x -lt 350 -or $Action.x -gt 800 -or $Action.x2 -ne $Action.x -or $distance -lt 200 -or $distance -gt 220 -or [Math]::Min($Action.y,$Action.y2) -le 184.5 -or [Math]::Max($Action.y,$Action.y2) -ge 698){throw 'Invalid Kanda support slow drag'}
}
function ConvertTo-FgoKandaSupportScrollPlan($Snapshot,$Plan){
 if(-not (Test-FgoKandaSupportScrollScope $Snapshot)){return $Plan}
 if($Plan.action.kind -cne 'swipe' -or $Plan.action.durationMs -ne 800 -or -not $Plan.anchor.identity){throw 'Kanda support drag has no verified original plan'}
 $copy=$Plan.Clone();$copy.action=$Plan.action.Clone();$copy.inputProfile='kanda-support-slow';$copy.action.durationMs=8000;$copy.action.timeoutSeconds=60
 Assert-FgoKandaSupportScrollAction $Snapshot $copy.action
 return $copy
}
