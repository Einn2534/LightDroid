# Navigation only for the verified two story phases of sixth-main505.
function Test-FgoPointNinthCameraTarget($Map,$Selection){
 $q=$Selection.quest
 return $Map.MapId -eq 9209 -and $Map.WarId -eq 9208 -and $Map.EventId -eq 80639 -and $q.QuestId -eq 94164009 -and $q.WarId -eq 9208 -and $q.Name -ceq '' -and $q.Phase -eq 0 -and $q.PhaseCount -eq 1 -and $q.Type -eq 1 -and $q.AfterClear -eq 1 -and $q.TouchType -eq 0 -and $q.DisplayType -eq 2 -and $q.Cost -eq 0 -and $q.ConsumeType -eq 1 -and $q.Flags -eq 2 -and $Selection.spot.SpotId -eq 920722
}
function Assert-FgoPointMainCameraIntent($Flow,$Settings,$Saved){
 Assert-FgoPointMapRuntime $Flow $Settings;$q=$Saved.selection.quest;$s=$Saved.selection.spot;$a=$Saved.action
 if(Test-FgoPointNinthCameraTarget $Saved.source $Saved.selection){
  if($Saved.kind -cne 'main-camera' -or $Saved.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Flow.target) -or -not $s.Button.GeometrySupportsInput -or $s.Button.Width -ne 128 -or $s.Button.Height -ne 128){throw 'Unsupported ninth-main camera intent'}
 }else{
 if($Saved.kind -cne 'main-camera' -or $Saved.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Flow.target) -or $q.QuestId -ne 94164006 -or $q.WarId -ne 9208 -or $q.Name -cne '第６話 わけありダンジョン' -or $q.Type -ne 1 -or $q.AfterClear -ne 1 -or $q.Phase -notin @(0,1) -or $q.PhaseCount -ne 2 -or $q.Cost -ne 0 -or $q.ConsumeType -ne 1 -or $q.Flags -ne 2 -or $q.TouchType -ne 1 -or $q.DisplayType -ne 1 -or $s.SpotId -ne @(920702,920703)[$q.Phase] -or -not $s.Button.GeometrySupportsInput -or $s.Button.Width -ne 128 -or $s.Button.Height -ne 128){throw 'Unsupported sixth-main camera intent'}
 }
 if($Saved.before.QuestId -ne $q.QuestId -or $Saved.before.Phase -ne $q.Phase -or -not $Saved.before.Owner -or $Saved.before.Owner -ne $Saved.inventory.Owner -or $Saved.before.ClearCount -ne 0 -or $Saved.before.ChallengeCount -ne $q.Phase -or $Saved.before.Status -ne 0){throw 'Main camera quest may have started'}
 $dx=$a.x2-$a.x;$dy=$a.y2-$a.y
 if($a.kind -cne 'swipe' -or $a.durationMs -ne 800 -or ([Math]::Abs($dx)+[Math]::Abs($dy)) -ne 200 -or ($dx -ne 0 -and $dy -ne 0) -or $a.x -lt 80 -or $a.x -gt 1200 -or $a.x2 -lt 80 -or $a.x2 -gt 1200 -or $a.y -lt 80 -or $a.y -gt 680 -or $a.y2 -lt 80 -or $a.y2 -gt 680){throw 'Invalid main camera gesture'}
 foreach($key in @('Root','ListRoot','Map','Camera','CameraObject','Fsm','MapInfo','MapEntity')){if(-not $Saved.source.$key){throw 'Main camera owner is missing'}}
 if(-not $q.Row.Info -or -not $q.Row.Entity -or -not $s.Button.Address){throw 'Main camera target has no native owner'}
}
function Get-FgoPointMainCameraPlan($Flow,$Settings,$Map,$Selection,$Ui){
 $b=$Selection.spot.Button
 if($Selection.locked -and -not (Test-FgoPointNinthCameraTarget $Map $Selection)){return $null}
 if($Ui.Status -cne 'matched' -or $Ui.SceneChanging -or $Ui.Scene -cne 'TerminalSceneComponent' -or $Ui.SceneState -cne 'Idle' -or $Ui.SceneRoot -ne $Map.Root -or -not $Map.InputEnabled -or -not $b.GeometrySupportsInput){throw 'Main camera source is not ready'}
 $covers=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $b.PanelDepth -and $_.Left -lt $b.X -and $_.Right -gt $b.X -and $_.Top -lt $b.Y -and $_.Bottom -gt $b.Y})
 if($b.FullyVisible -and $b.CenterVisible -and -not $covers.Count){return $null}
 if($b.FullyVisible -and $b.CenterVisible -and ($covers.Count -ne 1 -or $covers[0].Text -cne 'img_menu_menu' -or $covers[0].Type -cne 'UISprite')){throw 'Unsupported main camera occlusion'}
 if($Map.Viewport.Left -ne 0 -or $Map.Viewport.Top -ne 0 -or $Map.Viewport.Right -ne 1280 -or $Map.Viewport.Bottom -ne 720 -or $Map.CameraRect.Count -ne 4 -or $b.X -lt -1200 -or $b.X -gt 2480 -or $b.Y -lt -1000 -or $b.Y -gt 1720){throw 'Unsupported main camera viewport or target bounds'}
 $vertical=$false;$direction=0
 if($b.Top -lt 8){$vertical=$true;$direction=1}elseif($b.Bottom -gt 712){$vertical=$true;$direction=-1}elseif($b.Left -lt 8){$direction=1}elseif($b.Right -gt 1272){$direction=-1}elseif($covers.Count){$direction=-1}else{throw 'No supported main camera correction'}
 $action=$null
 foreach($cross in @(980,1040,900,800,400,300,180,500,600,700)){
  if($vertical){$x=$cross;$x2=$cross;$y=if($direction -gt 0){180}else{500};$y2=$y+200*$direction}
  else{$x=if($direction -gt 0){300}else{980};$x2=$x+200*$direction;$y=if($cross -gt 680){180}else{$cross};$y2=$y}
  $left=[Math]::Min($x,$x2)-12;$right=[Math]::Max($x,$x2)+12;$top=[Math]::Min($y,$y2)-12;$bottom=[Math]::Max($y,$y2)+12
  $cover=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $Map.Viewport.PanelDepth -and $_.Left -lt $right -and $_.Right -gt $left -and $_.Top -lt $bottom -and $_.Bottom -gt $top}).Count
  $spot=@($Map.Spots|Where-Object {$_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.Button -and $_.Button.Left -lt $right -and $_.Button.Right -gt $left -and $_.Button.Top -lt $bottom -and $_.Button.Bottom -gt $top}).Count
  if(-not $cover -and -not $spot){$action=@{kind='swipe';x=[int]$x;y=[int]$y;x2=[int]$x2;y2=[int]$y2;durationMs=800};break}
 }
 if(-not $action){throw 'No clear owned main-map drag path'}
 $source=@{};foreach($key in @('Root','ListRoot','Map','Camera','CameraObject','Fsm','MapInfo','MapEntity','FocusSpot','WarId','EventId','MapId','LayerId','State','CameraRect','Viewport')){$source[$key]=$Map.$key}
 $copy=@{quest=@{};spot=@{}}
 foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost')){$copy.quest[$key]=$Selection.quest.$key}
 $copy.quest.Row=@{Info=$Selection.quest.Row.Info;Entity=$Selection.quest.Row.Entity}
 foreach($key in @('Address','Info','Entity','StateManager','StateMachine','CurrentState','ClickRoot','SpotId','LayerId','Name','State','Next','TouchType','DisplayType','QuestCount','Button')){$copy.spot[$key]=$Selection.spot.$key}
 $saved=@{kind='main-camera';warId=9208;eventId=80639;source=$source;selection=$copy;before=(Read-FgoEventProgress $Flow ([int]$Selection.quest.QuestId) {});inventory=$Flow.reader.ReadSilverApInventory();processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target);action=$action}
 Assert-FgoPointMainCameraIntent $Flow $Settings $saved;return $saved
}
function Assert-FgoPointMainCameraCurrent($Flow,$Settings,$Saved,$Map){
 Assert-FgoPointMainCameraIntent $Flow $Settings $Saved;$choice=Get-FgoPointMapSelection $Map
 if(-not $choice -or ($choice.locked -and -not (Test-FgoPointNinthCameraTarget $Saved.source $Saved.selection))){throw 'Main camera target relocked or disappeared'}
 foreach($key in @('Root','ListRoot','Map','Camera','CameraObject','Fsm','MapInfo','MapEntity','FocusSpot','WarId','EventId','MapId','LayerId','State')){if($Map.$key -cne $Saved.source.$key){throw 'Main camera owner changed'}}
 foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Flags','ConsumeType','Cost')){if($choice.quest.$key -cne $Saved.selection.quest.$key){throw 'Main camera quest changed'}}
 foreach($key in @('Info','Entity')){if($choice.quest.Row.$key -ne $Saved.selection.quest.Row.$key){throw 'Main camera quest source changed'}}
 foreach($key in @('Address','Info','Entity','StateManager','StateMachine','CurrentState','ClickRoot','SpotId','LayerId','State','Next','TouchType','DisplayType','QuestCount')){if($choice.spot.$key -cne $Saved.selection.spot.$key){throw 'Main camera spot changed'}}
 foreach($key in @('Address','Panel','Type','Text','Width','Height','Depth','PanelDepth','GeometrySupportsInput')){if($choice.spot.Button.$key -cne $Saved.selection.spot.Button.$key){throw 'Main camera surface changed'}}
 foreach($i in @(2,3)){if([Math]::Abs($Map.CameraRect[$i]-$Saved.source.CameraRect[$i]) -gt 0.05){throw 'Main camera scale changed'}}
 $dx=-($Map.CameraRect[0]-$Saved.source.CameraRect[0])*1280/$Map.CameraRect[2];$dy=($Map.CameraRect[1]-$Saved.source.CameraRect[1])*720/$Map.CameraRect[3]
 if(($Saved.action.x -eq $Saved.action.x2 -and [Math]::Abs($dx) -gt 0.1) -or ($Saved.action.y -eq $Saved.action.y2 -and [Math]::Abs($dy) -gt 0.1)){throw 'Main camera changed the other axis'}
 foreach($key in @('X','Left','Right')){if([Math]::Abs(($choice.spot.Button.$key-$Saved.selection.spot.Button.$key)-$dx) -gt 0.75){throw 'Main camera horizontal projection changed'}}
 foreach($key in @('Y','Top','Bottom')){if([Math]::Abs(($choice.spot.Button.$key-$Saved.selection.spot.Button.$key)-$dy) -gt 0.75){throw 'Main camera vertical projection changed'}}
 return $choice
}
function Complete-FgoPointMainCamera($Flow,$Settings,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[int]$Seconds=30){
 Assert-FgoPointMainCameraIntent $Flow $Settings $Saved;$until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$last=$null;$stable=0
 do{
  & $CheckLimit;$map=Read-FgoPointMap $Flow $Settings $CheckLimit;$choice=Assert-FgoPointMainCameraCurrent $Flow $Settings $Saved $map
  Assert-FgoPointFarmCameraResources $Flow $Saved $CheckLimit
  $delta=if($Saved.action.x -eq $Saved.action.x2){($choice.spot.Button.Y-$Saved.selection.spot.Button.Y)*[Math]::Sign($Saved.action.y2-$Saved.action.y)}else{($choice.spot.Button.X-$Saved.selection.spot.Button.X)*[Math]::Sign($Saved.action.x2-$Saved.action.x)}
  $key=$map.CameraRect -join ',';if($delta -ge 8 -and $key -ceq $last){$stable++}elseif($delta -ge 8){$stable=1}else{$stable=0};$last=$key
  if($stable -ge 2){& $Record 'point-map-input-confirmed' @{kind='main-camera';proof='same-owned-main-camera-projection-and-unchanged-resources-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Main camera movement is unconfirmed; no retry'
}
function Invoke-FgoPointMainCamera($Flow,$Settings,$Map,$Selection,$Ui,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 $plan=Get-FgoPointMainCameraPlan $Flow $Settings $Map $Selection $Ui;if(-not $plan){return $false}
 & $CheckLimit;Assert-FgoFlowInputTarget $Flow
 $fresh=Read-FgoPointMap $Flow $Settings $CheckLimit;$choice=Get-FgoPointMapSelection $fresh
 Assert-FgoEventMapSelectionSame $fresh $choice $Map $Selection
 $next=Get-FgoPointMainCameraPlan $Flow $Settings $fresh $choice (Read-FgoEventSnapshot $Flow $CheckLimit)
 if(-not $next){throw 'Main camera correction disappeared before input'}
 foreach($key in @('x','y','x2','y2','durationMs')){if($plan.action.$key -ne $next.action.$key){throw 'Main camera clear path changed'}}
 Assert-FgoPointFarmCameraResources $Flow $next $CheckLimit
 & $CheckLimit;& $Record 'point-map-input-attempt' $next
 $body=@{target=@{deviceIds=@($Flow.target.deviceId)};action=$next.action}|ConvertTo-Json -Depth 5
 $response=@(Invoke-RestMethod http://127.0.0.1:5077/api/automation -Method Post -ContentType application/json -Body $body -TimeoutSec 10)
 if($response.Count -ne 1 -or $response[0].deviceId -cne $Flow.target.deviceId -or $response[0].outcome -cne 'success'){throw 'Main camera delivery is uncertain; no retry'}
 Complete-FgoPointMainCamera $Flow $Settings $next $CheckLimit $Record;return $true
}
