# Resume-only acknowledgement of the observed two-axis recentering before act 11.
# This sends no input and does not change the ordinary single-axis camera rule.
function Test-FgoEleventhMapRecenterProfile($Pending){
 $q=$Pending.selection.quest;$s=$Pending.selection.spot
 return $Pending.kind -ceq 'main-map-camera' -and -not $Pending.axis -and -not $Pending.occlusion -and $Pending.direction -eq 1 -and $Pending.selection.locked -and
  $q.QuestId -eq 94162311 -and $q.WarId -eq 9206 -and $q.Phase -eq 0 -and $q.PhaseCount -eq 3 -and $q.Type -eq 1 -and $q.AfterClear -eq 1 -and $q.Flags -eq 2 -and $q.Cost -eq 0 -and $q.ConsumeType -eq 1 -and $q.TouchType -eq 0 -and $q.DisplayType -eq 2 -and $s.SpotId -eq 920600
}
function Assert-FgoEleventhMapRecenterDestination($Pending,$Map,$Selection,$Progress,$Tenth,$Inventory){
 Assert-FgoMainMapCameraIntent $Pending
 if(-not (Test-FgoEleventhMapRecenterProfile $Pending)){throw 'Not the eleventh-act saved recenter profile'}
 $source=$Pending.source;$old=$Pending.selection.spot.Button;$b=$Selection.spot.Button
 if($Map.State -cne 'Map Touch Enable' -or -not $Map.InputEnabled -or $Map.ListInputEnabled -or -not $Selection.locked -or $source.State -cne 'Map Touch Enable' -or $old.Top -ge 58){throw 'Eleventh recenter is not the same offscreen locked main'}
 if($Map.CameraRect.Count -ne 4 -or $source.CameraRect[2] -ne $Map.CameraRect[2] -or $source.CameraRect[3] -ne $Map.CameraRect[3] -or $source.CameraRect[0] -eq $Map.CameraRect[0]){throw 'Eleventh recenter zoom or secondary-axis profile changed'}
 foreach($v in @($Map.CameraRect)+@($source.CameraRect)+@($old.X,$old.Y,$b.X,$b.Y,$b.Left,$b.Right,$b.Top,$b.Bottom)){if(-not [double]::IsFinite([double]$v)){throw 'Invalid eleventh recenter geometry'}}
 if(-not $source.FocusSpot -or $Map.Viewport.Left -ne 0 -or $Map.Viewport.Top -ne 0 -or $Map.Viewport.Right -ne 1280 -or $Map.Viewport.Bottom -ne 720 -or $Map.FocusSpot -ne $source.FocusSpot){throw 'Eleventh recenter viewport or focus changed'}
 # Align translations only for the shared ownership comparison. Independently
 # prove both translations below; retain the original saved source untouched.
 $aligned=@{};foreach($key in $source.Keys){$aligned[$key]=$source[$key]};$aligned.CameraRect=@($Map.CameraRect);$aligned.InputEnabled=$true
 Assert-FgoMachineCameraOwner $aligned $Map
 $prior=@{quest=$Pending.selection.quest;spot=@{}};foreach($key in $Pending.selection.spot.Keys){$prior.spot[$key]=$Pending.selection.spot[$key]};$prior.spot.Button=$b
 Assert-FgoEventMapSelectionSame $Map $Selection $aligned $prior
 foreach($key in @('Address','Panel','Text','Type','Width','Height','Depth','PanelDepth','GeometrySupportsInput')){if($old.$key -cne $b.$key){throw 'Eleventh recenter target surface changed'}}
 if(-not $b.CenterVisible -or -not $b.GeometrySupportsInput -or $old.Left -lt 12 -or $old.Right -gt 1268){throw 'Eleventh recenter target has unsupported visibility'}
 $dx=$b.X-$old.X;$dy=$b.Y-$old.Y;$px=-($Map.CameraRect[0]-$source.CameraRect[0])*1280/$Map.CameraRect[2];$py=($Map.CameraRect[1]-$source.CameraRect[1])*720/$Map.CameraRect[3]
 if([Math]::Abs($dx-$px) -gt 0.75 -or [Math]::Abs($dy-$py) -gt 0.75){throw 'Eleventh recenter disagrees with two-axis projection'}
 if([Math]::Abs($b.X-640) -gt 0.75 -or [Math]::Abs($old.X-640) -le 0.75 -or $dy -lt 8 -or [Math]::Abs($b.Y-360) -ge [Math]::Abs($old.Y-360)){throw 'Eleventh recenter did not center X and approach Y'}
 # Bounds must translate with the same projected movement, without resizing.
 foreach($pair in @(@('Left',$dx),@('Right',$dx),@('Top',$dy),@('Bottom',$dy))){if([Math]::Abs(($b.($pair[0])-$old.($pair[0]))-$pair[1]) -gt 0.75){throw 'Eleventh recenter bounds changed'}}
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Progress.$key -ne $Pending.progress.$key){throw 'Eleventh main progressed during camera reconciliation'}}
 if(-not $Progress.Owner -or $Tenth.QuestId -ne 94162310 -or $Tenth.Owner -ne $Progress.Owner -or -not $Tenth.Entity -or $Tenth.Phase -ne 5 -or $Tenth.ClearCount -ne 1 -or $Tenth.ChallengeCount -ne 5 -or $Tenth.Status -ne 0 -or $Inventory.Owner -ne $Progress.Owner){throw 'Eleventh recenter has no completed owned tenth act'}
}
function Confirm-FgoEleventhMapRecenter($Flow,$Expected,$Pending,[scriptblock]$CheckLimit={}){
 Assert-FgoMainMapCameraIntent $Pending
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or -not (Test-FgoEleventhMapRecenterProfile $Pending)){throw 'Unsupported eleventh recenter context'}
 $last=$null;$receipt=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoEventMapRuntime $Flow
  foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Pending.target.$key -cne [string]$Flow.target.$key){throw 'Eleventh recenter belongs to another session'}}
  Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9206,80632)) $Expected
  $map=$Flow.reader.ReadEventMap(9206);$selection=Get-FgoEventMapSelection $map -IncludeLocked
  $progress=$Flow.reader.ReadEventProgress(94162311);$tenth=$Flow.reader.ReadEventProgress(94162310);$inventory=$Flow.reader.ReadSilverApInventory()
  Assert-FgoEleventhMapRecenterDestination $Pending $map $selection $progress $tenth $inventory
  $ui=$Flow.reader.Read()
  if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $map.Root -or @($ui.Widgets|Where-Object {$_.CenterVisible -and $_.PanelDepth -gt 32}).Count){throw 'Eleventh recenter scene is covered or changing'}
  $current=Get-FgoMachineCameraSource $map;$current.State=$map.State;$current.FocusSpot=$map.FocusSpot;$current.InputEnabled=$map.InputEnabled;$current.ListInputEnabled=$map.ListInputEnabled
  $receipt=@{kind='eleventh-map-recenter';questId=94162311;spotId=920600;source=$current;selection=$selection;progress=$progress;tenth=$tenth;inventory=$inventory;target=$Pending.target;proof='same-owned-eleventh-map-two-axis-recenter-and-unchanged-progress-twice';inputSent=0}
  # This proves stability during reconciliation, not a pre-swipe inventory balance.
  $signature=$receipt|ConvertTo-Json -Depth 9 -Compress
  if($last -and $last -cne $signature){throw 'Eleventh recenter changed between confirmations'};$last=$signature
  if($pass -eq 0){Start-Sleep -Milliseconds 250}
 }
 return $receipt
}
function Assert-FgoEleventhMapRecenterJournal($State,$Settings,$Proof){
 if($Settings.navigationType -cne 'map' -or $Settings.expectedEvent.warId -ne 9206 -or $Settings.expectedEvent.eventId -ne 80632 -or $State.activeQuest -or $State.pending -or $State.missionRouteContext -or $State.requiredDefenseRoute -or $State.laterDefenseRoute){throw 'Eleventh recenter has no unique saved camera context'}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $key -cne 'mapCameraPending' -and $null -ne $State[$key]){throw 'Another pending action prevents eleventh recenter confirmation'}}
 $held=$State.mapCameraPending
 if(-not $held -or $State.before.QuestId -ne 94162310 -or $State.before.Owner -ne $held.progress.Owner -or $Proof.kind -cne 'eleventh-map-recenter' -or $Proof.questId -ne 94162311 -or $Proof.spotId -ne 920600 -or $Proof.inputSent -ne 0 -or $Proof.proof -cne 'same-owned-eleventh-map-two-axis-recenter-and-unchanged-progress-twice'){throw 'Eleventh recenter confirmation has no matching saved intent'}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$held.target.$key -cne [string]$Proof.target.$key){throw 'Eleventh recenter receipt session changed'}}
 Assert-FgoEleventhMapRecenterDestination $held $Proof.source $Proof.selection $Proof.progress $Proof.tenth $Proof.inventory
}
function Resume-FgoMainMapCamera($Flow,$Expected,$State,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 $held=$State.mapCameraPending
 if(Test-FgoEleventhMapRecenterProfile $held){
  & $CheckLimit;$current=$Flow.reader.ReadEventMap(9206)
  if($current.CameraRect[0] -ne $held.source.CameraRect[0]){
   $proof=Confirm-FgoEleventhMapRecenter $Flow $Expected $held $CheckLimit
   try{& $Record 'eleventh-map-recenter-confirmed' $proof}catch{$State.mapCameraPending=$held;throw};return
  }
 }
 Complete-FgoMainMapCameraPending $Flow $Expected $held $CheckLimit $Record
}
