# Avoid the owned status icon, notice badge and rotating alert together.
# These are areas to move away from; none of their controls is pressed.
function Assert-FgoKingMissionStatusOcclusion($Pending){
 $c=$Pending.occlusion;$b=$Pending.beforeButton;$r=$c.Bounds
 if($c.kind -cne 'king-master-mission-status' -or -not $b.FullyVisible -or $c.Root -ne $Pending.source.Root -or $c.ListRoot -ne $Pending.source.ListRoot -or $c.Map -ne $Pending.source.Map -or $r.Address -ne $c.Alert -or $r.Panel -ne $c.Panel -or $r.Type -cne 'OwnedMasterMissionStatusBounds' -or $r.PanelDepth -ne 25 -or -not @($c.Blockers).Count){throw 'Invalid king mission status occlusion'}
 foreach($key in @('PlayerStatus','Alert','Panel','Tween','Icon','Notice','Badge','Label')){if(-not $c.$key){throw 'Missing king mission status owner'}}
 foreach($key in @('Left','Top','Right','Bottom')){if(-not [double]::IsFinite([double]$r.$key)){throw 'Invalid king status bounds'}}
 if($r.Left -lt 0 -or $r.Top -lt 0 -or $r.Right -gt 1280 -or $r.Bottom -gt 720 -or $r.Left -ge $r.Right -or $r.Top -ge $r.Bottom){throw 'Unsupported king status bounds'}
 foreach($w in $c.Blockers){if(-not $w.Address -or $w.Panel -ne $c.Panel -or $w.PanelDepth -ne 25 -or $w.Type -cnotin @('UISprite','UILabel','UITexture') -or $w.Left -ge $b.X -or $w.Right -le $b.X -or $w.Top -ge $b.Y -or $w.Bottom -le $b.Y){throw 'King status blocker does not cover the source target'}}
 if($c.NativeBounds.Address -ne $c.Alert -or $c.NativeBounds.Panel -ne $c.Panel -or $c.NativeBounds.Type -cne 'OwnedMasterMissionStatusBounds'){throw 'King status avoidance lost its native region'}
 foreach($w in @($c.NativeBounds)+@($c.Blockers)){
  foreach($key in @('Left','Top','Right','Bottom')){if(-not [double]::IsFinite([double]$w.$key)){throw 'Invalid observed king status region'}}
  if($r.Left -gt [Math]::Max(0.0,[double]$w.Left) -or $r.Top -gt [Math]::Max(0.0,[double]$w.Top) -or $r.Right -lt [Math]::Min(1280.0,[double]$w.Right) -or $r.Bottom -lt [Math]::Min(720.0,[double]$w.Bottom)){throw "King status avoidance omits an observed blocker: [$($r.Left),$($r.Top),$($r.Right),$($r.Bottom)] / [$($w.Left),$($w.Top),$($w.Right),$($w.Bottom)]"}
 }
 if($Pending.axis){throw 'King status clearance supports vertical movement only'}
 $d=($Pending.action.y2-$Pending.action.y)
 if($d -lt 0){if($b.Top+$d -lt 58 -or $b.Bottom+$d -gt $r.Top-12){throw 'King status upward plan lacks clearance'}}else{if($b.Bottom+$d -gt 708 -or $b.Top+$d -lt $r.Bottom+12){throw 'King status downward plan lacks clearance'}}
}
function Get-FgoKingMissionStatusCameraPlan($Flow,$Map,$Objective,$Ui){
 $selection=Get-FgoKingMissionMapSelection $Map $Objective;$b=$selection.spot.Button
 if(-not $b.FullyVisible){throw 'King status camera requires a fully visible source target'}
 if($Flow.target.versionCode -ne 503 -or $Ui.Status -cne 'matched' -or $Ui.SceneChanging -or $Ui.Scene -cne 'TerminalSceneComponent' -or $Ui.SceneState -cne 'Idle' -or $Ui.SceneRoot -ne $Map.Root){throw 'King status camera scene changed'}
 foreach($v in @($b.X,$b.Y,$b.Left,$b.Top,$b.Right,$b.Bottom)){if(-not [double]::IsFinite([double]$v)){throw 'Invalid king status target geometry'}}
 if($b.Left -lt 12 -or $b.Right -gt 1268 -or $b.Top -lt 58 -or $b.Bottom -gt 708 -or $Map.Viewport.Left -ne 0 -or $Map.Viewport.Top -ne 0 -or $Map.Viewport.Right -ne 1280 -or $Map.Viewport.Bottom -ne 720){throw 'Unsupported king status target viewport'}
 $covered=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $b.PanelDepth -and $_.Left -lt $b.X -and $_.Right -gt $b.X -and $_.Top -lt $b.Y -and $_.Bottom -gt $b.Y})
 if(-not $covered.Count){return $null}
 $owned=$Flow.reader.ReadKingMissionMapStatusBlockers(9206,80632)
 if($owned.Root -ne $Map.Root -or $owned.ListRoot -ne $Map.ListRoot -or $owned.Map -ne $Map.Map){throw 'King status camera belongs to another map'}
 foreach($w in $covered){
  $match=@($owned.Widgets|Where-Object {$_.Address -eq $w.Address -and $_.Panel -eq $w.Panel})
  if($match.Count -ne 1){throw 'An unregistered overlay covers the king target'}
  # The directly owned master icon has a TweenPosition and moves vertically.
  # Its identity, horizontal position and size must agree. Current native
  # bounds drive avoidance; other widgets require the full geometry match.
  $keys=if($w.Address -eq $owned.Icon){@('Type','Text','PanelDepth','X','Left','Right','Width','Height')}else{@('Type','Text','PanelDepth','X','Y','Left','Top','Right','Bottom')}
  foreach($key in $keys){if($match[0].$key -cne $w.$key){throw "King status blocker changed during planning: $($w.Address)/$key"}}
 }
 # Avoid the union of both observed poses. The moving icon's old UI rectangle
 # must not be lost when the native owner read observes its next position.
 $r=@{};foreach($key in @('Address','Panel','Type','PanelDepth','Left','Top','Right','Bottom')){$r[$key]=$owned.Bounds.$key}
 foreach($w in $covered){$r.Left=[Math]::Min($r.Left,[Math]::Max(0.0,[double]$w.Left));$r.Top=[Math]::Min($r.Top,[Math]::Max(0.0,[double]$w.Top));$r.Right=[Math]::Max($r.Right,[Math]::Min(1280.0,[double]$w.Right));$r.Bottom=[Math]::Max($r.Bottom,[Math]::Min(720.0,[double]$w.Bottom))}
 $moves=@();$up=[int][Math]::Ceiling([Math]::Max(160.0,([double]$b.Bottom-[double]$r.Top+20.0)));$down=[int][Math]::Ceiling([Math]::Max(160.0,([double]$r.Bottom-[double]$b.Top+20.0)))
 if($up -le 400 -and $b.Top-$up -ge 58 -and $b.Bottom-$up -le $r.Top-12){$moves+=@{direction=-1;distance=$up}}
 if($down -le 400 -and $b.Bottom+$down -le 708 -and $b.Top+$down -ge $r.Bottom+12){$moves+=@{direction=1;distance=$down}}
 $move=@($moves|Sort-Object distance,direction|Select-Object -First 1);if(-not $move.Count){throw 'No supported move clears the king status display'}
 $direction=$move[0].direction;$y=if($direction -eq 1){180}else{580};$end=$y+$direction*$move[0].distance;$x=$null
 $pathUi=@{Widgets=@($Ui.Widgets)+@($owned.Widgets)}
 foreach($candidate in @(160,300,480,800,1000,1120)){if(Test-FgoKingCameraPath $Map $pathUi $candidate ([Math]::Min($y,$end)) $candidate ([Math]::Max($y,$end))){$x=$candidate;break}}
 if($null -eq $x){throw 'No clear owned king status drag path'}
 $occlusion=@{kind='king-master-mission-status';Blockers=$covered};foreach($key in @('Root','ListRoot','Map','PlayerStatus','Alert','Panel','Tween','Icon','Notice','Badge','Label','Bounds')){$occlusion[$key]=$owned.$key}
 $occlusion.NativeBounds=$owned.Bounds;$occlusion.Bounds=$r
 $plan=@{kind='mission-map-camera';missionId=80632008;questId=94162806;spotId=920613;direction=$direction;source=(Get-FgoMachineCameraSource $Map);beforeY=$b.Y;beforeButton=$b;occlusion=$occlusion;action=@{kind='swipe';x=$x;y=$y;x2=$x;y2=$end;durationMs=800}}
 Assert-FgoKingCameraIntent $plan;return $plan
}
function Assert-FgoKingMissionStatusPlanSame($Before,$After){
 if([bool]$Before.occlusion -ne [bool]$After.occlusion){throw 'King status occlusion changed before input'}
 if(-not $Before.occlusion){return}
 foreach($key in @('kind','Root','ListRoot','Map','PlayerStatus','Alert','Panel','Tween','Icon','Notice','Badge','Label')){if($Before.occlusion.$key -cne $After.occlusion.$key){throw 'King status owner changed before input'}}
 # Both independently owned snapshots must authorize the identical action
 # (checked by Show). A rotating alert or vertical icon tween may change its
 # current rectangle; the final raw proof must still establish clearance.
 Assert-FgoKingMissionStatusOcclusion $Before;Assert-FgoKingMissionStatusOcclusion $After
}
