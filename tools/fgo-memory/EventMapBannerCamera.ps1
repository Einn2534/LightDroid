# A separate map-camera plan for a fully visible spot covered by the owned
# master-mission alert. No banner control is pressed or ignored.
function Assert-FgoMainMapBannerOcclusion($Pending){
 $c=$Pending.occlusion;$b=$Pending.selection.spot.Button;$r=$c.Bounds
 if(-not $b.FullyVisible -or -not $c -or $c.Root -ne $Pending.source.Root -or $c.ListRoot -ne $Pending.source.ListRoot -or $c.Map -ne $Pending.source.Map -or -not $c.PlayerStatus -or -not $c.Alert -or -not $c.Panel -or $r.Address -ne $c.Alert -or $r.Panel -ne $c.Panel -or $r.Type -cne 'OwnedMasterMissionAlertBounds' -or $r.PanelDepth -ne 25 -or -not @($c.Blockers).Count){throw 'Invalid master mission banner occlusion owner'}
 foreach($key in @('Left','Top','Right','Bottom')){if(-not [double]::IsFinite([double]$r.$key)){throw 'Invalid master mission banner geometry'}}
 if($r.Left -lt 0 -or $r.Right -gt 1280 -or $r.Top -lt 0 -or $r.Bottom -gt 720 -or $r.Left -ge $r.Right -or $r.Top -ge $r.Bottom){throw 'Unsupported master mission banner bounds'}
 foreach($w in @($c.Blockers)){
  if(-not $w.Address -or $w.Panel -ne $c.Panel -or $w.PanelDepth -ne 25 -or $w.Type -cnotin @('UILabel','UISprite','UITexture') -or $w.Left -ge $b.X -or $w.Right -le $b.X -or $w.Top -ge $b.Y -or $w.Bottom -le $b.Y){throw 'Master mission banner does not cover the saved target'}
 }
}
function Get-FgoMainMapBannerCameraPlan($Flow,$Map,$Ui,$Progress){
 $selection=Get-FgoEventMapSelection $Map -IncludeLocked;if(-not $selection){throw 'No owned banner camera target'};$b=$selection.spot.Button
 if(-not $b.FullyVisible){return $null}
 if($Flow.target.versionCode -ne 503 -or $Map.WarId -ne 9206 -or $Map.EventId -ne 80632 -or $Ui.Status -cne 'matched' -or $Ui.SceneChanging -or $Ui.Scene -cne 'TerminalSceneComponent' -or $Ui.SceneState -cne 'Idle' -or $Ui.SceneRoot -ne $Map.Root){throw 'Banner camera has no supported map scene'}
 foreach($v in @($b.X,$b.Y,$b.Left,$b.Top,$b.Right,$b.Bottom)){if(-not [double]::IsFinite([double]$v)){throw 'Banner camera target geometry is invalid'}}
 if($Map.Viewport.Left -ne 0 -or $Map.Viewport.Top -ne 0 -or $Map.Viewport.Right -ne 1280 -or $Map.Viewport.Bottom -ne 720){throw 'Banner camera has an unsupported visible target viewport'}
 $covered=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $b.PanelDepth -and $_.Left -lt $b.X -and $_.Right -gt $b.X -and $_.Top -lt $b.Y -and $_.Bottom -gt $b.Y})
 if(-not $covered.Count){return $null}
 # These margins constrain a banner-avoidance swipe. An uncovered, fully
 # visible spot needs no swipe and remains subject to the normal spot guards.
 if($b.Left -lt 12 -or $b.Right -gt 1268 -or $b.Top -lt 58 -or $b.Bottom -gt 708){throw 'Banner camera has an unsupported visible target viewport'}
 $banner=$Flow.reader.ReadMasterMissionMapBanner(9206,80632)
 if($banner.Root -ne $Map.Root -or $banner.ListRoot -ne $Map.ListRoot -or $banner.Map -ne $Map.Map){throw 'Banner camera belongs to another map'}
 foreach($w in $covered){
  $match=@($banner.Widgets|Where-Object {$_.Address -eq $w.Address -and $_.Panel -eq $w.Panel})
  if($match.Count -ne 1){throw 'An unregistered overlay covers the map target'}
  foreach($key in @('Type','Text','PanelDepth','X','Y','Left','Top','Right','Bottom')){if($match[0].$key -cne $w.$key){throw 'Master mission banner changed during planning'}}
 }
 $region=$banner.Bounds;$candidates=@()
 $up=[int][Math]::Ceiling([Math]::Max(160,$b.Bottom-$region.Top+20));$down=[int][Math]::Ceiling([Math]::Max(160,$region.Bottom-$b.Top+20))
 if($up -le 400 -and $b.Top-$up -ge 58 -and $b.Bottom-$up -le $region.Top-12){$candidates+=@{direction=-1;distance=$up}}
 if($down -le 400 -and $b.Bottom+$down -le 708 -and $b.Top+$down -ge $region.Bottom+12){$candidates+=@{direction=1;distance=$down}}
 $move=@($candidates|Sort-Object distance,direction|Select-Object -First 1);if(-not $move.Count){throw 'No supported vertical move clears the owned mission banner'}
 $direction=$move[0].direction;$distance=$move[0].distance;$y=if($direction -eq 1){180}else{580};$end=$y+$distance*$direction;$top=[Math]::Min($y,$end);$bottom=[Math]::Max($y,$end);$x=$null
 foreach($candidate in @(160,300,480,800,1000,1120)){
  $widgets=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $Map.Viewport.PanelDepth -and $_.Left -lt $candidate+12 -and $_.Right -gt $candidate-12 -and $_.Top -lt $bottom+12 -and $_.Bottom -gt $top-12}).Count
  $spots=@($Map.Spots|Where-Object {$_.Button -and $_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.Button.Left -lt $candidate+12 -and $_.Button.Right -gt $candidate-12 -and $_.Button.Top -lt $bottom+12 -and $_.Button.Bottom -gt $top-12}).Count
  if(-not $widgets -and -not $spots){$x=$candidate;break}
 }
 if($null -eq $x){throw 'No clear owned banner camera drag path'}
 $saved=@{locked=$selection.locked;quest=@{};spot=@{}};$target=@{}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$key]=$Flow.target.$key}
 foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost')){$saved.quest[$key]=$selection.quest.$key};$saved.quest.Row=@{Info=$selection.quest.Row.Info;Entity=$selection.quest.Row.Entity}
 foreach($key in @('Address','Info','Entity','StateManager','StateMachine','CurrentState','ClickRoot','SpotId','LayerId','Name','State','Next','TouchType','DisplayType','QuestCount','Button')){$saved.spot[$key]=$selection.spot.$key}
 $source=Get-FgoMachineCameraSource $Map;$source.State=$Map.State;$source.FocusSpot=$Map.FocusSpot;$occlusion=@{Blockers=$covered}
 foreach($key in @('Root','ListRoot','Map','PlayerStatus','Alert','Panel','Bounds')){$occlusion[$key]=$banner.$key}
 $plan=@{kind='main-map-camera';selection=$saved;progress=$Progress;target=$target;direction=$direction;source=$source;beforeY=$b.Y;occlusion=$occlusion;action=@{kind='swipe';x=$x;y=$y;x2=$x;y2=$end;durationMs=800}}
 Assert-FgoMainMapCameraIntent $plan;return $plan
}
