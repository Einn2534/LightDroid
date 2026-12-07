function Read-FgoEventSnapshot($Context,[scriptblock]$CheckLimit={}){
 $until=[DateTimeOffset]::UtcNow.AddSeconds(45)
 do {
  & $CheckLimit
  try{return Read-FgoFlowSnapshot $Context}catch{
   $why=$_.Exception.GetBaseException().Message
   if($why -notmatch '^Flow snapshot unavailable: (Pointer outside supported user address space|Flow state changed during read|Flow changed before snapshot validation|Destroyed/invalid Unity object|Recycled UI widget)$' -or [DateTimeOffset]::UtcNow -ge $until){throw}
   Start-Sleep -Milliseconds 300
  }
 }while($true)
}
function Read-FgoEventTerminal($Context,[scriptblock]$CheckLimit){
 $last='No stable event folder';$until=[DateTimeOffset]::UtcNow.AddSeconds(30)
 do {
  & $CheckLimit
  try{
   $value=$Context.reader.ReadEventTerminal()
   if($value.WarId -le 0 -or $value.Terminal.InputEnabled){return $value}
   $last='The event list is still disabling quest input'
  }catch{
   $last=$_.Exception.GetBaseException().Message
   if($last -notin @('Scene is changing','Flow state changed during read','Flow changed before snapshot validation','Recycled quest row','Pointer outside supported user address space')){throw}
  }
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw "Event folder is unavailable: $last"
}
function Read-FgoEventProgress($Context,[int]$QuestId,[scriptblock]$CheckLimit){
 for($attempt=0;$attempt -lt 20;$attempt++){
  & $CheckLimit
  try{return $Context.reader.ReadEventProgress($QuestId)}catch{
   if($_.Exception.GetBaseException().Message -notin @('Flow state changed during read','Flow changed before snapshot validation','Pointer outside supported user address space') -or $attempt -eq 19){throw}
   Start-Sleep -Milliseconds 250
  }
 }
}
function Get-FgoEventRewardAction($Ui,[switch]$AllowBattleResult){
 $terminal=$Ui.Scene -ceq 'TerminalSceneComponent' -and $Ui.SceneState -ceq 'Idle'
 if($Ui.Status -ne 'matched' -or $Ui.SceneChanging -or (-not $terminal -and -not ($AllowBattleResult -and $Ui.Scene -ceq 'BattleRootComponent'))){return $null}
 $back=@($Ui.Widgets|Where-Object {$_.CenterVisible -and $_.Type -eq 'UISprite' -and $_.Text -ceq 'btn_servantdetail_return2'})
 if($back.Count -eq 1 -and @($Ui.Widgets|Where-Object {$_.Panel -eq $back[0].Panel -and $_.CenterVisible -and $_.Type -eq 'UILabel' -and $_.Text -ceq '概念礼装'}).Count -eq 1){
  return @{kind='equipment-detail-close';button=$back[0];x=[int][Math]::Round($back[0].X);y=[int][Math]::Round($back[0].Y)}
 }
 if($AllowBattleResult -and $back.Count -eq 1 -and @($Ui.Widgets|Where-Object {$_.Panel -eq $back[0].Panel -and $_.CenterVisible -and $_.Type -eq 'UILabel' -and $_.Text -ceq 'COMMAND CODE'}).Count -eq 1){
  return @{kind='command-code-detail-close';button=$back[0];x=[int][Math]::Round($back[0].X);y=[int][Math]::Round($back[0].Y)}
 }
 $touch=@($Ui.Widgets|Where-Object {$_.CenterVisible -and $_.Type -eq 'UISprite' -and $_.Text -ceq 'img_txt_touchscreen'})
 if($touch.Count -eq 1 -and @($Ui.Widgets|Where-Object {$_.Panel -eq $touch[0].Panel -and $_.Text -ceq 'ef_common_back_01_lattice_re'}).Count -eq 1){
  # The reward's item card occupies the middle of the screen, including the
  # decorative TOUCH SCREEN label. Use the empty right side of its touch area.
  return @{kind='event-reward-touch';button=$touch[0];x=1050;y=650}
 }
 return $null
}
function Invoke-FgoEventReward {
 param($Context,$Before,[scriptblock]$CheckLimit,[scriptblock]$Record,[scriptblock]$ReadBattleReward)
 for($step=0;$step -lt 8;$step++){
  & $CheckLimit;$ui=Read-FgoEventSnapshot $Context $CheckLimit;$action=Get-FgoEventRewardAction $ui -AllowBattleResult:([bool]$ReadBattleReward)
  if(-not $action){return}
  $battleReward=$null;if($ui.Scene -ceq 'BattleRootComponent'){$battleReward=& $ReadBattleReward;if(-not $battleReward -or $battleReward.Root -ne $ui.SceneRoot){throw 'The battle reward has no owned result identity'}}
  if(-not $Before -or -not (Test-FgoEventProgressAdvanced $Before (Read-FgoEventProgress $Context ([int]$Before.QuestId) $CheckLimit))){throw 'An event reward needs confirmed quest completion'}
  Assert-FgoWidgetUncovered $ui $action.button;Assert-FgoFlowInputTarget $Context
  $fresh=Read-FgoEventSnapshot $Context $CheckLimit;$confirmed=Get-FgoEventRewardAction $fresh -AllowBattleResult:([bool]$ReadBattleReward)
  if(-not $confirmed -or $fresh.SceneRoot -ne $ui.SceneRoot -or $confirmed.kind -ne $action.kind -or $confirmed.button.Address -ne $action.button.Address -or $confirmed.button.Panel -ne $action.button.Panel){throw 'Event reward changed before input'}
  if($battleReward){Assert-FgoEventPointAcquisitionSame (& $ReadBattleReward) $battleReward}
  if(@($fresh.Widgets|Where-Object {$_.PanelDepth -gt $confirmed.button.PanelDepth -and $_.Left -lt $confirmed.x -and $_.Right -gt $confirmed.x -and $_.Top -lt $confirmed.y -and $_.Bottom -gt $confirmed.y}).Count){throw 'An overlay covers the event reward touch area'}
  & $CheckLimit;& $Record 'input-attempt' @{kind=$confirmed.kind;questId=$Before.QuestId;widget=$confirmed.button.Address}
  # Android's top input strip can intercept the detail's return control.
  # The owned completed command code reward also accepts BACK.
  if($confirmed.kind -ceq 'command-code-detail-close'){Send-FgoFlowBack $Context}else{Send-FgoFlowTap $Context $confirmed.x $confirmed.y}
  $until=[DateTimeOffset]::UtcNow.AddSeconds(15)
  do {
   & $CheckLimit;Start-Sleep -Milliseconds 250;$after=Read-FgoEventSnapshot $Context $CheckLimit
   if($after.SceneChanging -or -not @($after.Widgets|Where-Object {$_.CenterVisible -and $_.Address -eq $confirmed.button.Address -and $_.Panel -eq $confirmed.button.Panel}).Count){break}
   if([DateTimeOffset]::UtcNow -ge $until){throw 'Event reward input did not advance; no retry'}
  }while($true)
  & $Record 'input-confirmed' @{kind=$confirmed.kind;questId=$Before.QuestId};Start-Sleep -Milliseconds 500
 }
 throw 'Too many event reward screens'
}
function Assert-FgoEventQuestSame($Current,$Before,[switch]$AllowViewRebuild){
 foreach($key in @('QuestId','WarId','Phase','PhaseCount','Type','AfterClear','TouchType','DisplayType','Name','Flags','ConsumeType','Cost')){
  if($Current.$key -cne $Before.$key){throw "Event quest changed before input: $key"}
 }
 foreach($key in @('Row','Info','Entity','View')){if($key -ceq 'View' -and $AllowViewRebuild){continue};if($Current.Row.$key -ne $Before.Row.$key){throw 'Event quest row was recycled'}}
}
function Test-FgoEventUnstartedQuest($Terminal,$Snapshot,$Quest,$Before,$After,[switch]$AllowHome){
 if($Snapshot.Status -cne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -cne 'TerminalSceneComponent' -or $Snapshot.SceneState -cne 'Idle' -or
  $Snapshot.SceneRoot -ne $Terminal.Terminal.Root -or -not $Terminal.Terminal.InputEnabled){return $false}
 if(-not $Before.Owner -or $Before.QuestId -ne $Quest.QuestId -or $Before.Phase -ne $Quest.Phase){return $false}
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($After.$key -ne $Before.$key){return $false}}
 if($AllowHome -and $Terminal.WarId -le 0 -and (Test-FgoTerminalHome $Snapshot $Terminal.Terminal)){return $true}
 if($Terminal.WarId -ne $Quest.WarId -or $Terminal.EventId -le 0){return $false}
 $rows=@($Terminal.Quests|Where-Object QuestId -eq $Quest.QuestId)
 if($rows.Count -ne 1 -or $rows[0].TouchType -ne 1 -or $rows[0].DisplayType -ne 1){return $false}
 try{
  Assert-FgoEventQuestSame $rows[0] $Quest -AllowViewRebuild
  $button=$rows[0].Row.Button
  if(-not $button){return $false}
  $live=Get-FgoMemoryButton $Snapshot $button.Text -Type $button.Type
  return $live.Address -eq $button.Address -and $live.Panel -eq $button.Panel
 }catch{return $false}
}
function Open-FgoEventQuest {
 param($Context,$Quest,[scriptblock]$CheckLimit,[scriptblock]$Record,$Selection=$null)
 for($scroll=0;$scroll -le 30;$scroll++){
  & $CheckLimit;$before=Read-FgoEventTerminal $Context $CheckLimit
  $rows=@($before.Quests|Where-Object QuestId -eq $Quest.QuestId)
  if(-not $before.Terminal.InputEnabled -or $before.WarId -ne $Quest.WarId -or $rows.Count -ne 1){throw 'Selected event quest is no longer available'}
  $row=$rows[0];Assert-FgoEventQuestSame $row $Quest -AllowViewRebuild:($scroll -gt 0)
  Assert-FgoFlowInputTarget $Context
  & $CheckLimit;$fresh=Read-FgoEventTerminal $Context $CheckLimit
  if($fresh.WarId -ne $before.WarId -or $fresh.Terminal.Root -ne $before.Terminal.Root -or $fresh.Terminal.Manager -ne $before.Terminal.Manager -or -not $fresh.Terminal.InputEnabled){throw 'Event list owner changed'}
  $current=@($fresh.Quests|Where-Object QuestId -eq $Quest.QuestId)
  if($current.Count -ne 1){throw 'Event quest is missing or ambiguous'}
  $current=$current[0];Assert-FgoEventQuestSame $current $row
  if($Selection -and $Selection.pointFarmContext){$fresh=Add-FgoPointFarmGate $Context $Selection.pointFarmSettings $fresh $Selection.pointFarmContext}
  if($Selection){Assert-FgoEventUnclearedSelection $fresh $Selection {param($id)Read-FgoEventProgress $Context $id $CheckLimit}}
  $button=$current.Row.Button;$ui=Read-FgoEventSnapshot $Context $CheckLimit
  if($ui.Status -ne 'matched' -or $ui.Scene -ne 'TerminalSceneComponent' -or $ui.SceneState -ne 'Idle' -or $ui.SceneRoot -ne $fresh.Terminal.Root -or $ui.SceneChanging){throw 'Event scene changed before input'}
  if($button -and $button.CenterVisible){
   Assert-FgoWidgetUncovered $ui $button
   if(-not $row.Row.Button -or $button.Address -ne $row.Row.Button.Address -or [Math]::Abs($button.X-$row.Row.Button.X) -gt 0.5 -or [Math]::Abs($button.Y-$row.Row.Button.Y) -gt 0.5){throw 'Event quest button moved before input'}
   & $CheckLimit;& $Record 'input-attempt' @{kind='quest';questId=$Quest.QuestId;phase=$Quest.Phase;x=$button.X;y=$button.Y}
   Send-FgoFlowTap $Context ([int][Math]::Round($button.X)) ([int][Math]::Round($button.Y))
   return
  }
  if($scroll -eq 30){throw 'The event quest did not become visible'}
  $viewport=$fresh.Terminal.Viewport;if(-not $viewport){throw 'The event list viewport is unavailable'}
  $visible=@($fresh.Quests|Where-Object {$_.Row.Button -and $_.Row.Button.CenterVisible})
  if(-not $visible.Count){throw 'No event quest row is visible for scrolling'}
  $index=[array]::IndexOf([object[]]@($fresh.Quests),$current)
  $top=[array]::IndexOf([object[]]@($fresh.Quests),$visible[0]);$bottom=[array]::IndexOf([object[]]@($fresh.Quests),$visible[-1])
  $up=if($button){$button.Y -lt $viewport.Top+12}else{$index -lt $top}
  if(-not $button -and $index -ge $top -and $index -le $bottom){throw 'The event target is missing between visible rows'}
  $x=[int](($viewport.Left+$viewport.Right)/2);$y1=[int]($viewport.Bottom-60);$y2=[int]($viewport.Top+60)
  if($up){$swap=$y1;$y1=$y2;$y2=$swap}
  $panelWidgets=@($ui.Widgets|Where-Object Panel -eq $viewport.Panel)
  if(-not $panelWidgets.Count){throw 'Event viewport has no live widgets'}
  if(@($ui.Widgets|Where-Object {$_.PanelDepth -gt $panelWidgets[0].PanelDepth -and $_.Left -lt $x -and $_.Right -gt $x -and $_.Top -lt [Math]::Max($y1,$y2) -and $_.Bottom -gt [Math]::Min($y1,$y2)}).Count){throw 'An overlay covers the event list'}
  & $CheckLimit;& $Record 'input-attempt' @{kind='scroll';questId=$Quest.QuestId;x=$x;y1=$y1;y2=$y2}
  $body=@{target=@{deviceIds=@($Context.target.deviceId)};action=@{kind='swipe';x=$x;y=$y1;x2=$x;y2=$y2;durationMs=450}}|ConvertTo-Json -Depth 5
  $sent=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec 10)
  if($sent.Count -ne 1 -or $sent[0].outcome -ne 'success'){throw 'Event scroll delivery is uncertain; no retry'}
  & $Record 'input-confirmed' @{kind='scroll'};Start-Sleep -Milliseconds 600
 }
}
function Get-FgoEventStoryClass($Context){
 return Resolve-FgoFlowSingletonClass $Context 'ScriptManager'
}
function Read-FgoEventStory($Context,[ulong]$ScriptClass,[scriptblock]$CheckLimit,$ExpectedQuest=$null){
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30)
 do {
  & $CheckLimit
  try{
   $story=$Context.reader.ReadEventStory($ScriptClass)
   if($ExpectedQuest -and $story.Active -and ($story.QuestId -ne $ExpectedQuest.QuestId -or $story.Phase -ne ($ExpectedQuest.Phase+1))){
    if([DateTimeOffset]::UtcNow -ge $until){throw 'The active story belongs to a different quest or phase'}
    Start-Sleep -Milliseconds 250;continue
   }
   return $story
  }catch{
   $why=$_.Exception.GetBaseException().Message
   if($why -notin @('Story scene is changing','Flow state changed during read','Flow changed before snapshot validation','Invalid active story identity','Pointer outside supported user address space')){throw}
   if([DateTimeOffset]::UtcNow -ge $until){throw};Start-Sleep -Milliseconds 250
  }
 }while($true)
}
function Invoke-FgoEventStoryText {
 param($Context,$Quest,[ulong]$ScriptClass,[scriptblock]$CheckLimit,[scriptblock]$Record)
 & $CheckLimit;$before=$Context.reader.ReadEventStory($ScriptClass)
 if(-not $before.Active -or $before.Choosing -or -not $before.WaitingForText -or $before.QuestId -ne $Quest.QuestId -or $before.Phase -ne ($Quest.Phase+1)){throw 'The event story is not awaiting the selected quest text input'}
 Assert-FgoFlowInputTarget $Context
 $fresh=$Context.reader.ReadEventStory($ScriptClass)
 foreach($key in @('Manager','Message','Callback','SceneRoot','QuestId','Phase','Index','State','Panel','PanelDepth','TouchSurface')){if($fresh.$key -ne $before.$key){throw 'The event story changed before input'}}
 if(-not $fresh.Active -or $fresh.Choosing -or -not $fresh.WaitingForText){throw 'Story text input is no longer ready'}
 $ui=Read-FgoEventSnapshot $Context $CheckLimit
 if($ui.SceneChanging -or $ui.SceneRoot -ne $fresh.SceneRoot){throw 'Story scene changed before text input'}
 if(@($ui.Widgets|Where-Object {$_.PanelDepth -gt $fresh.PanelDepth -and $_.Left -lt 640 -and $_.Right -gt 640 -and $_.Top -lt 650 -and $_.Bottom -gt 650}).Count){throw 'An overlay covers the event story touch surface'}
 # A live waiting message authorizes its full-screen next-text surface.
 # No purchase, skip-confirmation, choice or reward control is used here.
 if(@($ui.Widgets|Where-Object {$_.CenterVisible -and $_.Type -eq 'UILabel' -and $_.Text -match 'よろしいですか|聖晶石を|コンティニュー|APを回復'}).Count){throw 'A decision dialog covers the story'}
 & $CheckLimit;& $Record 'input-attempt' @{kind='story';questId=$Quest.QuestId;index=$fresh.Index;manager=$fresh.Manager}
 Send-FgoFlowTap $Context 640 650
 $deadline=[DateTimeOffset]::UtcNow.AddSeconds(20)
 do {
  & $CheckLimit;Start-Sleep -Milliseconds 150
  $after=$Context.reader.ReadEventStory($ScriptClass)
  if(-not $after.Active -or $after.Index -ne $fresh.Index -or -not $after.WaitingForText){& $Record 'input-confirmed' @{kind='story';index=$after.Index};return}
 }while([DateTimeOffset]::UtcNow -lt $deadline)
 throw 'Story text delivery was not confirmed; no retry'
}
function Invoke-FgoEventChoice {
 param($Context,$Quest,[ulong]$ScriptClass,[int]$Index,[scriptblock]$CheckLimit,[scriptblock]$Record)
 if($Index -eq 0){throw 'A story choice requires manual selection (choiceIndex is 0)'}
 & $CheckLimit;$story=$Context.reader.ReadEventStory($ScriptClass)
 if($story.QuestId -ne $Quest.QuestId -or $story.Phase -ne ($Quest.Phase+1)){throw 'Story choice belongs to another quest phase'}
 $choices=$null;$readyUntil=[DateTimeOffset]::UtcNow.AddSeconds(5)
 do {
  & $CheckLimit
  try{$choices=@($Context.reader.ReadEventChoices($ScriptClass));break}catch{
   $why=$_.Exception.GetBaseException().Message
   if($why -notin @('Story choices are not awaiting input','Story choice view is still moving','Story choice text or geometry is unavailable') -or [DateTimeOffset]::UtcNow -ge $readyUntil){throw}
   Start-Sleep -Milliseconds 150
  }
 }while($true)
 $before=@($choices|Where-Object Index -eq $Index)
 if($before.Count -ne 1){throw 'The configured story choice is not available'}
 $before=$before[0];Assert-FgoWidgetUncovered (Read-FgoEventSnapshot $Context $CheckLimit) $before.Button
 Assert-FgoFlowInputTarget $Context
 $freshStory=$Context.reader.ReadEventStory($ScriptClass)
 foreach($key in @('Manager','Callback','SceneRoot','QuestId','Phase','Index','State')){if($freshStory.$key -ne $story.$key){throw 'Story changed before choice input'}}
 $fresh=@($Context.reader.ReadEventChoices($ScriptClass)|Where-Object Index -eq $Index)
 if($fresh.Count -ne 1){throw 'Story choice disappeared'};$fresh=$fresh[0]
 foreach($key in @('Dialog','Manager','Row','View','Draw','Text')){if($fresh.$key -cne $before.$key){throw 'Story choice identity changed'}}
 if($fresh.Button.Address -ne $before.Button.Address -or [Math]::Abs($fresh.Button.X-$before.Button.X) -gt 0.5 -or [Math]::Abs($fresh.Button.Y-$before.Button.Y) -gt 0.5){throw 'Story choice moved'}
 Assert-FgoWidgetUncovered (Read-FgoEventSnapshot $Context $CheckLimit) $fresh.Button
 & $CheckLimit;& $Record 'input-attempt' @{kind='story-choice';index=$Index;text=$fresh.Text;questId=$Quest.QuestId}
 Send-FgoFlowTap $Context ([int][Math]::Round($fresh.Button.X)) ([int][Math]::Round($fresh.Button.Y))
 $deadline=[DateTimeOffset]::UtcNow.AddSeconds(20)
 do {
  & $CheckLimit;Start-Sleep -Milliseconds 150;$after=$Context.reader.ReadEventStory($ScriptClass)
  if(-not $after.Active -or -not $after.Choosing -or $after.Index -ne $story.Index){& $Record 'input-confirmed' @{kind='story-choice';text=$fresh.Text};return}
 }while([DateTimeOffset]::UtcNow -lt $deadline)
 throw 'The story choice was not confirmed; no retry'
}
