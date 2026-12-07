# Map-only main progression. Reuses the verified camera owner/projection
# checks; the mission No.5 route and legacy list navigation remain separate.
. (Join-Path $PSScriptRoot 'EventSecondStageSlowCamera.ps1')
function Get-FgoMainMapVerticalColumns {
 $original=@(160,300,480,800,1000,1120)
 return $original+@(20..1260|Where-Object {$_%20 -eq 0 -and $_ -notin $original})
}
function Get-FgoMainMapHorizontalRows {
 $original=@(180,140,260,380,500)
 return $original+@(80..680|Where-Object {$_%20 -eq 0 -and $_ -notin $original})
}
function Assert-FgoMainMapCameraIntent($Pending){
 $s=$Pending.selection;$q=$s.quest;$b=$s.spot.Button;$a=$Pending.action
 if($Pending.kind -cne 'main-map-camera' -or $Pending.target.versionCode -ne 503 -or $Pending.source.WarId -ne 9206 -or $Pending.source.EventId -ne 80632 -or
  $q.WarId -ne 9206 -or $q.Type -ne 1 -or $q.AfterClear -notin @(1,5) -or $q.Phase -lt 0 -or $q.Phase -ge $q.PhaseCount -or ($q.Flags -band 16396) -ne 0 -or
  $s.spot.LayerId -ne $Pending.source.LayerId -or $s.spot.State -cne 'StateMapMain' -or -not $s.spot.Next -or $s.spot.TouchType -ne 1 -or $s.spot.DisplayType -ne 1 -or
  ($s.locked -and ($q.TouchType -ne 0 -or $q.DisplayType -ne 2)) -or (-not $s.locked -and ($q.TouchType -ne 1 -or $q.DisplayType -ne 1)) -or
  $Pending.direction -notin @(-1,1) -or $Pending.beforeY -ne $b.Y -or -not [double]::IsFinite([double]$Pending.beforeY) -or -not $b.GeometrySupportsInput -or $b.Panel -ne $Pending.source.Viewport.Panel -or $Pending.source.CameraRect.Count -ne 4){throw 'Invalid main map camera profile'}
 foreach($k in @('Root','ListRoot','Map','Camera','CameraObject','Fsm','MapInfo','MapEntity')){if(-not $Pending.source.$k){throw 'Missing main map camera owner'}}
 foreach($k in @('Address','Info','Entity','StateManager','StateMachine','CurrentState','ClickRoot','SpotId')){if(-not $s.spot.$k){throw 'Missing main map target owner'}}
 if(-not $q.Row.Info -or -not $q.Row.Entity -or -not $b.Address){throw 'Missing main map target'}
 if($Pending.occlusion){Assert-FgoMainMapBannerOcclusion $Pending}elseif($b.FullyVisible){throw 'Missing offscreen main map target'}
 if($Pending.axis -and $Pending.axis -cnotin @('x','y')){throw 'Invalid main map camera axis'}
 if($Pending.inputProfile){Assert-FgoSecondStageSlowCameraIntent $Pending}
 elseif($Pending.axis -ceq 'x'){
  $distance=($a.x2-$a.x)*$Pending.direction
  if($Pending.occlusion -or -not [double]::IsFinite([double]$Pending.beforeX) -or $Pending.beforeX -ne $b.X -or $a.kind -cne 'swipe' -or $a.y -notin @(Get-FgoMainMapHorizontalRows) -or $a.y2 -ne $a.y -or $a.durationMs -ne 800 -or $a.x -ne $(if($Pending.direction -eq 1){300}else{980}) -or $distance -lt 160 -or $distance -gt 400 -or $a.x2 -lt 12 -or $a.x2 -gt 1268 -or $(if($Pending.direction -eq 1){$b.Left -ge 12}else{$b.Right -le 1268})){throw 'Invalid horizontal main map camera path'}
 }else{
  $distance=($a.y2-$a.y)*$Pending.direction
  if($a.kind -cne 'swipe' -or $a.x -notin @(Get-FgoMainMapVerticalColumns) -or $a.x2 -ne $a.x -or $a.durationMs -ne 800 -or $a.y -ne $(if($Pending.direction -eq 1){180}else{580}) -or $distance -lt 160 -or $distance -gt 400 -or $a.y2 -lt 58 -or $a.y2 -gt 708){throw 'Invalid main map camera path'}
 }
 Assert-FgoEventUnclearedProgress $q $Pending.progress
 if($Pending.progress.ClearCount -ne 0 -or $Pending.progress.Status -ne 0 -or $Pending.progress.ChallengeCount -ne $q.Phase){throw 'Main map target has an incomplete or concluded attempt'}
}
function Get-FgoMainMapCameraPlan($Map,$Ui,$Progress,$Target){
 if($Target.versionCode -ne 503 -or $Map.WarId -ne 9206 -or $Map.EventId -ne 80632){throw 'Unsupported main map camera runtime'}
 $selection=Get-FgoEventMapSelection $Map -IncludeLocked
 if(-not $selection){throw 'No owned main map camera target'}
 $button=$selection.spot.Button
 if(-not $button -or -not $button.GeometrySupportsInput){throw 'Main map camera target has no owned geometry'}
 if($button.FullyVisible){return $null}
 if($Ui.Status -cne 'matched' -or $Ui.Scene -cne 'TerminalSceneComponent' -or $Ui.SceneRoot -ne $Map.Root -or $Ui.SceneState -cne 'Idle' -or $Ui.SceneChanging){throw 'Main map camera scene is not ready'}
 foreach($v in @($button.X,$button.Y,$button.Left,$button.Right,$button.Top,$button.Bottom)+@($Map.CameraRect)){if(-not [double]::IsFinite([double]$v)){throw 'Main map camera geometry is invalid'}}
 if($Map.CameraRect.Count -ne 4 -or $Map.CameraRect[2] -le 0 -or $Map.CameraRect[3] -le 0 -or $Map.Viewport.Left -ne 0 -or $Map.Viewport.Top -ne 0 -or $Map.Viewport.Right -ne 1280 -or $Map.Viewport.Bottom -ne 720){throw 'Main map camera viewport is unsupported'}
 $axis='y';$direction=0;$action=$null
 if($button.Left -lt 12 -or $button.Right -gt 1268){
  if($button.Right-$button.Left -gt 1256){throw 'Main map camera target is too wide'}
  $axis='x';$direction=if($button.Left -lt 12){1}else{-1}
  $distance=[int][Math]::Ceiling([Math]::Min(400,[Math]::Max(160,$(if($direction -eq 1){28-$button.Left}else{$button.Right-1252}))))
  $x=if($direction -eq 1){300}else{980};$end=$x+$direction*$distance;$y=$null;$left=[Math]::Min($x,$end);$right=[Math]::Max($x,$end)
  foreach($candidate in @(Get-FgoMainMapHorizontalRows)){
   $covered=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $Map.Viewport.PanelDepth -and $_.Left -lt $right+12 -and $_.Right -gt $left-12 -and $_.Top -lt $candidate+12 -and $_.Bottom -gt $candidate-12}).Count
   $spots=@($Map.Spots|Where-Object {$_.Button -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.Button.Left -lt $right+12 -and $_.Button.Right -gt $left-12 -and $_.Button.Top -lt $candidate+12 -and $_.Button.Bottom -gt $candidate-12}).Count
   if(-not $covered -and -not $spots){$y=$candidate;break}
  }
  if($null -eq $y){throw 'No clear horizontal main map drag path'}
  $action=@{kind='swipe';x=$x;y=$y;x2=$end;y2=$y;durationMs=800}
 }else{
 $down=$button.Top -lt 58;if(-not $down -and $button.Bottom -le 708){throw 'Main map camera target has unsupported clipping'}
 $distance=[int][Math]::Ceiling([Math]::Min(400,[Math]::Max(160,$(if($down){78-$button.Top}else{$button.Bottom-688}))))
 $y=if($down){180}else{580};$end=$y+$(if($down){$distance}else{-$distance});$top=[Math]::Min($y,$end);$bottom=[Math]::Max($y,$end);$x=$null
 foreach($candidate in @(Get-FgoMainMapVerticalColumns)){
  $covered=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $Map.Viewport.PanelDepth -and $_.Left -lt $candidate+12 -and $_.Right -gt $candidate-12 -and $_.Top -lt $bottom+12 -and $_.Bottom -gt $top-12}).Count
  $spot=@($Map.Spots|Where-Object {$_.Button -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.Button.Left -lt $candidate+12 -and $_.Button.Right -gt $candidate-12 -and $_.Button.Top -lt $bottom+12 -and $_.Button.Bottom -gt $top-12}).Count
  if(-not $covered -and -not $spot){$x=$candidate;break}
 }
 if($null -eq $x){throw 'No clear owned main map drag path'}
 $direction=if($down){1}else{-1};$action=@{kind='swipe';x=$x;y=$y;x2=$x;y2=$end;durationMs=800}
 }
 $targetCopy=@{};foreach($k in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$targetCopy[$k]=$Target.$k}
 $source=Get-FgoMachineCameraSource $Map;$source.State=$Map.State;$source.FocusSpot=$Map.FocusSpot
 $saved=@{locked=$selection.locked;quest=@{};spot=@{}}
 foreach($k in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost')){$saved.quest[$k]=$selection.quest.$k}
 $saved.quest.Row=@{Info=$selection.quest.Row.Info;Entity=$selection.quest.Row.Entity}
 foreach($k in @('Address','Info','Entity','StateManager','StateMachine','CurrentState','ClickRoot','SpotId','LayerId','Name','State','Next','TouchType','DisplayType','QuestCount','Button')){$saved.spot[$k]=$selection.spot.$k}
 $plan=@{kind='main-map-camera';selection=$saved;progress=$Progress;target=$targetCopy;direction=$direction;source=$source;beforeY=$button.Y;action=$action}
 if($axis -ceq 'x'){$plan.axis='x';$plan.beforeX=$button.X}
 Assert-FgoMainMapCameraIntent $plan;return $plan
}
function Assert-FgoMainMapCameraCurrent($Context,$Expected,$Pending,$Map,[switch]$SingleRead){
 Assert-FgoEventMapRuntime $Context;Assert-FgoMainMapCameraIntent $Pending
 foreach($k in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Pending.target.$k -cne [string]$Context.target.$k){throw 'Main map camera belongs to another session'}}
 Assert-FgoEventTarget ($Context.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 if($Pending.axis -ceq 'x'){
  if($Pending.source.CameraRect[1] -ne $Map.CameraRect[1]){throw 'Main map camera moved on the other axis'}
  $axisSource=@{};foreach($k in $Pending.source.Keys){$axisSource[$k]=$Pending.source[$k]};$axisSource.CameraRect=@($Pending.source.CameraRect);$axisSource.CameraRect[0]=$Map.CameraRect[0]
  Assert-FgoMachineCameraOwner $axisSource $Map
 }else{Assert-FgoMachineCameraOwner $Pending.source $Map}
 $selection=Get-FgoEventMapSelection $Map -IncludeLocked
 # Compare identity at the current rectangle; only the selected axis may
 # translate, and its projected movement is checked separately below.
 $aligned=@{};foreach($k in $Pending.source.Keys){$aligned[$k]=$Pending.source[$k]};$aligned.CameraRect=$Map.CameraRect;$aligned.InputEnabled=$true
 $beforeSelection=@{quest=$Pending.selection.quest;spot=@{}};foreach($k in @('Address','Info','Entity','StateManager','StateMachine','CurrentState','ClickRoot','SpotId','LayerId','Name','State','Next','TouchType','DisplayType','QuestCount')){$beforeSelection.spot[$k]=$Pending.selection.spot[$k]};$beforeSelection.spot.Button=$selection.spot.Button
 Assert-FgoEventMapSelectionSame $Map $selection $aligned $beforeSelection
 $fixedAxis=if($Pending.axis -ceq 'x'){'Y'}else{'X'}
 foreach($k in @('Address','Panel','Type','Text','Width','Height','Depth','PanelDepth','GeometrySupportsInput')+@($fixedAxis)){if($Pending.selection.spot.Button.$k -cne $selection.spot.Button.$k){throw 'Main map target surface changed'}}
 $progress=if($SingleRead){$Context.reader.ReadEventProgress([int]$selection.quest.QuestId)}else{Read-FgoEventProgress $Context $selection.quest.QuestId {}}
 foreach($k in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status','Entity')){if($Pending.progress.$k -ne $progress.$k){throw 'Main map progress changed during camera movement'}}
 return $selection
}
function Complete-FgoMainMapCameraPending($Context,$Expected,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 Assert-FgoMainMapCameraIntent $Pending;$confirmationSeconds=if($Pending.inputProfile -ceq 'second-stage-slow-kanda'){90}else{30};$until=[DateTimeOffset]::UtcNow.AddSeconds($confirmationSeconds);$last=$null;$stable=0
 do{
  & $CheckLimit
  if($Pending.inputProfile -ceq 'second-stage-slow-kanda'){
   $wait=Read-FgoSecondStageSlowCameraMap $Context $Expected $Pending $until $CheckLimit
   if($wait.hadNonReady){$stable=0;$last=$null}
   $map=$wait.map
  }else{$map=Read-FgoEventMap $Context $Expected.warId $CheckLimit}
  $selection=Assert-FgoMainMapCameraCurrent $Context $Expected $Pending $map
  if($Pending.axis -ceq 'x'){$delta=$selection.spot.Button.X-$Pending.beforeX;$projection=-($map.CameraRect[0]-$Pending.source.CameraRect[0])*1280/$map.CameraRect[2]}else{$delta=$selection.spot.Button.Y-$Pending.beforeY;$projection=($map.CameraRect[1]-$Pending.source.CameraRect[1])*720/$map.CameraRect[3]}
  if([Math]::Abs($delta-$projection) -gt 0.75){throw 'Main target movement disagrees with its camera'}
  $key="$($map.CameraRect -join ',')/$($selection.spot.Button.X)/$($selection.spot.Button.Y)";$moved=$delta*$Pending.direction -ge 8
  if($moved -and $key -ceq $last){$stable++}elseif($moved){$stable=1}else{$stable=0};$last=$key
  if($stable -ge 2){& $Record 'map-camera-input-confirmed' @{kind='main-map-camera';questId=$Pending.selection.quest.QuestId;spotId=$Pending.selection.spot.SpotId;proof='same-owned-main-map-and-directional-projection-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 300
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Main map camera movement unconfirmed; no retry'
}
function Show-FgoMainMapSpot($Context,$Expected,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview,[switch]$AvoidMasterMissionBanner){
 $cameraStepLimit=3
 for($i=0;$i -lt $cameraStepLimit;$i++){
  & $CheckLimit;Assert-FgoEventMapRuntime $Context
  $map=Read-FgoEventMap $Context $Expected.warId $CheckLimit;$selection=Get-FgoEventMapSelection $map -IncludeLocked
  if(-not $selection){throw 'No next main map target'}
  $progress=Read-FgoEventProgress $Context $selection.quest.QuestId $CheckLimit
  $ui=Read-FgoEventSnapshot $Context $CheckLimit;$plan=Get-FgoMainMapCameraPlan $map $ui $progress $Context.target
  if(-not $plan -and $AvoidMasterMissionBanner){$plan=Get-FgoMainMapBannerCameraPlan $Context $map $ui $progress}
  if(-not $plan){return}
  $plan=ConvertTo-FgoSecondStageSlowCameraPlan $plan;$cameraStepLimit=if($plan.inputProfile -ceq 'second-stage-slow-kanda'){16}else{3}
  if($i -ge $cameraStepLimit){throw 'Main map camera family move limit reached before input'}
  $fresh=$Context.reader.ReadEventMap([int]$Expected.warId)
  $null=Assert-FgoMainMapCameraCurrent $Context $Expected $plan $fresh -SingleRead
  $freshUi=if($plan.inputProfile -ceq 'second-stage-slow-kanda'){$Context.reader.Read()}else{Read-FgoFlowSnapshot $Context};$next=Get-FgoMainMapCameraPlan $fresh $freshUi $progress $Context.target
  if(-not $next -and $AvoidMasterMissionBanner){$next=Get-FgoMainMapBannerCameraPlan $Context $fresh $freshUi $progress}
  if(-not $next){throw 'Main camera target moved before input'}
  $next=ConvertTo-FgoSecondStageSlowCameraPlan $next
  if([bool]$plan.occlusion -ne [bool]$next.occlusion){throw 'Main camera occlusion changed before input'}
  if($plan.occlusion){foreach($key in @('Root','ListRoot','Map','PlayerStatus','Alert','Panel')){if($plan.occlusion.$key -ne $next.occlusion.$key){throw 'Master mission banner owner changed before camera input'}}}
  if(($map.CameraRect -join ',') -cne ($fresh.CameraRect -join ',')){throw 'Main camera moved before input'}
  foreach($k in @('axis','direction','beforeX','beforeY','inputProfile')){if($plan.$k -cne $next.$k){throw 'Main camera target changed before input'}}
  foreach($k in @('x','y','x2','y2','durationMs','timeoutSeconds')){if($plan.action.$k -ne $next.action.$k){throw 'Main camera path changed before input'}}
  Assert-FgoFlowInputTarget $Context
  if($Preview){return @{status='preview-camera';plan=$next;inputSent=0}}
  & $CheckLimit;& $Record 'map-camera-input-attempt' $next
  $body=@{target=@{deviceIds=@($Context.target.deviceId)};action=$next.action}|ConvertTo-Json -Depth 5
  $requestSeconds=if($next.inputProfile -ceq 'second-stage-slow-kanda'){70}else{10}
  $sent=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec $requestSeconds)
  if($sent.Count -ne 1 -or $sent[0].deviceId -cne $Context.target.deviceId -or $sent[0].outcome -cne 'success'){throw 'Main camera swipe delivery uncertain; no retry'}
  Complete-FgoMainMapCameraPending $Context $Expected $next $CheckLimit $Record
 }
 # The last confirmed swipe may already have exposed the target. Check its
 # destination without exceeding the family's cap or relaxing input guards.
 & $CheckLimit;$map=Read-FgoEventMap $Context $Expected.warId $CheckLimit
 $selection=Assert-FgoMainMapCameraCurrent $Context $Expected $next $map
 if($selection.spot.Button.FullyVisible){
  Assert-FgoEventMapSpotUncovered $map $selection (Read-FgoEventSnapshot $Context $CheckLimit)
  return
 }
 throw 'Main map camera move limit reached'
}
