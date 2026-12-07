# Dedicated friend point policy. Unknown currencies, controls and deliveries stop.
function Test-FgoFriendSummonControl($Button){
 return $null -ne $Button -and $Button.FullyVisible -and $Button.CenterVisible -and $Button.GeometrySupportsInput
}
function Test-FgoFriendSummonBannerUncovered($Frame){
 $b=$Frame.DrawButton
 if(-not (Test-FgoFriendSummonControl $b)){return $false}
 return @($Frame.Ui.Widgets|Where-Object {$_.PanelDepth -gt $b.PanelDepth -and (Test-FgoWidgetCoversPoint $_ $b.X $b.Y)}).Count -eq 0
}
function Assert-FgoFriendSummonIdentity($Frame,$Pending){
 if(-not $Frame.IsPoint -or $Frame.GachaId -le 0 -or -not $Frame.Owner -or $Frame.Points -lt 0 -or $Frame.Stone -lt 0){throw 'Unsupported friend point summon identity'}
 if($Frame.AppendDrawCount -ne 100 -or $Frame.AppendPayType -ne 3 -or $Frame.AppendShopIndex -ne 4){throw 'Unsupported hundred-draw friend point offer'}
 if($Pending){foreach($key in @('Root','Control','Owner','GachaId','SubId','Stone','AppendDrawCount','AppendPayType','AppendShopIndex')){if($Frame.$key -cne $Pending.before.$key){throw "Friend summon identity/currency changed: $key"}}}
}
function Assert-FgoFriendSummonRequest($Frame){
 if($Frame.RequestType -ne 3 -or $Frame.TicketItemId -ne 0 -or $Frame.RequestId -ne $Frame.GachaId -or $Frame.RequestSubId -ne $Frame.SubId -or -not $Frame.Append -or $Frame.Count -ne 100 -or $Frame.ShopIndex -ne $Frame.AppendShopIndex){throw 'Unsupported summon request: only one hundred friend point draws are allowed'}
 if($Frame.DialogState -ne 6 -or $Frame.Cost -ne 20000){throw 'Unsupported summon cost or confirmation type'}
 if($Frame.Points -lt $Frame.Cost){throw 'friend-points-depleted'}
 if(-not (Test-FgoFriendSummonControl $Frame.ConfirmButton) -or $Frame.ConfirmButton.Text -cne '決定'){throw 'Unsupported friend summon confirmation control'}
}
function Get-FgoFriendSummonStep($Frame,$Pending){
 Assert-FgoFriendSummonIdentity $Frame $Pending
 if($Frame.InventoryFull){throw 'inventory-full'}
 if($Frame.BlockingDialog){throw 'Unsupported summon notice; manual handling is required'}
 if($Frame.DialogBaseState -eq 2 -and $Frame.DialogState -eq 1){throw 'inventory-full'}
 if($Frame.DialogBaseState -eq 2 -and $Frame.DialogState -eq 3){throw 'friend-points-depleted'}
 if($Frame.DialogBaseState -eq 2 -and $Frame.DialogState -notin @(1,3,6,8)){throw 'Unsupported summon dialog state'}
 if(-not $Pending){
  if($Frame.Phase -cne 'WaitSceneAction' -or $Frame.DialogBaseState -ne 0 -or $Frame.IsResult -or ($Frame.ShowingEffect -and -not $Frame.EffectFinished -and -not $Frame.EffectRetired)){throw 'Start from the friend point summon banner with all dialogs closed'}
  if($Frame.Points -lt 20000){throw 'friend-points-depleted'}
  if(-not (Test-FgoFriendSummonControl $Frame.DrawButton)){throw 'Unsupported or hidden hundred-draw button'}
  return @{kind='draw';button=$Frame.DrawButton}
 }
 if($Pending.kind -ceq 'draw'){
  if($Frame.Points -ne $Pending.before.Points){throw 'Friend point balance changed before confirmation'}
  if($Frame.DialogBaseState -eq 2){
   Assert-FgoFriendSummonRequest $Frame
   return @{kind='confirm';button=$Frame.ConfirmButton}
  }
  Assert-FgoFriendSummonWaitPhase $Frame.Phase
  return @{kind='wait';phase=$Frame.Phase}
 }
 if($Pending.kind -ceq 'confirm'){
  $spent=[long]$Pending.before.Points-$Frame.Points
  if($spent -ne 0 -and $spent -ne $Pending.cost){throw 'Unexpected friend point consumption; no retry'}
  if($Frame.Response -ne 0 -and $Frame.Response -ne $Pending.before.Response -and $Frame.ResponseCount -eq $Pending.count -and $spent -eq $Pending.cost){
   return @{kind='receipt';count=$Pending.count;cost=$Pending.cost;response=$Frame.Response}
  }
  Assert-FgoFriendSummonWaitPhase $Frame.Phase
  return @{kind='wait';phase=$Frame.Phase}
 }
 if($Pending.kind -ceq 'result'){
  if($Frame.Response -ne $Pending.response -or $Frame.ResponseCount -ne $Pending.count -or ([long]$Pending.before.Points-$Frame.Points) -ne $Pending.cost){throw 'Confirmed summon result changed'}
  if($Frame.LimitOver){throw 'inventory-full'}
  if(Test-FgoFriendSummonSkip $Frame $Pending){return @{kind='skip';key=(Get-FgoFriendSummonSkipKey $Frame)}}
  if(($Frame.EffectFinished -or $Frame.EffectRetired) -and $Frame.Phase -ceq 'WaitSceneAction' -and $Frame.DialogBaseState -eq 0 -and -not $Frame.IsResult -and (Test-FgoFriendSummonBannerUncovered $Frame)){
   if($Frame.Points -lt 20000){throw 'friend-points-depleted'}
   return @{kind='draw';button=$Frame.DrawButton}
  }
  if((Test-FgoFriendSummonControl $Frame.RepeatButton) -and $Frame.Phase -cin @('Show_ResultList','Show_FinalResultList','Show_SummonResult','WaitSceneAction')){
   if($Frame.Points -lt 20000){throw 'friend-points-depleted'}
   return @{kind='repeat';button=$Frame.RepeatButton}
  }
  Assert-FgoFriendSummonWaitPhase $Frame.Phase
  return @{kind='wait';phase=$Frame.Phase}
 }
 throw 'Unsupported saved friend summon operation'
}
function Assert-FgoFriendSummonWaitPhase([string]$Phase){
 if($Phase -cnotin @('WaitSceneAction','Check_SvtFrame','Check_SummonResource','Check_FriendPoint','Check_StoneNum','Show_ConfirmDlg','Show_ExeDlg','check_resource','check_user_point','check_user_stone','close_ExeDlg','Rquest_Summon','Send_SummonRquest','Preparation_SummonEffect','Execute_SummonEffect','show_effectAnimation','Check_GetSvtNum','check_svtNum','Check_isNewSvt','check_newSvt','Show_talk','Show_Talk','show_svtTalk','close_svtTalk','Check_Enhance_SvtSingle','Show_SvtDetail','show_svtDetail','close_svtDetail','Check_SvtResultType','Show_ResultList','show_resultList','CheckNewSVt','Show_FinalResultList','Wait_Fade','SetResultList','Show_SummonResult','LimitCheck','CheckIncIdx','IncrementIdx','Check_Enhance_NotNewSvtSingle','CheckEnhance_NP','CheckEnhance_NP_NotNewSvt','Close_resultList','EanbleControl')){throw "Unsupported summon phase: $Phase"}
}
function New-FgoFriendSummonPending($Frame,[string]$Kind){
 $before=@{};foreach($key in @('Root','Control','Owner','GachaId','SubId','Stone','Points','Response','AppendDrawCount','AppendPayType','AppendShopIndex')){$before[$key]=$Frame.$key}
 return @{kind=$Kind;before=$before;at=[DateTimeOffset]::UtcNow.ToString('o');count=$Frame.Count;cost=$Frame.Cost}
}
function Test-FgoFriendSummonReadTransitionFailure([string]$Reason){
 return $Reason -cin @('Flow changed before snapshot validation','Flow state changed during read','Summon effect state changed','Recycled UI widget')
}
function Initialize-FgoFriendSummonReader($Context){
 $Context.reader.EnableFriendSummonLayout($Context.target.versionCode)
 $Context.reader.SetFriendSummonCommonUi((Resolve-FgoFlowCommonUiClass $Context))
}
function Read-FgoFriendSummonFrame($Context){
 Assert-FgoFlowReadTarget $Context
 for($attempt=0;$attempt -lt 5;$attempt++){
  try{return $Context.reader.ReadFriendSummon()}catch{
   # Retry reads only when a snapshot straddles a live animation transition.
   if(-not (Test-FgoFriendSummonReadTransitionFailure $_.Exception.GetBaseException().Message) -or $attempt -eq 4){throw}
   Start-Sleep -Milliseconds 100
  }
 }
}
function Test-FgoFriendSummonSkip($Frame,$Pending){
 $s=$Frame.Skip
 if($Pending.kind -cne 'result' -or -not $Frame.ShowingEffect -or $Frame.EffectFinished -or $Frame.EffectRetired -or $Frame.IsResult -or $Frame.Phase -cnotin @('Execute_SummonEffect','show_effectAnimation','WaitSceneAction') -or $Frame.DialogBaseState -ne 0 -or $Frame.BlockingDialog -or -not $s){return $false}
 if(-not $s.Component -or -not $s.Card -or -not $s.Effect -or -not $s.Animation -or -not $s.Fsm -or -not $s.State -or -not $s.AcceptsSkip -or $s.GachaId -ne $Frame.GachaId -or $s.Count -ne 100 -or $s.Index -lt 0 -or $s.Index -ge 100 -or $s.Downloads -ne 0 -or $s.NoSkip -or $s.NoSkipAll -or $s.SkipStop -or $s.EditMode){return $false}
 if($Frame.Ui.Status -cne 'matched' -or $Frame.Ui.SceneChanging -or $Frame.Ui.Scene -cne 'SummonRootComponent' -or $Frame.Ui.SceneRoot -ne $Frame.Root){return $false}
 if((Test-FgoFriendSummonControl $Frame.ConfirmButton) -or (Test-FgoFriendSummonControl $Frame.RepeatButton)){return $false}
 # Common notices can overlay the effect without changing its owning FSM.
 if(@($Frame.Ui.Widgets|Where-Object {$_.Type -ceq 'UILabel' -and $_.CenterVisible -and $_.Text -cin @('決定','キャンセル','閉じる','リトライ','再試行','OK','はい','いいえ')}).Count){return $false}
 return $true
}
function Get-FgoFriendSummonSkipKey($Frame){
 return "$($Frame.Response)/$($Frame.Skip.Component)/$($Frame.Skip.Card)/$($Frame.Skip.Index)/$($Frame.Skip.State)/$($Frame.Skip.AnimationName)"
}
function Invoke-FgoFriendSummonSkip {
 param($Context,$Pending,[Collections.Generic.HashSet[string]]$Attempted,[scriptblock]$CheckStop,[scriptblock]$Record)
 & $CheckStop
 $first=Read-FgoFriendSummonFrame $Context;$step=Get-FgoFriendSummonStep $first $Pending
 if($step.kind -cne 'skip'){return @{status='changed'}}
 if($Attempted.Contains($step.key)){return @{status='already-attempted'}}
 Assert-FgoFlowInputTarget $Context
 & $CheckStop
 $fresh=Read-FgoFriendSummonFrame $Context;$next=Get-FgoFriendSummonStep $fresh $Pending
 if($next.kind -cne 'skip' -or $next.key -cne $step.key){return @{status='changed'}}
 $intent=@{key=$next.key;root=$fresh.Root;control=$fresh.Control;response=$fresh.Response;effect=$fresh.Skip.Component;card=$fresh.Skip.Index;animation=$fresh.Skip.AnimationName;x=640;y=120}
 $null=$Attempted.Add($next.key)
 & $Record 'skip-input-attempt' $intent
 & $CheckStop
 try{$ready=$Context.reader.CanSkipFriendSummon($fresh)}catch{
  if(-not (Test-FgoFriendSummonReadTransitionFailure $_.Exception.GetBaseException().Message)){throw}
  & $Record 'skip-withdrawn' $intent;return @{status='changed'}
 }
 if(-not $ready){& $Record 'skip-withdrawn' $intent;return @{status='changed'}}
 & $CheckStop
 # A single touch in the movie's background, away from confirmation/result buttons.
 Send-FgoFlowTap $Context 640 120
 & $Record 'skip-input-sent' $intent
 return @{status='sent';key=$next.key}
}
function Invoke-FgoFriendSummonStep {
 param($Context,$Pending,$ExpectedStep,[scriptblock]$CheckStop,[scriptblock]$BeforeSend)
 & $CheckStop
 $first=Read-FgoFriendSummonFrame $Context;$step=Get-FgoFriendSummonStep $first $Pending
 if($Pending.kind -ceq 'result' -and $step.kind -cne $ExpectedStep){return @{status='changed'}}
 if($step.kind -cne $ExpectedStep -or $step.kind -cnotin @('draw','confirm','repeat')){throw 'Summon operation changed before input'}
 $b=$step.button
 $null=Get-FgoMemoryButton $first.Ui -Text $b.Text -Type $b.Type -OwnedAddress $b.Address -OwnedPanel $b.Panel
 Assert-FgoFlowInputTarget $Context
 & $CheckStop
 $fresh=Read-FgoFriendSummonFrame $Context;$next=Get-FgoFriendSummonStep $fresh $Pending
 if($Pending.kind -ceq 'result' -and $next.kind -cne $step.kind){return @{status='changed'}}
 if($next.kind -cne $step.kind){throw 'Summon operation changed before input'}
 foreach($key in @('Root','Control','Info','Owner','GachaId','SubId','Points','Stone','Dialog','Request','Count','Cost','RequestType','RequestId','RequestSubId','TicketItemId','Append','ShopIndex','AppendDrawCount','AppendPayType','AppendShopIndex','Response','ResponseCount','Phase','DialogState','DialogBaseState')){if($fresh.$key -cne $first.$key){throw "Summon state changed before input: $key"}}
 foreach($key in @('Address','Panel','Type','Text','PanelDepth')){if($next.button.$key -cne $b.$key){throw 'Summon button changed before input'}}
 if([Math]::Abs($next.button.X-$b.X) -gt 0.5 -or [Math]::Abs($next.button.Y-$b.Y) -gt 0.5){throw 'Summon button moved before input'}
 $button=Get-FgoMemoryButton $fresh.Ui -Text $b.Text -Type $b.Type -OwnedAddress $b.Address -OwnedPanel $b.Panel
 $point=Get-FgoButtonTouchPoint $button
 & $CheckStop
 # Persist intent BEFORE transport. A lost reply must never cause a second tap.
 & $BeforeSend $fresh $step.kind
 & $CheckStop
 Send-FgoFlowTap $Context $point.X $point.Y
 return @{kind=$step.kind;x=$point.X;y=$point.Y;button=$button.Address;at=[DateTimeOffset]::UtcNow.ToString('o')}
}
