# A supported505 viewport drag, separate from the unchanged503 camera profile.
. (Join-Path $PSScriptRoot 'EventPointSecondMapCamera.ps1')
function Assert-FgoPointFarmCameraResources($Flow,$Saved,[scriptblock]$CheckLimit={}){
 $p=Read-FgoEventProgress $Flow ([int]$Saved.before.QuestId) $CheckLimit
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($p.$key -ne $Saved.before.$key){throw 'Point camera quest progress changed'}}
 $now=$Flow.reader.ReadSilverApInventory()
 foreach($key in @('Owner','MaxAp','CarryAp','RecoverAt')){if($now.$key -ne $Saved.inventory.$key){throw 'Point camera AP or owner changed'}}
 foreach($key in @('Silver','Gold','Bronze','BlueBronze','Stone')){if($now.$key -lt $Saved.inventory.$key){throw 'Point camera protected resource decreased'}}
}
function Get-FgoPointFarmCameraPlan($Flow,$Settings,$Map,$Selection,$Ui,$Context){
 if($Map.MapId -eq 9209){return Get-FgoPointSecondCameraPlan $Flow $Settings $Map $Selection $Ui $Context}
 $null=Assert-FgoPointFarmContext $Flow $Settings $Context
 $b=$Selection.spot.Button
 if($Ui.Status -cne 'matched' -or $Ui.SceneChanging -or $Ui.Scene -cne 'TerminalSceneComponent' -or $Ui.SceneState -cne 'Idle' -or $Ui.SceneRoot -ne $Map.Root -or -not $Map.InputEnabled -or -not $b.GeometrySupportsInput){throw 'Point camera source is not ready'}
 $offscreen=-not $b.FullyVisible -or -not $b.CenterVisible
 if($offscreen){Assert-FgoPointFarmOffscreenTarget $Settings $Selection}
 $covers=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $b.PanelDepth -and $_.Left -lt $b.X -and $_.Right -gt $b.X -and $_.Top -lt $b.Y -and $_.Bottom -gt $b.Y})
 if(-not $offscreen -and -not $covers.Count){return $null}
 if(-not $offscreen -and ($covers.Count -ne 1 -or $covers[0].Type -cne 'UISprite' -or $covers[0].Text -cne 'img_menu_menu' -or $b.X -lt 1000)){throw 'Unsupported point camera occlusion'}
 if($Map.Viewport.Left -ne 0 -or $Map.Viewport.Top -ne 0 -or $Map.Viewport.Right -ne 1280 -or $Map.Viewport.Bottom -ne 720 -or $Map.CameraRect.Count -ne 4){throw 'Unsupported point camera viewport'}
 $x=980;$x2=780;$y=$null
 foreach($candidate in @(@(180,140,260,380,500)+@(80..680|Where-Object {$_%20 -eq 0}))){
  $cover=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $Map.Viewport.PanelDepth -and $_.Left -lt $x+12 -and $_.Right -gt $x2-12 -and $_.Top -lt $candidate+12 -and $_.Bottom -gt $candidate-12}).Count
  $spot=@($Map.Spots|Where-Object {$_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.Button -and $_.Button.Left -lt $x+12 -and $_.Button.Right -gt $x2-12 -and $_.Button.Top -lt $candidate+12 -and $_.Button.Bottom -gt $candidate-12}).Count
  if(-not $cover -and -not $spot){$y=[int]$candidate;break}
 }
 if($null -eq $y){throw 'No clear owned point-map drag path'}
 $source=@{};foreach($key in @('Root','ListRoot','Map','Camera','CameraObject','Fsm','MapInfo','MapEntity','FocusSpot','WarId','EventId','MapId','LayerId','State','CameraRect','Viewport')){$source[$key]=$Map.$key}
 $selectionCopy=@{quest=@{};spot=@{}}
 foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost')){$selectionCopy.quest[$key]=$Selection.quest.$key}
 $selectionCopy.quest.Row=@{Info=$Selection.quest.Row.Info;Entity=$Selection.quest.Row.Entity}
 foreach($key in @('Address','Info','Entity','StateManager','StateMachine','CurrentState','ClickRoot','SpotId','LayerId','Name','State','Next','TouchType','DisplayType','QuestCount','Button')){$selectionCopy.spot[$key]=$Selection.spot.$key}
 $saved=@{kind='farm-camera';warId=9208;eventId=80639;context=$Context;source=$source;selection=$selectionCopy;before=(Read-FgoEventProgress $Flow ([int]$Selection.quest.QuestId) {});inventory=$Flow.reader.ReadSilverApInventory();processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target);action=@{kind='swipe';x=$x;y=$y;x2=$x2;y2=$y;durationMs=800}}
 Assert-FgoPointFarmCameraIntent $Flow $Settings $saved;return $saved
}
function Assert-FgoPointFarmOffscreenTarget($Settings,$Selection){
 $b=$Selection.spot.Button
 if(-not $Settings.farmBestPointEfficiencyWhilePointLocked -or $Selection.spot.SpotId -ne 920700 -or $Selection.quest.QuestId -notin @(94164100,94164103) -or -not $b.GeometrySupportsInput -or $b.Width -ne 128 -or $b.Height -ne 128 -or $b.X -le 1180 -or $b.X -gt 2300 -or $b.Top -lt 8 -or $b.Bottom -gt 712){throw 'Unsupported offscreen point-map target'}
}
function Assert-FgoPointFarmCameraIntent($Flow,$Settings,$Saved){
 if($Saved.source.MapId -eq 9209){Assert-FgoPointSecondCameraIntent $Flow $Settings $Saved;return}
 Assert-FgoPointMapRuntime $Flow $Settings;Assert-FgoPointFarmContextShape $Saved.context
 $q=$Saved.selection.quest;$a=$Saved.action
 if($Saved.kind -cne 'farm-camera' -or $Saved.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Flow.target) -or $Saved.context.processIdentity -cne $Saved.processIdentity -or $Saved.warId -ne 9208 -or $Saved.eventId -ne 80639 -or $q.WarId -ne 9208 -or $q.Type -notin @(2,5) -or $q.AfterClear -ne 3 -or $q.Cost -ne 40 -or $q.ConsumeType -ne 1 -or $q.TouchType -ne 1 -or $q.DisplayType -ne 1 -or $q.PhaseCount -ne 1 -or $q.Phase -notin @(0,1) -or ($q.Flags -band 16396) -ne 0 -or $Saved.before.QuestId -ne $q.QuestId -or $Saved.before.Owner -ne $Saved.context.owner -or $Saved.inventory.Owner -ne $Saved.context.owner -or $a.kind -cne 'swipe' -or $a.x -ne 980 -or $a.x2 -ne 780 -or $a.y -ne $a.y2 -or $a.y -lt 80 -or $a.y -gt 680 -or $a.y%20 -ne 0 -or $a.durationMs -ne 800){throw 'Invalid point camera intent'}
 foreach($key in @('Root','ListRoot','Map','Camera','CameraObject','Fsm','MapInfo','MapEntity')){if(-not $Saved.source.$key){throw 'Point camera source has no owner'}}
 if(-not $Saved.selection.spot.Button.Address -or -not $q.Row.Info -or -not $q.Row.Entity){throw 'Point camera target has no owner'}
 if(-not $Saved.selection.spot.Button.FullyVisible -or -not $Saved.selection.spot.Button.CenterVisible){Assert-FgoPointFarmOffscreenTarget $Settings $Saved.selection}
}
function Assert-FgoPointFarmCameraCurrent($Flow,$Settings,$Saved,$Map){
 Assert-FgoPointFarmCameraIntent $Flow $Settings $Saved
 $choice=Get-FgoPointFarmMapSelection $Flow $Settings $Map $Saved.context
 foreach($key in @('Root','ListRoot','Map','Camera','CameraObject','Fsm','MapInfo','MapEntity','FocusSpot','WarId','EventId','MapId','LayerId','State')){if($Map.$key -cne $Saved.source.$key){throw "Point camera owner changed: $key"}}
 if($Saved.source.MapId -ne 9209){foreach($i in @(1,2,3)){if([Math]::Abs($Map.CameraRect[$i]-$Saved.source.CameraRect[$i]) -gt 0.05){throw 'Point camera changed scale or vertical axis'}}}
 foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost')){if($choice.quest.$key -cne $Saved.selection.quest.$key){throw 'Point camera target quest changed'}}
 foreach($key in @('Address','Info','Entity','StateManager','StateMachine','CurrentState','ClickRoot','SpotId','LayerId','Name','State','Next','TouchType','DisplayType','QuestCount')){if($choice.spot.$key -cne $Saved.selection.spot.$key){throw 'Point camera target spot changed'}}
 foreach($key in @('Info','Entity')){if($choice.quest.Row.$key -ne $Saved.selection.quest.Row.$key){throw 'Point camera quest source changed'}}
 foreach($key in @('Address','Panel','Type','Text','Width','Height','Depth','PanelDepth','GeometrySupportsInput')){if($choice.spot.Button.$key -cne $Saved.selection.spot.Button.$key){throw 'Point camera target surface changed'}}
 if($Saved.source.MapId -eq 9209){Assert-FgoPointSecondCameraGeometry $Saved $Map $choice;return $choice}
 foreach($key in @('Y','Top','Bottom')){if([Math]::Abs($choice.spot.Button.$key-$Saved.selection.spot.Button.$key) -gt 0.5){throw 'Point camera target changed vertical geometry'}}
 $projection=-($Map.CameraRect[0]-$Saved.source.CameraRect[0])*1280/$Map.CameraRect[2]
 foreach($key in @('X','Left','Right')){if([Math]::Abs(($choice.spot.Button.$key-$Saved.selection.spot.Button.$key)-$projection) -gt 0.75){throw 'Point camera target motion disagrees with projection'}}
 return $choice
}
function Complete-FgoPointFarmCamera($Flow,$Settings,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,60)][int]$Seconds=30){
 Assert-FgoPointFarmCameraIntent $Flow $Settings $Saved;$until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$last=$null;$stable=0
 do{
  & $CheckLimit;$map=Read-FgoPointMap $Flow $Settings $CheckLimit;$choice=Assert-FgoPointFarmCameraCurrent $Flow $Settings $Saved $map
  Assert-FgoPointFarmCameraResources $Flow $Saved $CheckLimit
  $moved=$choice.spot.Button.X -le $Saved.selection.spot.Button.X-8;$key="$($map.CameraRect -join ',')/$($choice.spot.Button.X)"
  if($Saved.source.MapId -eq 9209){$delta=if($Saved.action.x -eq $Saved.action.x2){($choice.spot.Button.Y-$Saved.selection.spot.Button.Y)*[Math]::Sign($Saved.action.y2-$Saved.action.y)}else{($choice.spot.Button.X-$Saved.selection.spot.Button.X)*[Math]::Sign($Saved.action.x2-$Saved.action.x)};$moved=$delta -ge 8;$key="$($map.CameraRect -join ',')/$($choice.spot.Button.X)/$($choice.spot.Button.Y)"}
  if($moved -and $key -ceq $last){$stable++}elseif($moved){$stable=1}else{$stable=0};$last=$key
  if($stable -ge 2){& $Record 'point-map-input-confirmed' @{kind='farm-camera';proof='same-owned-point-map-destination-and-unchanged-quest-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Point camera movement is unconfirmed; no retry'
}
function Invoke-FgoPointFarmCamera($Flow,$Settings,$Map,$Selection,$Ui,$Context,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 $plan=Get-FgoPointFarmCameraPlan $Flow $Settings $Map $Selection $Ui $Context;if(-not $plan){return $false}
 & $CheckLimit;Assert-FgoFlowInputTarget $Flow
 $fresh=Read-FgoPointMap $Flow $Settings $CheckLimit;$choice=Get-FgoPointFarmMapSelection $Flow $Settings $fresh $Context;$freshUi=Read-FgoEventSnapshot $Flow $CheckLimit
 Assert-FgoEventMapSelectionSame $fresh $choice $Map $Selection
 $next=Get-FgoPointFarmCameraPlan $Flow $Settings $fresh $choice $freshUi $Context
 if(-not $next){throw 'Point camera occlusion disappeared before input'}
 foreach($key in @('kind','x','y','x2','y2','durationMs')){if($plan.action.$key -cne $next.action.$key){throw 'Point camera clear path changed before input'}}
 Assert-FgoPointFarmCameraResources $Flow $next $CheckLimit
 & $CheckLimit;& $Record 'point-map-input-attempt' $next
 $body=@{target=@{deviceIds=@($Flow.target.deviceId)};action=$next.action}|ConvertTo-Json -Depth 5
 $response=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec 10)
 if($response.Count -ne 1 -or $response[0].deviceId -cne $Flow.target.deviceId -or $response[0].outcome -cne 'success'){throw 'Point camera delivery is uncertain; no retry'}
 Complete-FgoPointFarmCamera $Flow $Settings $next $CheckLimit $Record
 return $true
}
