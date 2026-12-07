# No.6 only: expose its owned spot by moving the map camera. Saved swipes
# are reconciled by reading their destination and are never resent.
function Assert-FgoMaleCameraIntent($Pending){
 if($Pending.kind -cne 'mission-map-camera' -or $Pending.missionId -ne 80632006 -or $Pending.questId -ne 94162804 -or $Pending.spotId -ne 920603 -or $Pending.direction -notin @(-1,1)){throw 'Invalid saved mission camera profile'}
 foreach($k in @('Root','ListRoot','Map','Camera','CameraObject','Fsm')){if(-not $Pending.source.$k){throw 'Missing mission camera owner'}}
 if($Pending.source.WarId -ne 9206 -or $Pending.source.EventId -ne 80632 -or $Pending.source.CameraRect.Count -ne 4 -or -not $Pending.beforeButton.Address -or $Pending.beforeButton.Panel -ne $Pending.source.Viewport.Panel -or -not [double]::IsFinite([double]$Pending.beforeY) -or $Pending.beforeY -ne $Pending.beforeButton.Y){throw 'Invalid saved mission camera source'}
 $a=$Pending.action;$distance=($a.y2-$a.y)*$Pending.direction
 if($a.kind -cne 'swipe' -or $a.x -notin @(160,300,480,800,1000,1120) -or $a.x2 -ne $a.x -or $a.durationMs -ne 800 -or $a.y -ne $(if($Pending.direction -eq 1){180}else{580}) -or $distance -lt 160 -or $distance -gt 400 -or $a.y2 -lt 58 -or $a.y2 -gt 708){throw 'Invalid saved mission camera path'}
}


function Get-FgoMaleCameraPlan($Map,$Objective,$Ui){
 $selection=Get-FgoMaleMissionMapSelection $Map $Objective;$button=$selection.spot.Button
 if(-not $button -or -not $button.GeometrySupportsInput){throw 'Mission camera target has no owned geometry'}
 if($button.FullyVisible){return $null}
 if($Ui.Status -cne 'matched' -or $Ui.Scene -cne 'TerminalSceneComponent' -or $Ui.SceneRoot -ne $Map.Root -or $Ui.SceneState -cne 'Idle' -or $Ui.SceneChanging){throw 'Mission camera scene is not ready'}
 foreach($v in @($button.X,$button.Y,$button.Top,$button.Bottom,$Map.CameraRect[1])){if(-not [double]::IsFinite([double]$v)){throw 'Mission camera geometry is invalid'}}
 if($button.Left -lt 12 -or $button.Right -gt 1268 -or $Map.Viewport.Left -ne 0 -or $Map.Viewport.Top -ne 0 -or $Map.Viewport.Right -ne 1280 -or $Map.Viewport.Bottom -ne 720){throw 'Mission camera needs unsupported horizontal movement'}
 $down=$button.Top -lt 58;if(-not $down -and $button.Bottom -le 708){throw 'Mission camera target has unsupported clipping'}
 $distance=[int][Math]::Ceiling([Math]::Min(400,[Math]::Max(160,$(if($down){78-$button.Top}else{$button.Bottom-688}))))
 $y=if($down){180}else{580};$end=$y+$(if($down){$distance}else{-$distance});$top=[Math]::Min($y,$end);$bottom=[Math]::Max($y,$end);$x=$null
 foreach($candidate in @(160,300,480,800,1000,1120)){
  $covered=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $Map.Viewport.PanelDepth -and $_.Left -lt $candidate+12 -and $_.Right -gt $candidate-12 -and $_.Top -lt $bottom+12 -and $_.Bottom -gt $top-12}).Count
  $spot=@($Map.Spots|Where-Object {$_.Button -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.Button.Left -lt $candidate+12 -and $_.Button.Right -gt $candidate-12 -and $_.Button.Top -lt $bottom+12 -and $_.Button.Bottom -gt $top-12}).Count
  if(-not $covered -and -not $spot){$x=$candidate;break}
 }
 if($null -eq $x){throw 'No clear owned map drag path'}
 return @{kind='mission-map-camera';missionId=80632006;questId=94162804;spotId=920603;direction=$(if($down){1}else{-1});source=(Get-FgoMachineCameraSource $Map);beforeY=$button.Y;beforeButton=$button;action=@{kind='swipe';x=$x;y=$y;x2=$x;y2=$end;durationMs=800}}
}
function Complete-FgoMaleCameraPending($Context,$Expected,$Route,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 Assert-FgoMaleCameraIntent $Pending
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$stable=0;$last=$null
 do{
  $null=Assert-FgoMaleMissionRouteContext $Context $Expected $Route $CheckLimit
  $map=Read-FgoEventMap $Context $Expected.warId $CheckLimit;Assert-FgoMachineCameraOwner $Pending.source $map
  $selection=Get-FgoMaleMissionMapSelection $map $Route.objective;$b=$selection.spot.Button
  foreach($k in @('Address','Panel','X')){if(-not $Pending.beforeButton -or $Pending.beforeButton.$k -ne $b.$k){throw 'Mission camera target surface changed'}}
  $delta=$b.Y-$Pending.beforeY;$projected=($map.CameraRect[1]-$Pending.source.CameraRect[1])*720/$map.CameraRect[3]
  if([Math]::Abs($delta-$projected) -gt 0.75){throw 'Mission target movement disagrees with its camera'}
  $moved=$delta*$Pending.direction -ge 8;$key="$($map.CameraRect -join ',')/$($b.X)/$($b.Y)"
  if($moved -and $key -ceq $last){$stable++}elseif($moved){$stable=1}else{$stable=0};$last=$key
  if($stable -ge 2){& $Record 'mission-route-input-confirmed' @{kind='mission-map-camera';missionId=80632006;questId=94162804;proof='same-owned-map-camera-and-target-directional-movement-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 300
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Mission camera movement unconfirmed; no retry'
}
function Show-FgoMaleMissionSpot($Context,$Expected,$Route,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 for($i=0;$i -lt 3;$i++){
  $o=Assert-FgoMaleMissionRouteContext $Context $Expected $Route $CheckLimit
  $map=Read-FgoEventMap $Context $Expected.warId $CheckLimit;$plan=Get-FgoMaleCameraPlan $map $o (Read-FgoEventSnapshot $Context $CheckLimit)
  if(-not $plan){return}
  $fresh=Read-FgoEventMap $Context $Expected.warId $CheckLimit;Assert-FgoMachineCameraOwner $map $fresh
  $next=Get-FgoMaleCameraPlan $fresh $o (Read-FgoEventSnapshot $Context $CheckLimit);if(-not $next){return}
  foreach($k in @('direction','beforeY')){if($plan.$k -ne $next.$k){throw 'Mission camera target moved before input'}}
  foreach($k in @('x','y','x2','y2','durationMs')){if($plan.action.$k -ne $next.action.$k){throw 'Mission camera path changed before input'}}
  if(($map.CameraRect -join ',') -cne ($fresh.CameraRect -join ',')){throw 'Mission camera moved before input'}
  $null=Assert-FgoMaleMissionRouteContext $Context $Expected $Route $CheckLimit -SingleRead;Assert-FgoFlowInputTarget $Context
  if($Preview){return @{status='preview-camera';plan=$next;inputSent=0}}
  Assert-FgoMaleCameraIntent $next
  & $CheckLimit;& $Record 'mission-route-input-attempt' $next
  $body=@{target=@{deviceIds=@($Context.target.deviceId)};action=$next.action}|ConvertTo-Json -Depth 5
  $sent=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec 10)
  if($sent.Count -ne 1 -or $sent[0].outcome -cne 'success'){throw 'Mission camera swipe delivery is uncertain; no retry'}
  Complete-FgoMaleCameraPending $Context $Expected $Route $next $CheckLimit $Record
 }
 throw 'Mission camera move limit reached'
}

