# Scroll an owned, already claimable mission into view; claims stay separate.
function Read-FgoEventMissionScrollList($Context,$Expected,[int]$MissionId,[scriptblock]$CheckLimit={}){
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30)
 do{
  & $CheckLimit
  try{return $Context.reader.ReadEventMissionList([int]$Expected.warId,[int]$Expected.eventId,$MissionId)}catch{
   if($_.Exception.GetBaseException().Message -notin @('Mission list is moving','Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 250
  }
 }while($true)
}
function Get-FgoEventMissionScrollProof($List){
 $source=@(foreach($r in $List.Rows){[ordered]@{row=$r.Row;entity=$r.Entity;id=$r.Id;number=$r.Number;sortIndex=$r.SortIndex;status=$r.Status;target=$r.Target;progress=$r.Progress;message=$r.Message}})|ConvertTo-Json -Depth 4 -Compress
 $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($source)))
 return @{root=$List.Root;manager=$List.Manager;scroll=$List.Scroll;owner=$List.Owner;eventId=$List.EventId;missionId=$List.MissionId;source=$hash;viewport=$List.Viewport;
  visible=@(foreach($r in $List.Rows){if($r.Surface -and $r.Surface.CenterVisible){@{id=$r.Id;sortIndex=$r.SortIndex;y=$r.Surface.Y}}})}
}
function Assert-FgoEventMissionScrollOwner($Before,$After){
 foreach($key in @('root','manager','scroll','owner','eventId','missionId','source')){if(-not $Before.$key -or $Before.$key -cne $After.$key){throw "Mission scroll owner changed: $key"}}
 foreach($key in @('Manager','Panel')){if($Before.viewport.$key -cne $After.viewport.$key){throw 'Mission scroll viewport changed'}}
 foreach($key in @('Left','Top','Right','Bottom')){
  $old=[double]$Before.viewport.$key;$new=[double]$After.viewport.$key
  if(-not [double]::IsFinite($old) -or -not [double]::IsFinite($new) -or [Math]::Abs($old-$new) -gt 0.01){throw 'Mission scroll viewport changed'}
 }
}
function Get-FgoEventMissionScrollPlan($List){
 $target=@($List.Rows|Where-Object Id -eq $List.MissionId)
 if($target.Count -ne 1 -or $target[0].EventId -ne $List.EventId -or $target[0].Status -ne 3 -or $target[0].Target -le 0 -or $target[0].Progress -lt $target[0].Target){throw 'Mission scroll target is not claimable'}
 if($target[0].Button){return $null}
 $visible=@($List.Rows|Where-Object {$_.Surface -and $_.Surface.FullyVisible -and $_.Surface.CenterVisible -and $_.Surface.GeometrySupportsInput}|Sort-Object SortIndex)
 if(-not $visible.Count){throw 'No fully visible owned mission drag surface'}
 $up=$target[0].SortIndex -lt $visible[0].SortIndex
 if(-not $up -and $target[0].SortIndex -le $visible[-1].SortIndex){throw 'Mission target has no claim button between fully visible rows'}
 $anchor=if($up){$visible[0]}else{$visible[-1]};$w=$anchor.Surface;$v=$List.Viewport
 foreach($value in @($w.X,$w.Y,$w.Left,$w.Right,$w.Top,$w.Bottom,$v.Left,$v.Top,$v.Right,$v.Bottom)){if(-not [double]::IsFinite([double]$value)){throw 'Invalid mission scroll geometry'}}
 if($w.Panel -ne $v.Panel -or $w.Left -lt $v.Left+1 -or $w.Right -gt $v.Right-1 -or $w.Top -lt $v.Top+1 -or $w.Bottom -gt $v.Bottom-1){throw 'Mission drag surface leaves its viewport'}
 $x=[int][Math]::Round($w.X);$y=[int][Math]::Round($w.Y)
 $distance=[int][Math]::Floor([Math]::Min(300,$(if($up){$v.Bottom-20-$y}else{$y-($v.Top+20)})))
 if($distance -lt 160 -or $x -le $w.Left+12 -or $x -ge $w.Right-12 -or $y -lt 58 -or $y -gt 708){throw 'Mission drag path is too short or unsupported'}
 $end=$y+$(if($up){$distance}else{-$distance})
 if($end -lt 58 -or $end -gt 708){throw 'Mission drag leaves the game viewport'}
 return @{direction=$(if($up){'Up'}else{'Down'});anchor=$anchor;action=@{kind='swipe';x=$x;y=$y;x2=$x;y2=$end;durationMs=800};before=(Get-FgoEventMissionScrollProof $List)}
}
function Test-FgoEventMissionScrollMoved($Pending,$After){
 Assert-FgoEventMissionScrollOwner $Pending.before $After
 $before=@($Pending.before.visible);$now=@($After.visible)
 if(-not $before.Count -or -not $now.Count){return $false}
 $deltas=@(foreach($r in $before){$match=@($now|Where-Object id -eq $r.id);if($match.Count -eq 1){[double]$match[0].y-[double]$r.y}})
 if($Pending.direction -ceq 'Up'){
  if($deltas.Count){return @($deltas|Where-Object {$_ -lt 8}).Count -eq 0}
  return ($now.sortIndex|Measure-Object -Maximum).Maximum -lt ($before.sortIndex|Measure-Object -Minimum).Minimum
 }
 if($Pending.direction -cne 'Down'){throw 'Invalid saved mission scroll direction'}
 if($deltas.Count){return @($deltas|Where-Object {$_ -gt -8}).Count -eq 0}
 return ($now.sortIndex|Measure-Object -Minimum).Minimum -gt ($before.sortIndex|Measure-Object -Maximum).Maximum
}
function Confirm-FgoEventMissionScrollPending($Context,$Expected,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 if($Pending.kind -cne 'mission-scroll' -or $Pending.before.eventId -ne $Expected.eventId -or $Pending.direction -cnotin @('Up','Down')){throw 'Saved mission scroll has no unique event owner'}
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$stable=0
 do{
  & $CheckLimit;$list=Read-FgoEventMissionScrollList $Context $Expected $Pending.before.missionId $CheckLimit
  $after=Get-FgoEventMissionScrollProof $list
  if(Test-FgoEventMissionScrollMoved $Pending $after){$stable++}else{$stable=0}
  if($stable -ge 2){& $Record 'mission-scroll-input-confirmed' @{kind='mission-scroll';missionId=$list.MissionId;proof='same-owned-source-and-directional-movement-twice';after=$after;inputSent=0};return}
  Start-Sleep -Milliseconds 300
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Mission scroll movement is unconfirmed; no retry'
}
function Show-FgoEventMission {
 param($Context,$Expected,[int]$MissionId,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview)
 Assert-FgoEventMapRuntime $Context
 for($i=0;$i -lt 60;$i++){
  & $CheckLimit;$list=Read-FgoEventMissionScrollList $Context $Expected $MissionId $CheckLimit;$plan=Get-FgoEventMissionScrollPlan $list
  if(-not $plan){return}
  Assert-FgoFlowInputTarget $Context
  $fresh=Read-FgoEventMissionScrollList $Context $Expected $MissionId $CheckLimit;$next=Get-FgoEventMissionScrollPlan $fresh
  if(-not $next){return}
  Assert-FgoEventMissionScrollOwner $plan.before $next.before
  foreach($key in @('Row','Entity','View','SortIndex')){if($plan.anchor.$key -ne $next.anchor.$key){throw 'Mission drag anchor changed'}}
  foreach($key in @('x','y','x2','y2')){if([Math]::Abs($plan.action.$key-$next.action.$key) -gt 1){throw 'Mission drag surface moved'}}
  $ui=Read-FgoFlowSnapshot $Context
  if($ui.SceneChanging -or $ui.Scene -cne 'EventRewardRootComponent' -or $ui.SceneState -cne 'Wait_Action' -or $ui.SceneRoot -ne $fresh.Root){throw 'Mission scene changed before scroll'}
  $a=$next.action;$top=[Math]::Min($a.y,$a.y2);$bottom=[Math]::Max($a.y,$a.y2)
  if(@($ui.Widgets|Where-Object {$_.PanelDepth -gt $next.anchor.Surface.PanelDepth -and $_.Left -lt $a.x -and $_.Right -gt $a.x -and $_.Top -lt $bottom -and $_.Bottom -gt $top}).Count){throw 'An overlay covers the mission drag path'}
  if($Preview){return @{status='preview';plan=$next;inputSent=0}}
  $pending=@{kind='mission-scroll';direction=$next.direction;before=$next.before;action=$a}
  & $CheckLimit;& $Record 'mission-scroll-input-attempt' $pending
  $body=@{target=@{deviceIds=@($Context.target.deviceId)};action=$a}|ConvertTo-Json -Depth 5
  $sent=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec 10)
  if($sent.Count -ne 1 -or $sent[0].outcome -ne 'success'){throw 'Mission scroll delivery is uncertain; no retry'}
  Confirm-FgoEventMissionScrollPending $Context $Expected $pending $CheckLimit $Record
 }
 throw 'Mission visibility scroll limit reached'
}
