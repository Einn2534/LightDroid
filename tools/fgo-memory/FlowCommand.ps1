function Get-FgoButtonTouchPoint {
 param($Button,[ValidateSet('Center','Right')][string]$HorizontalPosition='Center')
 $x=$Button.X;$y=$Button.Y
 if($HorizontalPosition -eq 'Right'){
  $x=($Button.X+$Button.Right)/2
  if($x -le $Button.Left+2 -or $x -ge $Button.Right-2 -or $y -le $Button.Top+2 -or $y -ge $Button.Bottom-2){throw 'The owned button has no interior touch area'}
 }
 $x=[int][Math]::Round($x);$y=[int][Math]::Round($y)
 if($x -lt 1 -or $x -gt 1278 -or $y -lt 1 -or $y -gt 718){throw 'Memory-derived button is outside the supported viewport'}
 return @{X=$x;Y=$y}
}
function Test-FgoWidgetCoversPoint($Widget,[double]$X,[double]$Y){
 if($Widget.VisibleBoundsKnown){return $Widget.VisibleLeft -lt $X -and $Widget.VisibleRight -gt $X -and $Widget.VisibleTop -lt $Y -and $Widget.VisibleBottom -gt $Y}
 return $Widget.Left -lt $X -and $Widget.Right -gt $X -and $Widget.Top -lt $Y -and $Widget.Bottom -gt $Y
}
function Get-FgoMemoryButton {
 param($Snapshot,[Parameter(Mandatory)][string]$Text,[string]$RequiredText,[string]$Type='UILabel',[ValidateSet('Center','Right')][string]$HorizontalPosition='Center',[ulong]$OwnedAddress=0,[ulong]$OwnedPanel=0)
 if($Snapshot.Status -ne 'matched' -or $Snapshot.SceneChanging){throw 'Game UI is not stable'}
 if([bool]$OwnedAddress -ne [bool]$OwnedPanel){throw 'Owned button requires both address and panel'}
 $buttons=@($Snapshot.Widgets | Where-Object {$_.Type -eq $Type -and $_.Text -ceq $Text -and $_.CenterVisible -and $_.GeometrySupportsInput -ne $false})
 if($OwnedAddress){$buttons=@($buttons|Where-Object {$_.Address -eq $OwnedAddress -and $_.Panel -eq $OwnedPanel -and $_.FullyVisible -and $_.GeometrySupportsInput})}
 if($RequiredText){$buttons=@($buttons|Where-Object {$candidate=$_;@($Snapshot.Widgets|Where-Object {$_.Panel -eq $candidate.Panel -and $_.Text -and $_.Text.Contains($RequiredText)}).Count -gt 0})}
 if($buttons.Count -ne 1){throw "Expected one live button '$Text', found $($buttons.Count)"}
 $b=$buttons[0]
 $point=Get-FgoButtonTouchPoint $b $HorizontalPosition
 $higher=@($Snapshot.Widgets | Where-Object {$_.PanelDepth -gt $b.PanelDepth -and (Test-FgoWidgetCoversPoint $_ $point.X $point.Y) -and -not (Test-FgoNonBlockingDecoration $Snapshot $_)})
 if($higher.Count){throw 'Another active UI panel covers the button'}
 if($b.X -lt 1 -or $b.X -gt 1278 -or $b.Y -lt 1 -or $b.Y -gt 718){throw 'Memory-derived button is outside the supported viewport'}
 return $b
}
function Test-FgoNonBlockingDecoration($Snapshot,$Widget){
 # The cost strip's transparent sprite rectangle overlaps Quest Start in this
 # verified party layout. It is not a modal or an input surface.
 return $Snapshot.Scene -eq 'PartyOrganizationRootComponent' -and $Snapshot.SceneState -eq 'WaitQuest' -and $Widget.Type -eq 'UISprite' -and $Widget.Text -ceq 'img_bg_totalcost'
}
function Get-FgoConfirmationAp($Snapshot,[string]$ButtonText,[switch]$AllowZeroCost){
 $button=Get-FgoMemoryButton $Snapshot $ButtonText
 $labels=@($Snapshot.Widgets|Where-Object {$_.Panel -eq $button.Panel -and $_.Type -eq 'UILabel' -and $_.CenterVisible})
 $values=@{}
 foreach($key in @('AP 現在：','AP 消費：')){
  $anchor=@($labels|Where-Object Text -CEQ $key)
  if($anchor.Count -ne 1){throw 'AP labels are unavailable in the current quest confirmation'}
  $row=@($labels|Where-Object {[Math]::Abs($_.Y-$anchor[0].Y) -lt 3 -and $_.X -gt $anchor[0].X -and (($_.Text -replace '\[(?:[0-9a-fA-F]{6}|-)\]','') -match '^\d+(?:/\d+)?$')})
  if($row.Count -ne 1){throw 'AP value is ambiguous in the owned dialog row'}
  $plain=$row[0].Text -replace '\[(?:[0-9a-fA-F]{6}|-)\]','';$values[$key]=[int]($plain.Split('/')[0])
 }
 if($values['AP 消費：'] -lt 0 -or ($values['AP 消費：'] -eq 0 -and -not $AllowZeroCost)){throw 'Unsupported quest AP cost'}
 return @{source='host-memory';panel=$button.Panel;current=$values['AP 現在：'];cost=$values['AP 消費：'];enough=($values['AP 現在：'] -ge $values['AP 消費：'])}
}
function Get-FgoConfirmationStormPods($Snapshot,[string]$ButtonText){
 $button=Get-FgoMemoryButton $Snapshot $ButtonText
 $labels=@($Snapshot.Widgets|Where-Object {$_.Panel -eq $button.Panel -and $_.Type -eq 'UILabel' -and $_.CenterVisible})
 $values=@{}
 foreach($key in @('ストーム・ポッド 所持：','ストーム・ポッド 消費：')){
  $anchor=@($labels|Where-Object Text -CEQ $key)
  if($anchor.Count -ne 1){throw 'Storm pod labels are unavailable in the current quest confirmation'}
  $row=@($labels|Where-Object {[Math]::Abs($_.Y-$anchor[0].Y) -lt 3 -and $_.X -gt $anchor[0].X -and (($_.Text -replace '\[(?:[0-9a-fA-F]{6}|-)\]','') -match '^\d+$')})
  if($row.Count -ne 1){throw 'Storm pod value is ambiguous in the owned dialog row'}
  $values[$key]=[int]($row[0].Text -replace '\[(?:[0-9a-fA-F]{6}|-)\]','')
 }
 if($values['ストーム・ポッド 消費：'] -notin @(0,1)){throw 'Unsupported storm pod cost'}
 return @{source='host-memory';panel=$button.Panel;current=$values['ストーム・ポッド 所持：'];cost=$values['ストーム・ポッド 消費：'];enough=($values['ストーム・ポッド 所持：'] -ge $values['ストーム・ポッド 消費：'])}
}
function Assert-FgoFlowInputTarget($Context){
 . (Join-Path $Context.repo 'tools/fgo-memory/Start-FgoAutomationSession.ps1')
 Assert-FgoAutomationProcess $Context
 # Android input is serial-pinned and does not require Windows focus. The
 # emulator may be covered or minimized; FGO must still own Android input.
 function Invoke-FlowAdb([string[]]$Arguments,[int]$TimeoutMs=15000){
  $info=[Diagnostics.ProcessStartInfo]::new($Context.adb);$info.UseShellExecute=$false;$info.CreateNoWindow=$true
  $info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true;$info.StandardOutputEncoding=[Text.Encoding]::UTF8
  foreach($a in (@('-s',$Context.target.device.serial)+$Arguments)){$info.ArgumentList.Add($a)}
  $p=[Diagnostics.Process]::new();$p.StartInfo=$info
  try{
   if(-not $p.Start()){throw 'ADB did not start'}
   $outTask=$p.StandardOutput.ReadToEndAsync();$errTask=$p.StandardError.ReadToEndAsync()
   if(-not $p.WaitForExit($TimeoutMs)){$p.Kill($true);$p.WaitForExit(3000)|Out-Null;throw "ADB command timed out: $($Arguments -join ' ')"}
   $outText=if($outTask.Wait(3000)){$outTask.Result}else{''}
   if($p.ExitCode -ne 0){throw "ADB command failed ($($p.ExitCode))"}
   return $outText
  }finally{$p.Dispose()}
 }
 $activity=Invoke-FlowAdb @('shell','dumpsys','activity','activities')
 if($activity -notmatch 'topResumedActivity=ActivityRecord\{[^\r\n]* com\.aniplex\.fategrandorder/'){throw 'Cannot verify FGO as the foreground Android activity; Windows focus is not required'}
 $size=Invoke-FlowAdb @('shell','wm','size')
 if($size -notmatch '(?:Physical|Override) size: 720x1280'){throw 'Unverified Android viewport'}
}
function Send-FgoFlowTap($Context,[int]$X,[int]$Y){
 $body=@{target=@{deviceIds=@($Context.target.deviceId)};action=@{kind='tap';x=$X;y=$Y}}|ConvertTo-Json -Depth 5
 $response=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec 10)
 if($response.Count -ne 1 -or $response[0].outcome -ne 'success'){throw 'Memory-directed tap failed; no automatic retry'}
}
function Send-FgoFlowBack($Context){
 $body=@{target=@{deviceIds=@($Context.target.deviceId)};action=@{kind='keyevent';value='KEYCODE_BACK'}}|ConvertTo-Json -Depth 5
 $response=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec 10)
 if($response.Count -ne 1 -or $response[0].outcome -ne 'success'){throw 'Memory-directed back failed; no automatic retry'}
}
function Invoke-FgoTitleTouch($Context){
 $before=Read-FgoFlowSnapshot $Context
 if($before.Scene -ne 'TitleRootComponent' -or $before.SceneState -ne 'WaitAction' -or $before.SceneChanging){throw 'Title scene is not awaiting touch'}
 if(@($before.Widgets | Where-Object {$_.PanelDepth -gt 1 -and $_.FullyVisible}).Count){throw 'An overlay is active over the title'}
 Assert-FgoFlowInputTarget $Context
 $fresh=Read-FgoFlowSnapshot $Context
 if($fresh.SceneRoot -ne $before.SceneRoot -or $fresh.SceneState -ne 'WaitAction' -or $fresh.SceneChanging){throw 'Title changed before input'}
 if(@($fresh.Widgets|Where-Object {$_.PanelDepth -gt 1 -and $_.FullyVisible}).Count){throw 'Title overlay appeared before input'}
 # The owned TitleSceneFSM accepts a full-screen touch. Its decorative sprite blinks.
 Send-FgoFlowTap $Context 640 400
 return @{status='sent';source='host-memory';action='title-touch';sceneRoot=$before.SceneRoot;state=$before.SceneState}
}
function Invoke-FgoMemoryButton {
 param($Context,[Parameter(Mandatory)][string]$Text,[string]$RequiredText,[string]$Type='UILabel',[switch]$Preview,[scriptblock]$SnapshotValidator,[scriptblock]$BeforeSend,[ValidateRange(1,718)][int]$MinimumY=1,[ValidateSet('Center','Right')][string]$HorizontalPosition='Center',[ulong]$OwnedAddress=0,[ulong]$OwnedPanel=0)
 . (Join-Path $Context.repo 'tools/fgo-memory/Start-FgoAutomationSession.ps1')
 $before=Read-FgoFlowSnapshot $Context
 if($SnapshotValidator -and -not (& $SnapshotValidator $before)){throw 'Dialog structure changed before input'}
 $button=Get-FgoMemoryButton -Snapshot $before -Text $Text -RequiredText $RequiredText -Type $Type -HorizontalPosition $HorizontalPosition -OwnedAddress $OwnedAddress -OwnedPanel $OwnedPanel
 $pointBefore=Get-FgoButtonTouchPoint $button $HorizontalPosition
 Assert-FgoFlowInputTarget $Context
 $fresh=Read-FgoFlowSnapshot $Context
 if($SnapshotValidator -and -not (& $SnapshotValidator $fresh)){throw 'Dialog structure changed before input'}
 foreach($key in @('SceneManager','SceneRoot','Scene','SceneState')){if($before.$key -cne $fresh.$key){throw 'Scene owner/state changed before input'}}
 $confirmed=Get-FgoMemoryButton -Snapshot $fresh -Text $Text -RequiredText $RequiredText -Type $Type -HorizontalPosition $HorizontalPosition -OwnedAddress $OwnedAddress -OwnedPanel $OwnedPanel
 foreach($key in @('Address','Panel','Type','Text','PanelDepth')){if($button.$key -cne $confirmed.$key){throw 'Button identity changed before input'}}
 if([Math]::Abs($button.X-$confirmed.X) -gt 0.5 -or [Math]::Abs($button.Y-$confirmed.Y) -gt 0.5){throw 'Button moved before input'}
 $point=Get-FgoButtonTouchPoint $confirmed $HorizontalPosition
 if($pointBefore.X -ne $point.X -or $pointBefore.Y -ne $point.Y){throw 'Button moved before input'}
 $x=$point.X;$y=$point.Y
 if($y -lt $MinimumY){
  $y=$MinimumY
  if($y -le $confirmed.Top+2 -or $y -ge $confirmed.Bottom-2){throw 'The owned button has no touch area below the excluded top strip'}
  if(@($fresh.Widgets|Where-Object {$_.PanelDepth -gt $confirmed.PanelDepth -and $_.Left -lt $x -and $_.Right -gt $x -and $_.Top -lt $y -and $_.Bottom -gt $y -and -not(Test-FgoNonBlockingDecoration $fresh $_)}).Count){throw 'Another active UI panel covers the selected button touch area'}
 }
 if($Preview){return @{status='preview';source='host-memory';text=$Text;x=$x;y=$y;address=$confirmed.Address;panel=$confirmed.Panel}}
 if($BeforeSend){& $BeforeSend $confirmed $fresh}
 Send-FgoFlowTap $Context $x $y
 return @{status='sent';source='host-memory';text=$Text;x=$x;y=$y;address=$confirmed.Address;panel=$confirmed.Panel}
}
function Assert-FgoWidgetUncovered($Snapshot,$Button){
 if(-not $Button -or -not $Button.CenterVisible -or $Button.GeometrySupportsInput -eq $false){throw 'The owned control is not visible with verified input geometry'}
 $covered=@($Snapshot.Widgets | Where-Object {$_.PanelDepth -gt $Button.PanelDepth -and $_.Left -lt $Button.X -and $_.Right -gt $Button.X -and $_.Top -lt $Button.Y -and $_.Bottom -gt $Button.Y})
 if($covered.Count){throw 'An overlay covers the owned control'}
}
function Test-FgoOpenedQuestConfirmation($Snapshot,$Terminal,$Row){
 if(-not @($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UILabel' -and $_.Text -ceq 'クエストを開始' -and $_.CenterVisible}).Count){return $false}
 if($Snapshot.Status -cne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -cne 'TerminalSceneComponent' -or $Snapshot.SceneRoot -ne $Terminal.Root){throw 'Quest confirmation scene changed before input'}
 $button=Get-FgoMemoryButton $Snapshot 'クエストを開始' -RequiredText $Row.Name
 if(@($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UILabel' -and $_.Panel -eq $button.Panel -and $_.Text -ceq $Row.Name -and $_.CenterVisible}).Count -ne 1){throw 'Opened quest confirmation does not identify the requested quest'}
 return $true
}
function Invoke-FgoQuestRow {
 param($Context,[string]$Name='冠位研鑽戦〔エクストラⅡ〕 水Ⅶ',[switch]$AcceptOpenedConfirmation,[int]$ExpectedQuestId)
 $deadline=[DateTimeOffset]::UtcNow.AddSeconds(8)
 do {
  $before=(Read-FgoFlowData $Context Terminal);$q=@($before.Quests|Where-Object Name -CEQ $Name)
  if(-not $before.InputEnabled -or $q.Count -ne 1 -or $before.GrandWarId -ne $q[0].WarId){throw 'Requested grand quest is not available in the current list'}
  if($ExpectedQuestId -and $q[0].QuestId -ne $ExpectedQuestId){throw 'The live quest ID differs from the requested quest'}
  $q=$q[0];$screen=Read-FgoFlowSnapshot $Context
  # Verified AP recovery can open this dialog automatically after the list
  # briefly reappears. Recognize it before either input guard; never tap through it.
  if($AcceptOpenedConfirmation -and (Test-FgoOpenedQuestConfirmation $screen $before $q)){
   return @{status='already-confirmed';source='host-memory';action='quest-confirmation-open';questId=$q.QuestId;name=$q.Name;root=$before.Root;inputSent=$false}
  }
  Assert-FgoWidgetUncovered $screen $q.Button
  Assert-FgoFlowInputTarget $Context
  $fresh=(Read-FgoFlowData $Context Terminal);$next=@($fresh.Quests|Where-Object Name -CEQ $Name)
  if(-not $fresh.InputEnabled -or $fresh.Root -ne $before.Root -or $fresh.Manager -ne $before.Manager -or $next.Count -ne 1){throw 'Quest list changed'}
  $next=$next[0]
  foreach($key in @('Row','Info','Entity','View','QuestId','WarId','Name')){if($q.$key -cne $next.$key){throw 'Quest row changed before input'}}
  if(-not $next.Button -or $q.Button.Address -ne $next.Button.Address){throw 'Quest button changed'}
  if([Math]::Abs($q.Button.X-$next.Button.X) -gt 0.5 -or [Math]::Abs($q.Button.Y-$next.Button.Y) -gt 0.5){
   # The list can still be animating after the quest first appears. Retry only
   # these pre-input reads; never resend a tap with uncertain delivery.
   Start-Sleep -Milliseconds 250
   continue
  }
  $screen=Read-FgoFlowSnapshot $Context
  if($AcceptOpenedConfirmation -and (Test-FgoOpenedQuestConfirmation $screen $fresh $next)){
   return @{status='already-confirmed';source='host-memory';action='quest-confirmation-open';questId=$next.QuestId;name=$next.Name;root=$fresh.Root;inputSent=$false}
  }
  Assert-FgoWidgetUncovered $screen $next.Button
  Send-FgoFlowTap $Context ([int]$next.Button.X) ([int]$next.Button.Y)
  return @{status='sent';source='host-memory';action='select-quest';questId=$q.QuestId;name=$q.Name;root=$fresh.Root;manager=$fresh.Manager;info=$next.Info;entity=$next.Entity;warId=$next.WarId}
 }while([DateTimeOffset]::UtcNow -lt $deadline)
 throw 'Quest button did not settle before input'
}
function Get-FgoQuestScrollDirection($Terminal,[string]$QuestName){
 $rows=@($Terminal.Quests)
 if(-not $rows.Count){throw 'Requested grand quest is not available for scrolling'}
 $targets=@(0..($rows.Count-1)|Where-Object {$rows[$_].Name -ceq $QuestName})
 if(-not $Terminal.InputEnabled -or $targets.Count -ne 1 -or $Terminal.GrandWarId -ne $rows[$targets[0]].WarId){throw 'Requested grand quest is not available for scrolling'}
 $target=$rows[$targets[0]];$v=$Terminal.Viewport
 if(-not $v){throw 'Quest list viewport is unavailable'}
 if($target.Button){
  if($target.Button.CenterVisible){return 'Visible'}
  if($target.Button.Y -lt ($v.Top+12)){return 'Up'}
  if($target.Button.Y -gt ([Math]::Min(708,$v.Bottom-12))){return 'Down'}
  throw 'Quest title is outside the verified horizontal viewport'
 }
 $visible=@(0..($rows.Count-1)|Where-Object {$rows[$_].Button -and $rows[$_].Button.CenterVisible})
 if(-not $visible.Count){throw 'Quest list has no visible rows to determine scroll direction'}
 for($i=1;$i -lt $visible.Count;$i++){
  if($rows[$visible[$i]].Button.Y -le $rows[$visible[$i-1]].Button.Y){throw 'Visible quest order disagrees with the current list'}
 }
 if($targets[0] -lt $visible[0]){return 'Up'}
 if($targets[0] -gt $visible[-1]){return 'Down'}
 throw 'Requested quest has no visible control between visible rows'
}
function Invoke-FgoListScroll {
 param($Context,[scriptblock]$ReadList,[ValidateSet('Down','Up')][string]$Direction='Down',[string]$QuestName,[ValidateRange(0.15,0.85)][double]$HorizontalFraction=0.5)
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30)
 do{
 $before=& $ReadList
 if(-not $before.InputEnabled -or $before.Fsm -ne 'WaitInput'){Start-Sleep -Milliseconds 300;continue}
 Assert-FgoFlowInputTarget $Context
 $fresh=& $ReadList
 foreach($key in @('Root','Manager','State','InputState','GrandRoot','GrandWarId','SceneState')){if($fresh.$key -ne $before.$key){throw 'List owner changed before scroll'}}
 if(-not $fresh.InputEnabled -or $fresh.Fsm -ne 'WaitInput'){Start-Sleep -Milliseconds 300;continue}
 if($QuestName){
  $questDirection=Get-FgoQuestScrollDirection $fresh $QuestName
  if($questDirection -eq 'Visible'){return @{status='already-visible';source='host-memory';manager=$fresh.Manager;name=$QuestName}}
  $Direction=$questDirection
 }
 $v=$fresh.Viewport;$x=[int]($v.Left+($v.Right-$v.Left)*$HorizontalFraction);$top=[int]($v.Top+60);$bottom=[int]($v.Bottom-60)
 $ui=Read-FgoFlowSnapshot $Context
 $panelWidgets=@($ui.Widgets|Where-Object Panel -eq $v.Panel)
 if(-not $panelWidgets.Count){throw 'List panel has no active widgets'}
 $depth=$panelWidgets[0].PanelDepth
 if(@($ui.Widgets|Where-Object {$_.PanelDepth -gt $depth -and $_.Left -lt $x -and $_.Right -gt $x -and $_.Top -lt $bottom -and $_.Bottom -gt $top}).Count){Start-Sleep -Milliseconds 300;continue}
 $y1=$bottom;$y2=$top;if($Direction -eq 'Up'){$y1=$top;$y2=$bottom}
 $body=@{target=@{deviceIds=@($Context.target.deviceId)};action=@{kind='swipe';x=$x;y=$y1;x2=$x;y2=$y2;durationMs=450}}|ConvertTo-Json -Depth 5
 if($Context.eventPath){
  $details=@{manager=$fresh.Manager;x=$x;y1=$y1;y2=$y2;direction=$Direction}
  if($QuestName){
   $details.target=@($fresh.Quests|Where-Object Name -CEQ $QuestName|Select-Object Name,QuestId,Button)[0]
   $details.visible=@($fresh.Quests|Where-Object {$_.Button -and $_.Button.CenterVisible}|Select-Object Name,QuestId,@{Name='y';Expression={$_.Button.Y}})
  }
  @{at=[DateTimeOffset]::UtcNow.ToString('o');source='host-memory';action='scroll-attempt';data=$details}|ConvertTo-Json -Compress -Depth 6|Add-Content -LiteralPath $Context.eventPath -Encoding utf8
 }
 $response=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec 10)
 if($response.Count -ne 1 -or $response[0].outcome -ne 'success'){
  $receipt=if($response.Count -eq 1){$response[0]}else{$null}
  $stderr=([string]$receipt.standardError).Trim() -replace '\s+',' '
  if($stderr.Length -gt 500){$stderr=$stderr.Substring(0,500)}
  $details=@{responseCount=$response.Count;outcome=$receipt.outcome;exitCode=$receipt.exitCode;standardError=$stderr}
  if($Context.eventPath){@{at=[DateTimeOffset]::UtcNow.ToString('o');source='host-memory';action='scroll-rejected';data=$details}|ConvertTo-Json -Compress -Depth 5|Add-Content -LiteralPath $Context.eventPath -Encoding utf8}
  throw ('Scroll delivery was not confirmed: '+($details|ConvertTo-Json -Compress))
 }
 return @{status='sent';source='host-memory';action='scroll';manager=$fresh.Manager;x=$x;y1=$y1;y2=$y2}
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'List did not become ready for one verified scroll; no input was sent'
}
function Invoke-FgoShopOffer($Context,[int]$ShopId){
 $before=(Read-FgoFlowData $Context Shop);$offer=@($before.Offers|Where-Object ShopId -eq $ShopId)
 if($before.State -ne 2 -or $before.Fsm -ne 'WaitInput' -or -not $before.InputEnabled -or $offer.Count -ne 1){throw 'Storm pod exchange is not ready'}
 $offer=$offer[0];Assert-FgoWidgetUncovered (Read-FgoFlowSnapshot $Context) $offer.Button
 Assert-FgoFlowInputTarget $Context
 $fresh=(Read-FgoFlowData $Context Shop);$next=@($fresh.Offers|Where-Object ShopId -eq $ShopId)
 if($fresh.Root -ne $before.Root -or $fresh.Manager -ne $before.Manager -or $fresh.State -ne 2 -or $fresh.Fsm -ne 'WaitInput' -or -not $fresh.InputEnabled -or $next.Count -ne 1){throw 'Shop changed before selection'}
 $next=$next[0]
 foreach($key in @('Row','Entity','View','Price','ItemId','SetNum','PayType','AlreadyBought')){if($offer.$key -ne $next.$key){throw 'Exchange offer changed'}}
 if(-not $next.Button -or $offer.Button.Address -ne $next.Button.Address -or [Math]::Abs($offer.Button.X-$next.Button.X) -gt 0.5 -or [Math]::Abs($offer.Button.Y-$next.Button.Y) -gt 0.5){throw 'Shop button moved'}
 Assert-FgoWidgetUncovered (Read-FgoFlowSnapshot $Context) $next.Button
 Send-FgoFlowTap $Context ([int]$next.Button.X) ([int]$next.Button.Y)
 return @{status='sent';source='host-memory';action='open-exchange-confirmation';shopId=$ShopId;itemId=$offer.ItemId;price=$offer.Price;row=$offer.Row}
}
function Set-FgoExchangeQuantity($Context,[int]$Count){
 $initial=(Read-FgoFlowData $Context ExchangeConfirmation)
 if($Count -lt 1 -or $Count -gt 9 -or $Count -gt $initial.MaximumCount){throw 'Requested quantity exceeds the live exchange limit'}
 for($attempt=0;$attempt -lt 9;$attempt++){
  $before=(Read-FgoFlowData $Context ExchangeConfirmation)
  if($before.Entity -ne $initial.Entity -or $before.Menu -ne $initial.Menu -or $before.UnitPrice -ne $initial.UnitPrice){throw 'Exchange offer changed while setting quantity'}
  if($before.Count -eq $Count){return $before}
  $delta=if($before.Count -lt $Count){1}else{-1};$sprite=if($delta -eq 1){'img_button_plus'}else{'img_button_minus'}
  $null=Invoke-FgoMemoryButton -Context $Context -Text $sprite -Type UISprite -RequiredText 'ストーム・ポッド'
  Start-Sleep -Milliseconds 250
  $after=(Read-FgoFlowData $Context ExchangeConfirmation)
  if($after.Menu -ne $before.Menu -or $after.Entity -ne $before.Entity -or $after.Count -ne ($before.Count+$delta)){throw 'Exchange quantity change was not confirmed; no retry'}
 }
 throw 'Could not set the requested exchange quantity'
}
function Invoke-FgoConfirmedExchange($Context,[int]$Count){
 $before=(Read-FgoFlowData $Context ExchangeConfirmation);$inventory=(Read-FgoFlowData $Context Inventory)
 if($before.Count -ne $Count -or $Count -lt 1 -or $Count -gt 9 -or $before.ItemId -ne $inventory.ItemId -or $before.UnitPrice -ne 10 -or $inventory.ManaPrisms -lt $Count*$before.UnitPrice){throw 'Exchange item, quantity, price or balance could not be verified'}
 Assert-FgoWidgetUncovered (Read-FgoFlowSnapshot $Context) $before.ConfirmButton
 Assert-FgoFlowInputTarget $Context
 $fresh=(Read-FgoFlowData $Context ExchangeConfirmation)
 foreach($key in @('Root','Menu','Entity','ShopId','ItemId','Count','UnitPrice','MaximumCount')){if($before.$key -ne $fresh.$key){throw 'Exchange changed before confirmation'}}
 if($before.ConfirmButton.Address -ne $fresh.ConfirmButton.Address -or [Math]::Abs($before.ConfirmButton.X-$fresh.ConfirmButton.X) -gt 0.5 -or [Math]::Abs($before.ConfirmButton.Y-$fresh.ConfirmButton.Y) -gt 0.5){throw 'Exchange button changed'}
 Assert-FgoWidgetUncovered (Read-FgoFlowSnapshot $Context) $fresh.ConfirmButton
 Send-FgoFlowTap $Context ([int]$fresh.ConfirmButton.X) ([int]$fresh.ConfirmButton.Y)
 $deadline=[DateTimeOffset]::Now.AddSeconds(30);$lastError=$null
 do{
  Start-Sleep -Milliseconds 400
  try{
   $after=(Read-FgoFlowData $Context Inventory)
   if($after.ItemId -eq $inventory.ItemId -and $after.StormPods -eq $inventory.StormPods+$Count -and $after.ManaPrisms -eq $inventory.ManaPrisms-$Count*$before.UnitPrice){
    return @{status='exchanged';source='host-memory';itemId=$before.ItemId;shopId=$before.ShopId;count=$Count;stormPodsBefore=$inventory.StormPods;stormPodsAfter=$after.StormPods;manaBefore=$inventory.ManaPrisms;manaAfter=$after.ManaPrisms}
   }
  }catch{$lastError=$_.Exception.GetBaseException().Message}
 }while([DateTimeOffset]::Now -lt $deadline)
 throw "Exchange delivery was sent but inventory/currency receipt is unconfirmed; no retry. $lastError"
}

