# The second map reuses six free quest IDs at new, owned spots.
function Assert-FgoPointSecondCameraIntent($Flow,$Settings,$Saved){
 Assert-FgoPointMapRuntime $Flow $Settings;Assert-FgoPointFarmContextShape $Saved.context
 $q=$Saved.selection.quest;$s=$Saved.selection.spot;$a=$Saved.action;$dx=$a.x2-$a.x;$dy=$a.y2-$a.y
 $names=@('だるまを買いにいこう','こんにゃくとネギ','槍をスキーに連れていけ','癒やしの温泉女神様','青城の白いドラゴン','運動会の組分け会議');$spots=@(920717,920718,920718,920717,920718,920719);$index=$q.QuestId-94164100
 if($Saved.kind -cne 'farm-camera' -or $Saved.source.MapId -ne 9209 -or $Saved.source.WarId -ne 9208 -or $Saved.source.EventId -ne 80639 -or $Saved.context.gate.QuestId -ne 94164009 -or $Saved.warId -ne 9208 -or $Saved.eventId -ne 80639 -or $Saved.processIdentity -cne (Get-FgoEventStoryProcessIdentity $Flow.target) -or $Saved.context.processIdentity -cne $Saved.processIdentity -or $index -lt 0 -or $index -gt 5 -or $q.Name -cne ('【GUNMA巡り】'+$names[$index]) -or $s.SpotId -ne $spots[$index] -or $q.WarId -ne 9208 -or $q.Type -ne 5 -or $q.AfterClear -ne 3 -or $q.Flags -ne 549755813888 -or $q.Cost -ne 40 -or $q.ConsumeType -ne 1 -or $q.TouchType -ne 1 -or $q.DisplayType -ne 1 -or $q.PhaseCount -ne 1 -or $q.Phase -notin @(0,1)){throw 'Unsupported second-map camera target'}
 if($Saved.before.QuestId -ne $q.QuestId -or $Saved.before.Owner -ne $Saved.context.owner -or $Saved.inventory.Owner -ne $Saved.context.owner -or $Saved.before.Status -ne 0 -or -not $s.Button.GeometrySupportsInput -or $s.Button.Width -ne 128 -or $s.Button.Height -ne 128){throw 'Second-map camera has no unstarted owned target'}
 if($a.kind -cne 'swipe' -or $a.durationMs -ne 800 -or ([Math]::Abs($dx)+[Math]::Abs($dy)) -ne 200 -or ($dx -ne 0 -and $dy -ne 0) -or $a.x -lt 80 -or $a.x -gt 1200 -or $a.x2 -lt 80 -or $a.x2 -gt 1200 -or $a.y -lt 80 -or $a.y -gt 680 -or $a.y2 -lt 80 -or $a.y2 -gt 680){throw 'Invalid second-map camera gesture'}
 foreach($key in @('Root','ListRoot','Map','Camera','CameraObject','Fsm','MapInfo','MapEntity')){if(-not $Saved.source.$key){throw 'Second-map camera owner missing'}}
 if(-not $q.Row.Info -or -not $q.Row.Entity -or -not $s.Button.Address){throw 'Second-map camera target owner missing'}
}
function Get-FgoPointSecondCameraPlan($Flow,$Settings,$Map,$Selection,$Ui,$Context){
 $null=Assert-FgoPointFarmContext $Flow $Settings $Context;$b=$Selection.spot.Button
 if($Ui.Status -cne 'matched' -or $Ui.SceneChanging -or $Ui.Scene -cne 'TerminalSceneComponent' -or $Ui.SceneState -cne 'Idle' -or $Ui.SceneRoot -ne $Map.Root -or -not $Map.InputEnabled -or $Map.ListInputEnabled -or -not $b.GeometrySupportsInput){throw 'Second-map camera source not ready'}
 $covers=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $b.PanelDepth -and $_.Left -lt $b.X -and $_.Right -gt $b.X -and $_.Top -lt $b.Y -and $_.Bottom -gt $b.Y})
 if($b.FullyVisible -and $b.CenterVisible -and -not $covers.Count){return $null}
 if($b.FullyVisible -and $b.CenterVisible -and ($covers.Count -ne 1 -or $covers[0].Text -cne 'img_menu_menu' -or $covers[0].Type -cne 'UISprite')){throw 'Unsupported second-map camera occlusion'}
 if($Map.Viewport.Left -ne 0 -or $Map.Viewport.Top -ne 0 -or $Map.Viewport.Right -ne 1280 -or $Map.Viewport.Bottom -ne 720 -or $Map.CameraRect.Count -ne 4 -or $b.X -lt -1200 -or $b.X -gt 2480 -or $b.Y -lt -1000 -or $b.Y -gt 1720){throw 'Unsupported second-map camera bounds'}
 $vertical=$false;$direction=0
 if($b.Top -lt 8){$vertical=$true;$direction=1}elseif($b.Bottom -gt 712){$vertical=$true;$direction=-1}elseif($b.Left -lt 8){$direction=1}elseif($b.Right -gt 1272){$direction=-1}elseif($covers.Count){$direction=-1}else{throw 'No second-map correction'}
 $action=$null
 foreach($cross in @(980,1040,900,800,400,300,180,500,600,700)){
  if($vertical){$x=$cross;$x2=$cross;$y=if($direction -gt 0){180}else{500};$y2=$y+200*$direction}
  else{$x=if($direction -gt 0){300}else{980};$x2=$x+200*$direction;$y=if($cross -gt 680){180}else{$cross};$y2=$y}
  $left=[Math]::Min($x,$x2)-12;$right=[Math]::Max($x,$x2)+12;$top=[Math]::Min($y,$y2)-12;$bottom=[Math]::Max($y,$y2)+12
  $cover=@($Ui.Widgets|Where-Object {$_.PanelDepth -gt $Map.Viewport.PanelDepth -and $_.Left -lt $right -and $_.Right -gt $left -and $_.Top -lt $bottom -and $_.Bottom -gt $top}).Count
  $spot=@($Map.Spots|Where-Object {$_.TouchType -eq 1 -and $_.DisplayType -eq 1 -and $_.Button -and $_.Button.Left -lt $right -and $_.Button.Right -gt $left -and $_.Button.Top -lt $bottom -and $_.Button.Bottom -gt $top}).Count
  if(-not $cover -and -not $spot){$action=@{kind='swipe';x=[int]$x;y=[int]$y;x2=[int]$x2;y2=[int]$y2;durationMs=800};break}
 }
 if(-not $action){throw 'No clear second-map camera path'}
 $source=@{};foreach($key in @('Root','ListRoot','Map','Camera','CameraObject','Fsm','MapInfo','MapEntity','FocusSpot','WarId','EventId','MapId','LayerId','State','CameraRect','Viewport')){$source[$key]=$Map.$key}
 $copy=@{quest=@{};spot=@{}}
 foreach($key in @('QuestId','WarId','Name','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Chapter','Priority','Flags','ConsumeType','Cost')){$copy.quest[$key]=$Selection.quest.$key}
 $copy.quest.Row=@{Info=$Selection.quest.Row.Info;Entity=$Selection.quest.Row.Entity}
 foreach($key in @('Address','Info','Entity','StateManager','StateMachine','CurrentState','ClickRoot','SpotId','LayerId','Name','State','Next','TouchType','DisplayType','QuestCount','Button')){$copy.spot[$key]=$Selection.spot.$key}
 $saved=@{kind='farm-camera';warId=9208;eventId=80639;context=$Context;source=$source;selection=$copy;before=(Read-FgoEventProgress $Flow ([int]$Selection.quest.QuestId) {});inventory=$Flow.reader.ReadSilverApInventory();processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target);action=$action}
 Assert-FgoPointSecondCameraIntent $Flow $Settings $saved;return $saved
}
function Assert-FgoPointSecondCameraGeometry($Saved,$Map,$Choice){
 foreach($i in @(2,3)){if([Math]::Abs($Map.CameraRect[$i]-$Saved.source.CameraRect[$i]) -gt 0.05){throw 'Second-map camera scale changed'}}
 $dx=-($Map.CameraRect[0]-$Saved.source.CameraRect[0])*1280/$Map.CameraRect[2];$dy=($Map.CameraRect[1]-$Saved.source.CameraRect[1])*720/$Map.CameraRect[3]
 if(($Saved.action.x -eq $Saved.action.x2 -and [Math]::Abs($dx) -gt 0.1) -or ($Saved.action.y -eq $Saved.action.y2 -and [Math]::Abs($dy) -gt 0.1)){throw 'Second-map camera changed other axis'}
 foreach($key in @('X','Left','Right')){if([Math]::Abs(($Choice.spot.Button.$key-$Saved.selection.spot.Button.$key)-$dx) -gt 0.75){throw 'Second-map horizontal projection changed'}}
 foreach($key in @('Y','Top','Bottom')){if([Math]::Abs(($Choice.spot.Button.$key-$Saved.selection.spot.Button.$key)-$dy) -gt 0.75){throw 'Second-map vertical projection changed'}}
}
