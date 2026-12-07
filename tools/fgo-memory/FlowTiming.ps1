function Start-FgoFlowLap($Timing,[string]$Key,[string]$Label,[string]$Parent=''){
 if(-not $Timing){return}
 if($Timing.active.Contains($Key)){throw "Lap already running: $Key"}
 $Timing.active[$Key]=@{key=$Key;label=$Label;parent=$Parent;startSeconds=$Timing.timer.Elapsed.TotalSeconds}
}
function Complete-FgoFlowLap($Timing,[string]$Key,[string]$Status='completed',$Data=$null){
 if(-not $Timing){return}
 if(-not $Timing.active.Contains($Key)){throw "Lap was not started: $Key"}
 $lap=$Timing.active[$Key];$end=$Timing.timer.Elapsed.TotalSeconds
 $lap.endSeconds=[Math]::Round($end,3);$lap.seconds=if($Status -eq 'skipped'){0.0}else{[Math]::Round($end-$lap.startSeconds,3)}
 $lap.startSeconds=[Math]::Round($lap.startSeconds,3);$lap.status=$Status;$lap.data=$Data
 $Timing.laps.Add($lap);$Timing.active.Remove($Key)
 $lap|ConvertTo-Json -Depth 7 -Compress|Add-Content -LiteralPath $Timing.path -Encoding utf8
 Write-Host ('[lap] {0}: {1:F3}s ({2})' -f $lap.label,$lap.seconds,$Status)
}
