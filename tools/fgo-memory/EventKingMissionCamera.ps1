# No.8 only: expose its owned spot by moving the map camera. Saved swipes
# are reconciled by reading their destination and are never resent.
function Get-FgoKingMapVerticalColumns {
 $original=@(160,300,480,800,1000,1120)
 return $original+@(20..1260|Where-Object {$_%20 -eq 0 -and $_ -notin $original})
}
function Assert-FgoKingCameraIntent($Pending){
 if($Pending.occlusion){Assert-FgoKingMissionStatusOcclusion $Pending}elseif($Pending.beforeButton.FullyVisible){throw 'Visible king camera target needs an owned occlusion proof'}
 if($Pending.kind -cne 'mission-map-camera' -or $Pending.missionId -ne 80632008 -or $Pending.questId -ne 94162806 -or $Pending.spotId -ne 920613 -or $Pending.direction -notin @(-1,1)){throw 'Invalid saved mission camera profile'}
 foreach($k in @('Root','ListRoot','Map','Camera','CameraObject','Fsm')){if(-not $Pending.source.$k){throw 'Missing mission camera owner'}}
 if($Pending.source.WarId -ne 9206 -or $Pending.source.EventId -ne 80632 -or $Pending.source.CameraRect.Count -ne 4 -or -not $Pending.beforeButton.Address -or $Pending.beforeButton.Panel -ne $Pending.source.Viewport.Panel -or -not [double]::IsFinite([double]$Pending.beforeY) -or $Pending.beforeY -ne $Pending.beforeButton.Y){throw 'Invalid saved mission camera source'}
 $a=$Pending.action
 if($Pending.axis -and $Pending.axis -cnotin @('x','y')){throw 'Invalid saved mission camera axis'}
 if($Pending.axis -ceq 'x'){
  if(-not [double]::IsFinite([double]$Pending.beforeX) -or $Pending.beforeX -ne $Pending.beforeButton.X){throw 'Invalid saved horizontal mission target'}
  $distance=($a.x2-$a.x)*$Pending.direction
  if($a.kind -cne 'swipe' -or $a.y -notin @(140,180,260,380,500) -or $a.y2 -ne $a.y -or $a.durationMs -ne 800 -or $a.x -ne $(if($Pending.direction -eq 1){300}else{980}) -or $distance -lt 160 -or $distance -gt 400 -or $a.x2 -lt 12 -or $a.x2 -gt 1268 -or $(if($Pending.direction -eq 1){$Pending.beforeButton.Left -ge 12}else{$Pending.beforeButton.Right -le 1268})){throw 'Invalid saved horizontal mission camera path'}
  return
 }
 $distance=($a.y2-$a.y)*$Pending.direction
 if($a.kind -cne 'swipe' -or $a.x -notin @(Get-FgoKingMapVerticalColumns) -or $a.x2 -ne $a.x -or $a.durationMs -ne 800 -or $a.y -ne $(if($Pending.direction -eq 1){180}else{580}) -or $distance -lt 160 -or $distance -gt 400 -or $a.y2 -lt 58 -or $a.y2 -gt 708){throw 'Invalid saved mission camera path'}
}

function Assert-FgoKingCameraOwner($Before,$After,[string]$Axis='y'){
 if($Axis -ceq 'x'){
  if($Before.CameraRect.Count -ne 4 -or $After.CameraRect.Count -ne 4 -or $Before.CameraRect[1] -ne $After.CameraRect[1]){throw 'Mission camera moved on the other axis'}
  $aligned=@{};foreach($k in $Before.Keys){$aligned[$k]=$Before[$k]};$aligned.CameraRect=@($Before.CameraRect);$aligned.CameraRect[0]=$After.CameraRect[0]
  Assert-FgoMachineCameraOwner $aligned $After
 }elseif($Axis -ceq 'y'){Assert-FgoMachineCameraOwner $Before $After}else{throw 'Invalid mission camera axis'}
}
function Test-FgoKingCameraPath($Map,$Ui,$Left,$Top,$Right,$Bottom){
 $covered=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $Map.Viewport.PanelDepth -and $_.Left -lt $Right+12 -and $_.Right -gt $Left-12 -and $_.Top -lt $Bottom+12 -and $_.Bottom -gt $Top-12}).Count
 $spots=@($Map.Spots|Where-Object {$_.Button -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.Button.Left -lt $Right+12 -and $_.Button.Right -gt $Left-12 -and $_.Button.Top -lt $Bottom+12 -and $_.Button.Bottom -gt $Top-12}).Count
 return -not ($covered -or $spots)
}

function Get-FgoKingCameraPlan($Map,$Objective,$Ui){
 $selection=Get-FgoKingMissionMapSelection $Map $Objective;$button=$selection.spot.Button
 if(-not $button -or -not $button.GeometrySupportsInput){throw 'Mission camera target has no owned geometry'}
 if($button.FullyVisible){return $null}
 if($Ui.Status -cne 'matched' -or $Ui.Scene -cne 'TerminalSceneComponent' -or $Ui.SceneRoot -ne $Map.Root -or $Ui.SceneState -cne 'Idle' -or $Ui.SceneChanging){throw 'Mission camera scene is not ready'}
 foreach($v in @($button.X,$button.Y,$button.Left,$button.Right,$button.Top,$button.Bottom)+@($Map.CameraRect)){if(-not [double]::IsFinite([double]$v)){throw 'Mission camera geometry is invalid'}}
 if($Map.CameraRect.Count -ne 4 -or $Map.CameraRect[2] -le 0 -or $Map.CameraRect[3] -le 0 -or $Map.Viewport.Left -ne 0 -or $Map.Viewport.Top -ne 0 -or $Map.Viewport.Right -ne 1280 -or $Map.Viewport.Bottom -ne 720){throw 'Mission camera viewport is unsupported'}
 if($button.Left -lt 12 -or $button.Right -gt 1268){
  $direction=if($button.Left -lt 12){1}else{-1}
  if($button.Right-$button.Left -gt 1256){throw 'Mission camera target is wider than the viewport'}
  $distance=[int][Math]::Ceiling([Math]::Min(400,[Math]::Max(160,$(if($direction -eq 1){28-$button.Left}else{$button.Right-1252}))))
  $x=if($direction -eq 1){300}else{980};$end=$x+$direction*$distance;$y=$null
  foreach($candidate in @(180,140,260,380,500)){if(Test-FgoKingCameraPath $Map $Ui ([Math]::Min($x,$end)) $candidate ([Math]::Max($x,$end)) $candidate){$y=$candidate;break}}
  if($null -eq $y){throw 'No clear owned horizontal map drag path'}
  $plan=@{kind='mission-map-camera';missionId=80632008;questId=94162806;spotId=920613;axis='x';direction=$direction;source=(Get-FgoMachineCameraSource $Map);beforeX=$button.X;beforeY=$button.Y;beforeButton=$button;action=@{kind='swipe';x=$x;y=$y;x2=$end;y2=$y;durationMs=800}}
  Assert-FgoKingCameraIntent $plan;return $plan
 }
 $down=$button.Top -lt 58;if(-not $down -and $button.Bottom -le 708){throw 'Mission camera target has unsupported clipping'}
 $distance=[int][Math]::Ceiling([Math]::Min(400,[Math]::Max(160,$(if($down){78-$button.Top}else{$button.Bottom-688}))))
 $y=if($down){180}else{580};$end=$y+$(if($down){$distance}else{-$distance});$top=[Math]::Min($y,$end);$bottom=[Math]::Max($y,$end);$x=$null
 foreach($candidate in @(Get-FgoKingMapVerticalColumns)){
  $covered=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $Map.Viewport.PanelDepth -and $_.Left -lt $candidate+12 -and $_.Right -gt $candidate-12 -and $_.Top -lt $bottom+12 -and $_.Bottom -gt $top-12}).Count
  $spot=@($Map.Spots|Where-Object {$_.Button -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.Button.Left -lt $candidate+12 -and $_.Button.Right -gt $candidate-12 -and $_.Button.Top -lt $bottom+12 -and $_.Button.Bottom -gt $top-12}).Count
  if(-not $covered -and -not $spot){$x=$candidate;break}
 }
 if($null -eq $x){throw 'No clear owned map drag path'}
 return @{kind='mission-map-camera';missionId=80632008;questId=94162806;spotId=920613;direction=$(if($down){1}else{-1});source=(Get-FgoMachineCameraSource $Map);beforeY=$button.Y;beforeButton=$button;action=@{kind='swipe';x=$x;y=$y;x2=$x;y2=$end;durationMs=800}}
}
function Complete-FgoKingCameraPending($Context,$Expected,$Route,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 Assert-FgoKingCameraIntent $Pending
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$stable=0;$last=$null
 do{
  $null=Assert-FgoKingMissionRouteContext $Context $Expected $Route $CheckLimit
  $axis=if($Pending.axis -ceq 'x'){'x'}else{'y'}
  $map=Read-FgoEventMap $Context $Expected.warId $CheckLimit;Assert-FgoKingCameraOwner $Pending.source $map $axis
  $selection=Get-FgoKingMissionMapSelection $map $Route.objective;$b=$selection.spot.Button
  foreach($k in @('Address','Panel','Type','Text','Width','Height','Depth','PanelDepth','GeometrySupportsInput')){if(-not $Pending.beforeButton -or $Pending.beforeButton.$k -cne $b.$k){throw 'Mission camera target surface changed'}}
  if($axis -ceq 'x'){
   if($Pending.beforeButton.Y -ne $b.Y){throw 'Mission camera target moved on the other axis'}
   $delta=$b.X-$Pending.beforeX;$projected=-($map.CameraRect[0]-$Pending.source.CameraRect[0])*1280/$map.CameraRect[2]
  }else{
   if($Pending.beforeButton.X -ne $b.X){throw 'Mission camera target moved on the other axis'}
   $delta=$b.Y-$Pending.beforeY;$projected=($map.CameraRect[1]-$Pending.source.CameraRect[1])*720/$map.CameraRect[3]
  }
  if([Math]::Abs($delta-$projected) -gt 0.75){throw 'Mission target movement disagrees with its camera'}
  $moved=$delta*$Pending.direction -ge 8;$key="$($map.CameraRect -join ',')/$($b.X)/$($b.Y)"
  if($moved -and $key -ceq $last){$stable++}elseif($moved){$stable=1}else{$stable=0};$last=$key
  if($stable -ge 2){& $Record 'mission-route-input-confirmed' @{kind='mission-map-camera';missionId=80632008;questId=94162806;proof='same-owned-map-camera-and-target-directional-movement-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 300
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Mission camera movement unconfirmed; no retry'
}
function Show-FgoKingMissionSpot($Context,$Expected,$Route,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 for($i=0;$i -lt 6;$i++){
  $o=Assert-FgoKingMissionRouteContext $Context $Expected $Route $CheckLimit
  $map=Read-FgoEventMap $Context $Expected.warId $CheckLimit;$plan=Get-FgoKingCameraPlan $map $o (Read-FgoEventSnapshot $Context $CheckLimit)
  if(-not $plan){$plan=Get-FgoKingMissionStatusCameraPlan $Context $map $o (Read-FgoEventSnapshot $Context $CheckLimit)}
  if(-not $plan){return}
  $null=Assert-FgoKingMissionRouteContext $Context $Expected $Route $CheckLimit -SingleRead
  $fresh=$Context.reader.ReadEventMap([int]$Expected.warId);Assert-FgoMachineCameraOwner $map $fresh
  $finalUi=$Context.reader.Read();$next=Get-FgoKingCameraPlan $fresh $o $finalUi;if(-not $next){$next=Get-FgoKingMissionStatusCameraPlan $Context $fresh $o $finalUi};if(-not $next){return}
  Assert-FgoKingMissionStatusPlanSame $plan $next
  foreach($k in @('axis','direction','beforeX','beforeY')){if($plan.$k -cne $next.$k){throw 'Mission camera target moved before input'}}
  foreach($k in @('Address','Panel','X','Y','Left','Top','Right','Bottom','Width','Height','Depth','PanelDepth','Type','Text','GeometrySupportsInput')){if($plan.beforeButton.$k -cne $next.beforeButton.$k){throw 'Mission camera target changed before input'}}
  foreach($k in @('x','y','x2','y2','durationMs')){if($plan.action.$k -ne $next.action.$k){throw 'Mission camera path changed before input'}}
  if(($map.CameraRect -join ',') -cne ($fresh.CameraRect -join ',')){throw 'Mission camera moved before input'}
  Assert-FgoFlowInputTarget $Context
  if($Preview){return @{status='preview-camera';plan=$next;inputSent=0}}
  Assert-FgoKingCameraIntent $next
  & $CheckLimit;& $Record 'mission-route-input-attempt' $next
  $body=@{target=@{deviceIds=@($Context.target.deviceId)};action=$next.action}|ConvertTo-Json -Depth 5
  $sent=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec 10)
  if($sent.Count -ne 1 -or $sent[0].deviceId -cne $Context.target.deviceId -or $sent[0].outcome -cne 'success'){throw 'Mission camera swipe delivery is uncertain; no retry'}
  Complete-FgoKingCameraPending $Context $Expected $Route $next $CheckLimit $Record
 }
 $null=Assert-FgoKingMissionRouteContext $Context $Expected $Route $CheckLimit
 $map=Read-FgoEventMap $Context $Expected.warId $CheckLimit;Assert-FgoKingCameraOwner $next.source $map $(if($next.axis -ceq 'x'){'x'}else{'y'})
 $selection=Get-FgoKingMissionMapSelection $map $Route.objective
 if($selection.spot.Button.FullyVisible){return}
 throw 'Mission camera move limit reached'
}

