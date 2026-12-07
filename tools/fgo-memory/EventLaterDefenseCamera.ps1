function Assert-FgoLaterDefenseCameraIntent($Pending,$Route){
 $source=$Pending.source;$b=$Pending.beforeButton;$a=$Pending.action
 if($Pending.kind -cne 'later-defense-map-camera' -or $Pending.groupId -ne $Route.member.GroupId -or $Pending.questId -ne $Route.member.QuestId -or $Pending.spotId -ne $Route.member.SpotId -or $Pending.direction -notin @(-1,1) -or $source.WarId -ne 9206 -or $source.EventId -ne 80632 -or $source.CameraRect.Count -ne 4 -or -not $b.Address -or $b.Panel -ne $source.Viewport.Panel -or $Pending.beforeY -ne $b.Y -or -not [double]::IsFinite([double]$b.Y)){throw 'Invalid required defense camera owner'}
 foreach($key in @('Root','ListRoot','Map','Camera','CameraObject','Fsm','MapInfo','MapEntity')){if(-not $source.$key){throw 'Required defense camera source is incomplete'}}
 $distance=($a.y2-$a.y)*$Pending.direction
 if($a.kind -cne 'swipe' -or $a.x -notin @(160,300,480,800,1000,1120) -or $a.x2 -ne $a.x -or $a.durationMs -ne 800 -or $a.y -ne $(if($Pending.direction -eq 1){180}else{580}) -or $distance -lt 160 -or $distance -gt 400 -or $a.y2 -lt 58 -or $a.y2 -gt 708){throw 'Invalid required defense camera path'}
}
function Get-FgoLaterDefenseCameraPlan($Map,$Route,$Ui){
 $selection=Get-FgoLaterDefenseMapSelection $Map $Route;$b=$selection.spot.Button
 if(-not $b -or -not $b.GeometrySupportsInput){throw 'Required defense camera target geometry is unavailable'};if($b.FullyVisible){return $null}
 if($Ui.Status -cne 'matched' -or $Ui.SceneChanging -or $Ui.Scene -cne 'TerminalSceneComponent' -or $Ui.SceneState -cne 'Idle' -or $Ui.SceneRoot -ne $Map.Root){throw 'Required defense camera scene changed'}
 foreach($v in @($b.X,$b.Y,$b.Top,$b.Bottom,$Map.CameraRect[1])){if(-not [double]::IsFinite([double]$v)){throw 'Required defense camera geometry is invalid'}}
 if($b.Left -lt 0 -or $b.Right -gt 1280 -or $Map.Viewport.Left -ne 0 -or $Map.Viewport.Top -ne 0 -or $Map.Viewport.Right -ne 1280 -or $Map.Viewport.Bottom -ne 720){throw 'Required defense camera needs unsupported horizontal movement'}
 $down=$b.Top -lt 58;if(-not $down -and $b.Bottom -le 708){throw 'Required defense target has unsupported clipping'}
 $distance=[int][Math]::Ceiling([Math]::Min(400,[Math]::Max(160,$(if($down){78-$b.Top}else{$b.Bottom-688}))));$direction=if($down){1}else{-1};$y=if($down){180}else{580};$end=$y+$distance*$direction;$top=[Math]::Min($y,$end);$bottom=[Math]::Max($y,$end);$x=$null
 foreach($candidate in @(160,300,480,800,1000,1120)){
  $widgets=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $Map.Viewport.PanelDepth -and $_.Left -lt $candidate+12 -and $_.Right -gt $candidate-12 -and $_.Top -lt $bottom+12 -and $_.Bottom -gt $top-12}).Count
  $spots=@($Map.Spots|Where-Object {$_.Button -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.Button.Left -lt $candidate+12 -and $_.Button.Right -gt $candidate-12 -and $_.Button.Top -lt $bottom+12 -and $_.Button.Bottom -gt $top-12}).Count
  if(-not $widgets -and -not $spots){$x=$candidate;break}
 }
 if($null -eq $x){throw 'No clear required defense camera path'}
 $plan=@{kind='later-defense-map-camera';groupId=$Route.member.GroupId;questId=$Route.member.QuestId;spotId=$Route.member.SpotId;direction=$direction;source=(Get-FgoMachineCameraSource $Map);beforeY=$b.Y;beforeButton=$b;action=@{kind='swipe';x=$x;y=$y;x2=$x;y2=$end;durationMs=800}};Assert-FgoLaterDefenseCameraIntent $plan $Route;return $plan
}
function Complete-FgoLaterDefenseCamera($Flow,$Expected,$Route,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 Assert-FgoLaterDefenseCameraIntent $Pending $Route;$until=[DateTimeOffset]::UtcNow.AddSeconds(30);$stable=0;$last=$null
 do{
  $null=Assert-FgoLaterDefenseRouteContext $Flow $Expected $Route $CheckLimit;$map=Read-FgoEventMap $Flow 9206 $CheckLimit;Assert-FgoMachineCameraOwner $Pending.source $map;$s=Get-FgoLaterDefenseMapSelection $map $Route;$b=$s.spot.Button
  foreach($key in @('Address','Panel','X','Width','Height','Depth','PanelDepth','Type','Text','GeometrySupportsInput')){if($Pending.beforeButton.$key -cne $b.$key){throw 'Required defense camera surface changed'}}
  $delta=$b.Y-$Pending.beforeY;$projected=($map.CameraRect[1]-$Pending.source.CameraRect[1])*720/$map.CameraRect[3];if([Math]::Abs($delta-$projected) -gt 0.75){throw 'Required defense camera projection disagrees'}
  $key="$($map.CameraRect -join ',')/$($b.Y)";$moved=$delta*$Pending.direction -ge 8
  if($moved -and $key -ceq $last){$stable++}elseif($moved){$stable=1}else{$stable=0};$last=$key
  if($stable -ge 2){& $Record 'later-defense-route-confirmed' @{kind='later-defense-map-camera';groupId=$Route.member.GroupId;questId=$Route.member.QuestId;proof='same-owned-later-defense-camera-direction-and-projection-twice';inputSent=0};return};Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Required defense camera movement is unconfirmed; no retry'
}
function Show-FgoLaterDefenseSpot($Flow,$Expected,$Route,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview,[scriptblock]$HandleNotice){
 $noticeCount=0
 for($move=0;$move -lt 6;$move++){
  $null=Assert-FgoLaterDefenseRouteContext $Flow $Expected $Route $CheckLimit;$map=Read-FgoEventMap $Flow 9206 $CheckLimit;$screen=Read-FgoEventSnapshot $Flow $CheckLimit
  if($notice=Get-FgoCommonNotice $screen){
   if($Preview){return @{status='preview-notice';notice=$notice;inputSent=0}}
   if(-not $HandleNotice -or $noticeCount++ -ge 12){throw 'Required defense map needs a supported notice handler'}
   & $HandleNotice $notice;$move--;continue
  }
  $plan=Get-FgoLaterDefenseCameraPlan $map $Route $screen;if(-not $plan){return}
  $null=Assert-FgoLaterDefenseRouteContext $Flow $Expected $Route $CheckLimit -SingleRead;$fresh=$Flow.reader.ReadEventMap(9206);Assert-FgoMachineCameraOwner $map $fresh;$next=Get-FgoLaterDefenseCameraPlan $fresh $Route (Read-FgoFlowSnapshot $Flow)
  if(-not $next -or ($map.CameraRect -join ',') -cne ($fresh.CameraRect -join ',')){throw 'Required defense camera moved before input'}
  foreach($key in @('direction','beforeY')){if($plan.$key -ne $next.$key){throw 'Required defense camera target moved before input'}};foreach($key in @('x','y','x2','y2','durationMs')){if($plan.action.$key -ne $next.action.$key){throw 'Required defense camera path changed before input'}}
  Assert-FgoFlowInputTarget $Flow;if($Preview){return @{status='preview-camera';plan=$next;inputSent=0}}
  & $CheckLimit;& $Record 'later-defense-route-input-attempt' $next;$body=@{target=@{deviceIds=@($Flow.target.deviceId)};action=$next.action}|ConvertTo-Json -Depth 5
  $sent=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec 10)
  if($sent.Count -ne 1 -or $sent[0].deviceId -cne $Flow.target.deviceId -or $sent[0].outcome -cne 'success'){throw 'Required defense camera delivery is uncertain; no retry'}
  Complete-FgoLaterDefenseCamera $Flow $Expected $Route $next $CheckLimit $Record
 }
 $map=Read-FgoEventMap $Flow 9206 $CheckLimit;$s=Get-FgoLaterDefenseMapSelection $map $Route;if($s.spot.Button.FullyVisible){return};throw 'Required defense camera move limit reached'
}

