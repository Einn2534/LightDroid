# CLEAR has a filtered native sort list, including rewards just received.
# Reuse geometry proofs, while retaining the ALL reader and its journal unchanged.
function Get-FgoClearMissionScrollProof($List){
 if($List.FilterMode -ne 1 -or $List.EventId -ne 80632){throw 'Not an owned CLEAR mission list'}
 $proof=Get-FgoEventMissionScrollProof $List;$proof.filterMode=1;return $proof
}
function Assert-FgoClearMissionScrollIntent($Intent){
 $b=$Intent.before;$a=$Intent.action;$w=$Intent.anchor.Surface;$v=$b.viewport
 if($Intent.kind -cne 'mission-clear-scroll' -or $b.filterMode -ne 1 -or $b.eventId -ne 80632 -or $b.missionId -lt 80632001 -or $b.missionId -gt 80632100 -or $Intent.direction -cnotin @('Up','Down') -or $b.source -cnotmatch '^[A-F0-9]{64}$'){throw 'Invalid CLEAR scroll intent'}
 foreach($key in @('root','manager','scroll','owner')){if(-not $b.$key){throw 'Missing CLEAR scroll owner'}}
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if(-not $Intent.target.$key){throw 'Missing CLEAR scroll session'}}
 if($Intent.target.versionCode -ne 503 -or -not $v.Panel -or -not $v.Manager -or $a.kind -cne 'swipe' -or $a.durationMs -ne 800 -or $a.x -ne $a.x2 -or [Math]::Abs($a.y2-$a.y) -lt 160 -or [Math]::Abs($a.y2-$a.y) -gt 300){throw 'Unsupported CLEAR scroll action'}
 foreach($value in @($a.x,$a.y,$a.x2,$a.y2,$w.X,$w.Y,$w.Left,$w.Right,$w.Top,$w.Bottom,$v.Left,$v.Top,$v.Right,$v.Bottom)){if($null -eq $value -or -not [double]::IsFinite([double]$value)){throw 'Invalid CLEAR scroll geometry'}}
 if(($Intent.direction -ceq 'Up') -ne ($a.y2 -gt $a.y) -or $a.y -lt 58 -or $a.y -gt 708 -or $a.y2 -lt 58 -or $a.y2 -gt 708 -or $a.y2 -le $v.Top -or $a.y2 -ge $v.Bottom){throw 'CLEAR scroll direction or bounds changed'}
 if(-not $w.FullyVisible -or -not $w.CenterVisible -or -not $w.GeometrySupportsInput -or $w.Panel -ne $v.Panel -or $w.Left -lt $v.Left+1 -or $w.Right -gt $v.Right-1 -or $w.Top -lt $v.Top+1 -or $w.Bottom -gt $v.Bottom-1 -or $a.x -le $w.Left+12 -or $a.x -ge $w.Right-12 -or [Math]::Abs($a.x-$w.X) -gt 0.5 -or [Math]::Abs($a.y-$w.Y) -gt 0.5){throw 'CLEAR scroll anchor is unsupported'}
 if($Intent.anchor.Root -ne $b.root -or $Intent.anchor.Manager -ne $b.manager -or $Intent.anchor.EventId -ne 80632 -or -not $Intent.anchor.Row -or -not $Intent.anchor.Entity -or -not $Intent.anchor.View){throw 'Foreign CLEAR scroll anchor'}
 $visible=@($b.visible|Where-Object {$_.id -eq $Intent.anchor.Id -and $_.sortIndex -eq $Intent.anchor.SortIndex -and [Math]::Abs($_.y-$w.Y) -le 0.01})
 if($visible.Count -ne 1){throw 'CLEAR scroll anchor missing from source'}
}
function Assert-FgoClearMissionScrollSession($Flow,$Intent){
 Assert-FgoEventMapRuntime $Flow
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Flow.target.$key -cne [string]$Intent.target.$key){throw 'CLEAR scroll belongs to another session'}}
}
function Assert-FgoClearMissionScrollJournal($State,$Settings,$Name,$Data){
 if($Settings.navigationType -cne 'map' -or $Settings.expectedEvent.warId -ne 9206 -or $Settings.expectedEvent.eventId -ne 80632 -or $State.activeQuest -or $State.pending -or $State.missionRouteContext -or $State.requiredDefenseRoute -or $State.laterDefenseRoute){throw 'CLEAR scroll has no unique mission context'}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and ($Name -ceq 'mission-clear-scroll-input-attempt' -or $key -cne 'missionClearScrollPending') -and $null -ne $State[$key]){throw 'Another pending action prevents CLEAR scroll'}}
 $held=if($Name -ceq 'mission-clear-scroll-input-attempt'){$Data}else{$State.missionClearScrollPending}
 Assert-FgoClearMissionScrollIntent $held
 if(-not $State.before.Owner -or $State.before.Owner -ne $held.before.owner){throw 'CLEAR scroll changed saved user owner'}
 if($Name -ceq 'mission-clear-scroll-input-confirmed'){
  if($Data.kind -cne 'mission-clear-scroll' -or $Data.proof -cne 'same-owned-CLEAR-source-and-directional-movement-twice' -or $Data.inputSent -ne 0 -or $Data.after.filterMode -ne 1 -or -not (Test-FgoEventMissionScrollMoved $held $Data.after)){throw 'CLEAR scroll confirmation has no matching input'}
  foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$held.target.$key -cne [string]$Data.target.$key){throw 'CLEAR scroll receipt session changed'}}
 }elseif($Name -cne 'mission-clear-scroll-input-attempt'){throw 'Unknown CLEAR scroll journal event'}
}
function Confirm-FgoClearMissionScrollPending($Flow,$Expected,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 Assert-FgoClearMissionScrollIntent $Pending
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632){throw 'Unsupported CLEAR scroll event'}
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30);$last=$null
 do{
  & $CheckLimit;Assert-FgoClearMissionScrollSession $Flow $Pending
  try{$list=$Flow.reader.ReadEventMissionClearList(9206,80632,[int]$Pending.before.missionId)}catch{
   if($_.Exception.GetBaseException().Message -cnotin @('Mission list is moving','Flow state changed during read','Flow changed before snapshot validation') -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 250;continue
  }
  $after=Get-FgoClearMissionScrollProof $list
  if(Test-FgoEventMissionScrollMoved $Pending $after){
   $signature=$after|ConvertTo-Json -Depth 6 -Compress
   if($last -ceq $signature){& $Record 'mission-clear-scroll-input-confirmed' @{kind='mission-clear-scroll';after=$after;target=$Pending.target;proof='same-owned-CLEAR-source-and-directional-movement-twice';inputSent=0};return}
   $last=$signature
  }else{$last=$null}
  Start-Sleep -Milliseconds 300
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'CLEAR scroll movement is unconfirmed; no retry'
}
function Resume-FgoClearMissionScroll($Flow,$Expected,$State,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 $held=$State.missionClearScrollPending
 try{Confirm-FgoClearMissionScrollPending $Flow $Expected $held $CheckLimit $Record}catch{$State.missionClearScrollPending=$held;throw}
}
function Show-FgoClearEventMission {
 param($Flow,$Expected,[int]$MissionId,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview)
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632){throw 'Unsupported CLEAR scroll event'}
 $savedSession=@{};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$savedSession[$key]=$Flow.target.$key}
 for($step=0;$step -lt 60;$step++){
  & $CheckLimit;Assert-FgoEventMapRuntime $Flow
  $initial=$Flow.reader.ReadEventMissionClearList(9206,80632,$MissionId);$plan=Get-FgoEventMissionScrollPlan $initial
  if(-not $plan){return}
  $plan.before=Get-FgoClearMissionScrollProof $initial
  Assert-FgoFlowInputTarget $Flow;& $CheckLimit;Assert-FgoEventMapRuntime $Flow
  # Final source and UI are raw reads. A consistency failure sends nothing.
  $fresh=$Flow.reader.ReadEventMissionClearList(9206,80632,$MissionId);$next=Get-FgoEventMissionScrollPlan $fresh
  if(-not $next){return}
  $next.before=Get-FgoClearMissionScrollProof $fresh
  Assert-FgoEventMissionScrollOwner $plan.before $next.before
  foreach($key in @('Row','Entity','View','SortIndex')){if($plan.anchor.$key -ne $next.anchor.$key){throw 'CLEAR drag anchor changed'}}
  foreach($key in @('x','y','x2','y2')){if([Math]::Abs($plan.action.$key-$next.action.$key) -gt 1){throw 'CLEAR drag surface moved'}}
  $intent=@{kind='mission-clear-scroll';direction=$next.direction;before=$next.before;anchor=$next.anchor;action=$next.action;target=$savedSession}
  Assert-FgoClearMissionScrollIntent $intent
  $ui=$Flow.reader.Read();$a=$next.action;$top=[Math]::Min($a.y,$a.y2);$bottom=[Math]::Max($a.y,$a.y2)
  if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'EventRewardRootComponent' -or $ui.SceneState -cne 'Wait_Action' -or $ui.SceneRoot -ne $fresh.Root){throw 'CLEAR mission scene changed before scroll'}
  $surface=$next.anchor.Surface;$drawn=@($ui.Widgets|Where-Object {$_.Address -eq $surface.Address -and $_.Panel -eq $surface.Panel})
  if($drawn.Count -ne 1 -or -not $drawn[0].FullyVisible -or -not $drawn[0].CenterVisible -or -not $drawn[0].GeometrySupportsInput){throw 'CLEAR drag anchor disappeared from the final UI'}
  foreach($key in @('Type','Text','PanelDepth','Width','Height')){if($surface.$key -cne $drawn[0].$key){throw 'CLEAR drag anchor changed in the final UI'}}
  foreach($key in @('X','Y','Left','Right','Top','Bottom')){if(-not [double]::IsFinite([double]$drawn[0].$key) -or [Math]::Abs($surface.$key-$drawn[0].$key) -gt 0.01){throw 'CLEAR drag anchor moved in the final UI'}}
  if(@($ui.Widgets|Where-Object {$_.PanelDepth -gt $next.anchor.Surface.PanelDepth -and $_.Left -lt $a.x -and $_.Right -gt $a.x -and $_.Top -lt $bottom -and $_.Bottom -gt $top}).Count){throw 'An overlay covers the CLEAR drag path'}
  Assert-FgoFlowInputTarget $Flow;Assert-FgoClearMissionScrollSession $Flow $intent
  if($Preview){return @{status='preview';pending=$intent;inputSent=0}}
  & $CheckLimit;& $Record 'mission-clear-scroll-input-attempt' $intent
  $body=@{target=@{deviceIds=@($Flow.target.deviceId)};action=$a}|ConvertTo-Json -Depth 5
  $sent=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec 10)
  if($sent.Count -ne 1 -or $sent[0].outcome -cne 'success'){throw 'CLEAR scroll delivery is uncertain; no retry'}
  Confirm-FgoClearMissionScrollPending $Flow $Expected $intent $CheckLimit $Record
 }
 throw 'CLEAR mission visibility scroll limit reached'
}
