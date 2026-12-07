# Memory-only navigation for the verified build. Every action re-reads its live
# owner and control. Unknown layouts stop; there is no OCR/pixel fallback.
. (Join-Path $PSScriptRoot 'FlowTiming.ps1')
. (Join-Path $PSScriptRoot 'CoronationConfig.ps1')
. (Join-Path $PSScriptRoot 'SilverAp.ps1')
. (Join-Path $PSScriptRoot 'FlowNotices.ps1')
function Wait-FgoFlow {
 param($Context,[scriptblock]$Ready,[int]$Seconds=30,[switch]$SceneOnly)
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$last='No matching state'
 do{
  try{$s=if($SceneOnly){Read-FgoFlowScene $Context}else{Read-FgoFlowSnapshot $Context};if(& $Ready $s){return $s};$last="$($s.Scene)/$($s.SceneState)"}catch{$last=$_.Exception.GetBaseException().Message}
  Start-Sleep -Milliseconds 300
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw "Memory transition was not confirmed: $last"
}
function Test-FgoFlowText($Snapshot,[string]$Text,[string]$Type='UILabel'){
 return @($Snapshot.Widgets|Where-Object {$_.Type -eq $Type -and $_.Text -ceq $Text -and $_.CenterVisible}).Count -eq 1
}
function Test-FgoBattleResumeScreen($Snapshot){
 if($Snapshot.Status -ne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -cne 'TitleRootComponent' -or $Snapshot.SceneState -cne 'CheckResume'){return $false}
 $labels=@($Snapshot.Widgets|Where-Object {$_.Type -eq 'UILabel' -and $_.CenterVisible})
 $prompt="バトル中です。`nバトルを再開しますか？`n`n[ffdf00]再開しない場合、APのみ消費されます。"
 $message=@($labels|Where-Object Text -CEQ $prompt)
 if($message.Count -ne 1){return $false}
 foreach($text in @('バトル再開の確認','再開する','再開しない')){
  $control=@($labels|Where-Object Text -CEQ $text)
  if($control.Count -ne 1 -or $control[0].Panel -ne $message[0].Panel){return $false}
 }
 return $true
}
function Test-FgoFriendRequestScreen($Snapshot){
 if($Snapshot.Status -ne 'matched' -or $Snapshot.Scene -ne 'BattleRootComponent' -or $Snapshot.SceneChanging){return $false}
 $prompt="サポートしてくれたプレイヤーに`nフレンド申請を送りますか？"
 $labels=@($Snapshot.Widgets|Where-Object {$_.Type -eq 'UILabel' -and $_.CenterVisible})
 $question=@($labels|Where-Object Text -CEQ $prompt)
 $exit=@($labels|Where-Object {$_.Text -cin @('終了する','申請しない')})
 $apply=@($labels|Where-Object Text -CEQ 'フレンド申請する')
 if($question.Count -ne 1 -or $exit.Count -ne 1 -or $apply.Count -ne 1 -or
  $question[0].Panel -ne $exit[0].Panel -or $exit[0].Panel -ne $apply[0].Panel){return $false}
 # The completed friend screen remains drawn under the repeat dialog.
 # CenterVisible describes geometry, not occlusion: only an uncovered exit
 # means this screen is still awaiting input. Callers verify the next screen.
 try{$null=Get-FgoMemoryButton $Snapshot $exit[0].Text -RequiredText $prompt;return $true}catch{return $false}
}
function Test-FgoPodDepletedScreen($Snapshot){
 if($Snapshot.Status -ne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -ne 'BattleRootComponent'){return $false}
 $message="このクエストに挑戦するための`nストーム・ポッド`nが不足しています。`n`nクエスト選択画面へ戻ります。"
 $labels=@($Snapshot.Widgets|Where-Object {$_.Type -eq 'UILabel' -and $_.CenterVisible})
 $prompt=@($labels|Where-Object Text -CEQ $message)
 $close=@($labels|Where-Object Text -CEQ '閉じる')
 return $prompt.Count -eq 1 -and $close.Count -eq 1 -and $prompt[0].Panel -eq $close[0].Panel
}
function Get-FgoSupportRefreshCooldownText {
 return "「リスト更新」は連続して実行できません。`n間を置いて再度お試しください。"
}
function Test-FgoSupportRefreshCooldownScreen($Snapshot){
 if($Snapshot.Status -cne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -cne 'FollowerRootComponent' -or $Snapshot.SceneState -cne 'WaitShowFriend'){return $false}
 $labels=@($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UILabel' -and $_.CenterVisible})
 $prompt=@($labels|Where-Object Text -CEQ (Get-FgoSupportRefreshCooldownText));$close=@($labels|Where-Object Text -CEQ '閉じる')
 return $prompt.Count -eq 1 -and $close.Count -eq 1 -and $prompt[0].Panel -eq $close[0].Panel
}
function Test-FgoSupportRefreshConfirmScreen($Snapshot){
 if($Snapshot.Status -ne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -ne 'FollowerRootComponent'){return $false}
 $message="「サポート選択」画面のメンバーリストを更新します。`nよろしいですか？"
 $labels=@($Snapshot.Widgets|Where-Object {$_.Type -eq 'UILabel' -and $_.CenterVisible})
 $prompt=@($labels|Where-Object Text -CEQ $message)
 if($prompt.Count -ne 1){return $false}
 return @($labels|Where-Object {$_.Panel -eq $prompt[0].Panel -and $_.Text -ceq 'はい'}).Count -eq 1 -and
  @($labels|Where-Object {$_.Panel -eq $prompt[0].Panel -and $_.Text -ceq 'いいえ'}).Count -eq 1
}
function Close-FgoPodDepletedScreen($Context){
 $s=Read-FgoFlowSnapshot $Context
 if(-not (Test-FgoPodDepletedScreen $s)){throw 'Storm pod depletion dialog changed before input'}
 $message="このクエストに挑戦するための`nストーム・ポッド`nが不足しています。`n`nクエスト選択画面へ戻ります。"
 $result=Invoke-FgoMemoryButton $Context -Text '閉じる' -RequiredText $message
 Write-FgoFlowEvent $Context 'storm-pods-depleted-closed' $result
 $null=Wait-FgoFlow $Context {param($v)$v.Scene -eq 'TerminalSceneComponent'} 60
 return $result
}
function Close-FgoFriendRequest($Context){
 $null=Wait-FgoFlow $Context {param($v)Test-FgoFriendRequestScreen $v}
 $snapshot=Read-FgoFlowSnapshot $Context
 if(-not (Test-FgoFriendRequestScreen $snapshot)){throw 'Friend request screen changed before input'}
 $prompt="サポートしてくれたプレイヤーに`nフレンド申請を送りますか？"
 $send=$Context.sendFriendRequests -eq $true
 $text=if($send){'フレンド申請する'}elseif(Test-FgoFlowText $snapshot '申請しない'){'申請しない'}else{'終了する'}
 $result=Invoke-FgoMemoryButton $Context -Text $text -RequiredText $prompt -SnapshotValidator {
  param($v)
  if(($Context.sendFriendRequests -eq $true) -ne $send){throw 'Friend request policy changed before input'}
  return Test-FgoFriendRequestScreen $v
 }
 $eventName=if($send){'friend-request-submitted'}else{'friend-request-finished'}
 Write-FgoFlowEvent $Context $eventName $result
 $null=Wait-FgoFlow $Context {param($v)-not (Test-FgoFriendRequestScreen $v)} 15
 return $result
}
function Test-FgoRepeatExitScreen($Snapshot){
 if($Snapshot.Status -ne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -ne 'BattleRootComponent'){return $false}
 $prompt='連続して同じクエストに出撃しますか'
 $labels=@($Snapshot.Widgets|Where-Object {$_.Type -eq 'UILabel' -and $_.CenterVisible})
 $question=@($labels|Where-Object {$_.Text -and $_.Text.Contains($prompt)})
 $repeat=@($labels|Where-Object Text -CEQ '連続出撃')
 if($question.Count -ne 1 -or $repeat.Count -ne 1 -or $question[0].Panel -ne $repeat[0].Panel){return $false}
 $panel=$repeat[0].Panel
 $exit=@($labels|Where-Object {$_.Panel -eq $panel -and $_.Text -in @('終了する','閉じる')})
 return $exit.Count -eq 1
}
function Test-FgoCoronationQuestList($Snapshot,$Terminal,$RequestedQuest){
 if($Snapshot.Status -ne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -ne 'TerminalSceneComponent' -or
  $Snapshot.SceneState -ne 'Idle' -or $Terminal.Root -ne $Snapshot.SceneRoot -or -not $Terminal.InputEnabled -or
  $Terminal.FolderWarId -le 0 -or $Terminal.FolderWarId -ne $Terminal.GrandWarId){return $false}
 $rows=@($Terminal.Quests|Where-Object {$_.QuestId -eq $RequestedQuest.id -and $_.Name -ceq $RequestedQuest.name -and $_.WarId -eq $Terminal.FolderWarId})
 return $rows.Count -eq 1
}
function Exit-FgoRepeatForApRecovery($Context,[string]$QuestName,[int]$QuestId){
 $requestedQuest=Get-FgoCoronationQuest $QuestName $QuestId
 Start-FgoFlowLap $Context.timing 'repeat_to_quest_list' 'AP回復：連続出撃からクエスト一覧へ戻る'
 $s=Wait-FgoFlow $Context {param($v)Test-FgoRepeatExitScreen $v}
 $previous=Read-FgoCurrentBattleQuest $Context
 if($previous.QuestId -ne $requestedQuest.id -or $previous.Name -cne $QuestName){throw 'The pending repeat belongs to another quest'}
 $repeatRoot=$s.SceneRoot
 $repeatPanel=@($s.Widgets|Where-Object {$_.Type -eq 'UILabel' -and $_.CenterVisible -and $_.Text -ceq '連続出撃'})[0].Panel
 $exitLabel=@($s.Widgets|Where-Object {$_.Panel -eq $repeatPanel -and $_.Type -eq 'UILabel' -and $_.CenterVisible -and $_.Text -in @('終了する','閉じる')})[0].Text
 $receipt=Invoke-FgoMemoryButton $Context -Text $exitLabel -RequiredText '連続して同じクエストに出撃しますか' -SnapshotValidator {
  param($v)
  (Test-FgoRepeatExitScreen $v) -and $v.SceneRoot -eq $repeatRoot
 } -BeforeSend {
  $current=Read-FgoCurrentBattleQuest $Context
  if($current.QuestId -ne $requestedQuest.id -or $current.Name -cne $QuestName){throw 'The pending repeat changed before exit'}
 }
 Write-FgoFlowEvent $Context 'repeat-closed-for-ap-recovery' $receipt
 # Closing repeat returns to the quest list. Do not run final-cleanup back
 # navigation here, and do not reopen the lobby if this destination changes.
 $null=Wait-FgoFlow $Context {param($v)
  if($v.Status -ne 'matched' -or $v.SceneChanging -or $v.Scene -ne 'TerminalSceneComponent' -or $v.SceneState -ne 'Idle'){return $false}
  Test-FgoCoronationQuestList $v (Read-FgoFlowData $Context Terminal) $requestedQuest
 } 60
 Complete-FgoFlowLap $Context.timing 'repeat_to_quest_list' -Data @{questId=$requestedQuest.id}
}
function Test-FgoTerminalHome($Snapshot,$Terminal){
 $isHome=$Snapshot.Status -eq 'matched' -and $Snapshot.Scene -eq 'TerminalSceneComponent' -and
  $Snapshot.SceneState -eq 'Idle' -and -not $Snapshot.SceneChanging -and $Terminal.InputEnabled -and
  $null -ne $Terminal.FolderWarId -and $Terminal.FolderWarId -eq 0 -and $Terminal.Quests.Count -eq 0 -and
  -not (Test-FgoFlowText $Snapshot 'btn_grand_select' UISprite) -and
  -not (Test-FgoFlowText $Snapshot 'img_return_modoru2' UISprite) -and
  -not (Test-FgoFlowText $Snapshot 'img_return_modoru' UISprite)
 if(-not $isHome){return $false}
 # GrandRoot is retained after leaving the lobby. Verify the top-level list
 # and an uncovered home menu instead of treating that allocation as a view.
 try{$null=Get-FgoMemoryButton $Snapshot 'img_menu_menu' -Type UISprite;return $true}catch{return $false}
}
function Wait-FgoTerminalData($Context,[int]$Seconds=60){
 # Quest rows can still be rebuilding after the terminal scene becomes Idle.
 # Wait on reads only before authorizing the next navigation input.
 $holder=@{}
 $snapshot=Wait-FgoFlow $Context {param($v)
  if($v.Status -ne 'matched' -or $v.Scene -ne 'TerminalSceneComponent' -or $v.SceneState -ne 'Idle' -or $v.SceneChanging){return $false}
  $holder.terminal=Read-FgoFlowData $Context Terminal
  return $true
 } $Seconds
 return @{snapshot=$snapshot;terminal=$holder.terminal}
}
function Return-FgoMemoryHome($Context){
 Start-FgoFlowLap $Context.timing 'return_home' '周回終了後にターミナルのホームへ戻る'
 $s=Wait-FgoFlow $Context {param($v)
  ($v.Scene -eq 'TerminalSceneComponent' -and $v.SceneState -eq 'Idle') -or
  (Test-FgoFriendRequestScreen $v) -or (Test-FgoRepeatExitScreen $v) -or (Test-FgoPodDepletedScreen $v)
 } 90
 if(Test-FgoFriendRequestScreen $s){
  $null=Close-FgoFriendRequest $Context
  $s=Wait-FgoFlow $Context {param($v)(Test-FgoRepeatExitScreen $v) -or ($v.Scene -eq 'TerminalSceneComponent' -and $v.SceneState -eq 'Idle')} 60
 }
 if(Test-FgoRepeatExitScreen $s){
  $repeatPanel=@($s.Widgets|Where-Object Text -CEQ '連続出撃')[0].Panel
  $exitLabel=@($s.Widgets|Where-Object {$_.Panel -eq $repeatPanel -and $_.Type -eq 'UILabel' -and $_.CenterVisible -and $_.Text -in @('終了する','閉じる')})[0].Text
  Push-FgoFlowButton $Context $exitLabel UILabel '連続して同じクエストに出撃しますか'
  $s=Wait-FgoFlow $Context {param($v)$v.Scene -eq 'TerminalSceneComponent' -and $v.SceneState -eq 'Idle'} 60
 }
 if(Test-FgoPodDepletedScreen $s){
  $null=Close-FgoPodDepletedScreen $Context
  $s=Wait-FgoFlow $Context {param($v)$v.Scene -eq 'TerminalSceneComponent' -and $v.SceneState -eq 'Idle'} 60
 }
 if($s.Scene -ne 'TerminalSceneComponent' -or $s.SceneState -ne 'Idle'){throw 'The terminal did not become ready after the final battle'}
 for($back=0;$back -lt 3;$back++){
  $ready=Wait-FgoTerminalData $Context
  $s=$ready.snapshot;$terminal=$ready.terminal
  if(Test-FgoTerminalHome $s $terminal){Complete-FgoFlowLap $Context.timing 'return_home' -Data @{backTaps=$back};return}
  if($s.Scene -ne 'TerminalSceneComponent' -or $s.SceneState -ne 'Idle' -or $s.SceneChanging){throw 'The terminal changed during home navigation'}
  $s=Wait-FgoFlow $Context {param($v)(Test-FgoTerminalHome $v (Read-FgoFlowData $Context Terminal)) -or (Test-FgoFlowText $v 'img_return_modoru2' UISprite)} 15
  $terminal=Read-FgoFlowData $Context Terminal
  if(Test-FgoTerminalHome $s $terminal){Complete-FgoFlowLap $Context.timing 'return_home' -Data @{backTaps=$back};return}
  $null=Get-FgoMemoryButton $s 'img_return_modoru2' -Type UISprite
  $wasInputEnabled=$terminal.InputEnabled;$wasQuestCount=$terminal.Quests.Count
  $wasFolder=$terminal.FolderWarId;$wasGrandState=$terminal.GrandClassState
  Write-FgoFlowEvent $Context 'return-home-before-back' @{back=$back;folderWarId=$wasFolder;grandClassState=$wasGrandState;questCount=$wasQuestCount;inputEnabled=$wasInputEnabled}
  Push-FgoFlowButton $Context 'img_return_modoru2' UISprite
  $s=Wait-FgoFlow $Context {param($v)
   if($v.Scene -ne 'TerminalSceneComponent' -or $v.SceneState -ne 'Idle' -or $v.SceneChanging){return $false}
   $now=Read-FgoFlowData $Context Terminal
   return (Test-FgoTerminalHome $v $now) -or $now.InputEnabled -ne $wasInputEnabled -or $now.Quests.Count -ne $wasQuestCount -or $now.FolderWarId -ne $wasFolder -or $now.GrandClassState -ne $wasGrandState
  } 30
 }
 $ready=Wait-FgoTerminalData $Context
 $s=$ready.snapshot;$terminal=$ready.terminal
 if(Test-FgoTerminalHome $s $terminal){Complete-FgoFlowLap $Context.timing 'return_home' -Data @{backTaps=3};return}
 throw 'The terminal home was not reached after three verified back controls'
}
function Background-FgoMemoryApp($Context){
 $ready=Wait-FgoTerminalData $Context
 if(-not (Test-FgoTerminalHome $ready.snapshot $ready.terminal)){throw 'FGO backgrounding requires the verified terminal home'}
 . (Join-Path $Context.repo 'tools/fgo-memory/Start-FgoAutomationSession.ps1')
 Assert-FgoAutomationProcess $Context
 . (Join-Path $Context.repo 'tools/fgo-launcher/FgoAppLaunch.ps1')
 $id=$Context.target.deviceId;$serial=$Context.target.device.serial;$adb=$Context.adb
 $receipt=Invoke-FgoManagedAppBackground -DeviceId $id -SendAction {
  param($action)
  Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes((@{target=@{deviceIds=@($id)};action=$action}|ConvertTo-Json -Depth 8))) -TimeoutSec 15
 } -ReadProcess {
  $appPidText=((& $adb -s $serial shell pidof com.aniplex.fategrandorder) -join '').Trim()
  if($LASTEXITCODE -ne 0 -or $appPidText -cne [string]$Context.target.guestPid){throw 'The verified FGO process did not remain running after backgrounding'}
  return @{deviceId=$id;status='running'}
 }
 Write-FgoFlowEvent $Context 'app-backgrounded' $receipt
 return $receipt
}
function Stop-FgoMemoryApp($Context){
 $s=Read-FgoFlowSnapshot $Context
 $terminal=Read-FgoFlowData $Context Terminal
 if(-not (Test-FgoTerminalHome $s $terminal)){throw 'FGO app stop requires the verified terminal home'}
 . (Join-Path $Context.repo 'tools/fgo-memory/Start-FgoAutomationSession.ps1')
 Assert-FgoAutomationProcess $Context
 . (Join-Path $Context.repo 'tools/fgo-launcher/FgoAppLaunch.ps1')
 $id=$Context.target.deviceId;$serial=$Context.target.device.serial;$adb=$Context.adb
 $receipt=Invoke-FgoManagedAppStop -DeviceId $id -SendAction {
  param($action)
  Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes((@{target=@{deviceIds=@($id)};action=$action}|ConvertTo-Json -Depth 8))) -TimeoutSec 15
 } -ReadProcess {
  $deviceState=((& $adb -s $serial get-state) -join '').Trim()
  if($LASTEXITCODE -ne 0 -or $deviceState -cne 'device'){throw 'Registered emulator is not available after app stop'}
  $appPidText=((& $adb -s $serial shell pidof com.aniplex.fategrandorder) -join '').Trim()
  $code=$LASTEXITCODE
  if($code -eq 1 -and -not $appPidText){return @{deviceId=$id;status='stopped'}}
  if($code -eq 0 -and $appPidText -match '^\d+(?:\s+\d+)*$'){return @{deviceId=$id;status='running'}}
  throw 'FGO process state is ambiguous after app stop'
 }
 Write-FgoFlowEvent $Context 'app-task-killed' $receipt
 return $receipt
}
function Write-FgoFlowEvent($Context,[string]$Action,$Data){
 $event=@{at=[DateTimeOffset]::UtcNow.ToString('o');source='host-memory';action=$Action;data=$Data}
 if($Context.eventPath){$event|ConvertTo-Json -Depth 8 -Compress|Add-Content -LiteralPath $Context.eventPath -Encoding utf8}
 Write-Host "[memory] $Action"
}
function Push-FgoFlowButton {
 param($Context,[string]$Text,[string]$Type='UILabel',[string]$RequiredText,[scriptblock]$SnapshotValidator,[ValidateSet('Center','Right')][string]$HorizontalPosition='Center',[ulong]$OwnedAddress=0,[ulong]$OwnedPanel=0)
 # A button rebuilt or still animating between the pre-input reads has
 # received no tap. Wait for stability without repeating attempted input.
 $r=$null
 for($attempt=0;$attempt -lt 3;$attempt++){
  $null=Wait-FgoFlow $Context {param($v)$null=Get-FgoMemoryButton $v -Text $Text -Type $Type -RequiredText $RequiredText -HorizontalPosition $HorizontalPosition -OwnedAddress $OwnedAddress -OwnedPanel $OwnedPanel;(-not $SnapshotValidator -or (& $SnapshotValidator $v))}
  try{$r=Invoke-FgoMemoryButton $Context -Text $Text -Type $Type -RequiredText $RequiredText -SnapshotValidator $SnapshotValidator -HorizontalPosition $HorizontalPosition -OwnedAddress $OwnedAddress -OwnedPanel $OwnedPanel;break}
  catch{
   if($_.Exception.GetBaseException().Message -cnotin @('Button identity changed before input','Button moved before input') -or $attempt -eq 2){throw}
   Start-Sleep -Milliseconds 300
  }
 }
 Write-FgoFlowEvent $Context 'tap' $r
 Start-Sleep -Milliseconds 450
}
function Assert-FgoLoginAvailable($Snapshot){
 if($Snapshot.Scene -ceq 'TitleRootComponent' -and $Snapshot.SceneState -ceq 'ConfrimConsentLogin' -and
  @($Snapshot.Widgets|Where-Object {$_.Type -eq 'UILabel' -and $_.CenterVisible -and $_.Text -ceq '利用規約同意確認'}).Count){
  throw 'FGO requires updated terms consent in the emulator. User action is required; no consent input was sent.'
 }
 if(@($Snapshot.Widgets|Where-Object {$_.Type -eq 'UILabel' -and $_.CenterVisible -and $_.Text -ceq 'アプリを正常に起動できませんでした。'}).Count){
  throw 'FGO reported startup failure: アプリを正常に起動できませんでした。 The game is offering cache clear and re-download; no cache-clear input was sent.'
 }
}
function Initialize-FgoMemoryLogin($Context,[int]$Seconds=180,[scriptblock]$ReadyOverride,[scriptblock]$CheckLimit={}){
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$sent=[Collections.Generic.HashSet[string]]::new();$readySince=$null
 do{
  & $CheckLimit
  try{$s=Read-FgoFlowSnapshot $Context}catch{Start-Sleep -Milliseconds 500;continue}
  Assert-FgoLoginAvailable $s
  if($ReadyOverride -and (& $ReadyOverride $s)){return $s}
  $text=$null;$type='UILabel';$required=$null;$isBattleResume=$false
  if(Test-FgoFlowText $s 'データ更新開始'){$text='データ更新開始';$required='ゲームデータの更新'}
  elseif(Test-FgoBattleResumeScreen $s){$text='再開する';$required="バトル中です。`nバトルを再開しますか？";$isBattleResume=$true}
  elseif(Test-FgoFlowText $s 'btn_web_close' 'UISprite'){$text='btn_web_close';$type='UISprite'}
  elseif($commonNotice=Get-FgoCommonNotice $s){
   if(-not $sent.Add($commonNotice.identity)){throw 'An acknowledged common notice returned; no retry'}
   $null=Invoke-FgoCommonNotice $Context $commonNotice -CheckLimit $CheckLimit
   $readySince=$null;continue
  }
  elseif(($s.Scene -eq 'TerminalSceneComponent' -and $s.SceneState -eq 'Idle') -or ($s.Scene -eq 'ShopRootComponent' -and $s.SceneState -eq 'WaitInput') -or $s.Scene -in @('FollowerRootComponent','PartyOrganizationRootComponent','BattleRootComponent')){
   # Home's deferred login rewards may appear just after its scene becomes Idle.
   if($null -eq $readySince){$readySince=[DateTimeOffset]::UtcNow}
   if(([DateTimeOffset]::UtcNow-$readySince).TotalSeconds -ge 2){
    # Scene Idle precedes the terminal list's deferred initialization at login.
    # Wait on the owned list data, not a fixed additional delay.
    if($s.Scene -eq 'TerminalSceneComponent'){
     try{$terminal=Read-FgoFlowData $Context Terminal;if(-not $terminal.InputEnabled -and -not ($terminal.GrandRoot -and $terminal.GrandClassState -eq 2)){Start-Sleep -Milliseconds 300;continue}}
     catch{Start-Sleep -Milliseconds 300;continue}
    }
    return $s
   }
  }
  elseif($s.Scene -eq 'TitleRootComponent' -and $s.SceneState -eq 'WaitAction' -and -not @($s.Widgets|Where-Object {$_.PanelDepth -gt 1 -and $_.FullyVisible}).Count){
   if(-not $sent.Add('title')){throw 'Title touch did not advance; no blind retry'}
   & $CheckLimit;Write-FgoFlowEvent $Context 'title-touch' (Invoke-FgoTitleTouch $Context)
   $null=Wait-FgoFlow $Context {param($v)$v.Scene -ne 'TitleRootComponent' -or $v.SceneState -ne 'WaitAction'} 30;continue
  }elseif(Test-FgoFlowText $s 'img_txt_touchscreen' 'UISprite'){$text='img_txt_touchscreen';$type='UISprite'}
  if($text){
   $readySince=$null
   $key="$($s.SceneRoot)/$text/$required";if(-not $sent.Add($key)){throw "The acknowledged control is still present: $text"}
   $noticePanel=if($required){(Get-FgoMemoryButton $s $text -Type $type -RequiredText $required).Panel}else{$null}
   $validator=$null
   if($isBattleResume){$validator={param($v)Test-FgoBattleResumeScreen $v}}
   & $CheckLimit;Push-FgoFlowButton $Context $text $type $required -SnapshotValidator $validator
   if($required){$null=Wait-FgoFlow $Context {param($v) -not @($v.Widgets|Where-Object {$_.Panel -eq $noticePanel -and $_.Type -eq 'UILabel' -and $_.CenterVisible -and $_.Text -and $_.Text.Contains($required)}).Count} 90}
   else{$null=Wait-FgoFlow $Context {param($v) -not (Test-FgoFlowText $v $text $type)} 90}
  }else{Start-Sleep -Milliseconds 500}
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Login did not reach a supported game scene'
}
function Invoke-FgoMemoryPodRefill {
 param($Context,[int]$Threshold=3,[int]$BuyCount=3)
 Start-FgoFlowLap $Context.timing 'inventory' 'プロセスメモリ読取：ポッド残数調査'
 $inventory=(Read-FgoFlowData $Context Inventory);Write-FgoFlowEvent $Context 'inventory' $inventory
 Complete-FgoFlowLap $Context.timing 'inventory' -Data @{stormPods=$inventory.StormPods;manaPrisms=$inventory.ManaPrisms;threshold=$Threshold}
 Start-FgoFlowLap $Context.timing 'pod_exchange' 'MENU→ショップ→マナプリズム交換→ポッド3個交換'
 if($inventory.StormPods -ge $Threshold){Complete-FgoFlowLap $Context.timing 'pod_exchange' 'skipped' @{stormPods=$inventory.StormPods;threshold=$Threshold};return}
 if($inventory.ManaPrisms -lt $BuyCount*10){throw 'Insufficient mana prisms for the requested pod exchange'}
 $s=Read-FgoFlowSnapshot $Context
 if($s.Scene -ne 'TerminalSceneComponent' -or $s.SceneState -ne 'Idle'){throw 'Pod refill must start at the terminal'}
 for($back=0;$back -lt 2 -and -not (Test-FgoFlowText $s 'img_menu_menu' UISprite);$back++){
  if(-not (Test-FgoFlowText $s 'img_return_modoru2' UISprite)){throw 'Cannot return from the current terminal view to the shop menu'}
  Push-FgoFlowButton $Context 'img_return_modoru2' UISprite
  Start-Sleep -Milliseconds 900;$s=Read-FgoFlowSnapshot $Context
 }
 Push-FgoFlowButton $Context 'img_menu_menu' UISprite
 $null=Wait-FgoFlow $Context {param($v)Test-FgoFlowText $v 'img_menu_shop' UISprite}
 Push-FgoFlowButton $Context 'img_menu_shop' UISprite
 $null=Wait-FgoFlow $Context {param($v)$v.Scene -eq 'ShopRootComponent' -and $v.SceneState -eq 'WaitInput'}
 $shop=(Read-FgoFlowData $Context Shop);$category=@($shop.Categories|Where-Object {$_.Code -ceq 'SHOP_BUY_MANA_ITEM' -and $_.State -eq 2 -and $_.ShopType -eq 2})
 if($category.Count -ne 1){throw 'Mana-prism shop category is ambiguous'}
 Push-FgoFlowButton $Context $category[0].Sprite UISprite
 $null=Wait-FgoFlow $Context {param($v) $v.Scene -eq 'ShopRootComponent' -and $v.SceneState -eq 'WaitInput' -and (Read-FgoFlowData $Context Shop).State -eq 2}
 $offer=$null
 for($i=0;$i -le 15;$i++){
  $shop=(Read-FgoFlowData $Context Shop);$offers=@($shop.Offers|Where-Object ItemId -eq $inventory.ItemId)
  if($offers.Count -ne 1){throw 'Storm pod exchange is unavailable or ambiguous'};$offer=$offers[0]
  if($offer.Price -ne 10 -or $offer.Limit-$offer.AlreadyBought -lt $BuyCount){throw 'Pod price or remaining exchange limit changed'}
  if($offer.Button -and $offer.Button.CenterVisible){break}
  if($i -eq 15){throw 'Storm pod offer did not become visible'}
  Write-FgoFlowEvent $Context 'shop-scroll' (Invoke-FgoListScroll $Context {(Read-FgoFlowData $Context Shop)})
  Start-Sleep -Milliseconds 800
 }
 Write-FgoFlowEvent $Context 'shop-offer' (Invoke-FgoShopOffer $Context $offer.ShopId)
 $null=Wait-FgoFlow $Context {param($v) $null=(Read-FgoFlowData $Context ExchangeConfirmation);$true}
 Set-FgoExchangeQuantity $Context $BuyCount|Out-Null
 Write-FgoFlowEvent $Context 'pod-exchanged' (Invoke-FgoConfirmedExchange $Context $BuyCount)
 # Acknowledge the exchange receipt only when it names the exchanged item.
 $s=Read-FgoFlowSnapshot $Context
 if(Test-FgoFlowText $s '閉じる'){Push-FgoFlowButton $Context '閉じる' UILabel 'ストーム・ポッド'}
 for($i=0;$i -lt 2;$i++){
  $null=Wait-FgoFlow $Context {param($v)Test-FgoFlowText $v 'img_return_modoru' UISprite}
  Push-FgoFlowButton $Context 'img_return_modoru' UISprite
  Start-Sleep -Milliseconds 650
 }
 $null=Wait-FgoFlow $Context {param($v)$v.Scene -eq 'TerminalSceneComponent' -and $v.SceneState -eq 'Idle'}
 Complete-FgoFlowLap $Context.timing 'pod_exchange' -Data @{quantity=$BuyCount;unitPrice=10}
}
function Get-FgoGrandClassLabel($Snapshot,$List,[string]$Class){
 if($Snapshot.Status -cne 'matched' -or $Snapshot.Scene -cne 'TerminalSceneComponent' -or $Snapshot.SceneState -cne 'Idle' -or
  $Snapshot.SceneChanging -or $Snapshot.SceneRoot -ne $List.Root){throw 'Grand class label scene changed'}
 $rows=@($List.Classes|Where-Object Name -CEQ "冠位戴冠戦`n$Class")
 if($rows.Count -ne 1){throw 'Requested grand class is not in the current owned selector'}
 $button=$rows[0].Button
 if(-not $List.InputEnabled -or -not $button -or -not $button.CenterVisible -or -not $button.FullyVisible){return $null}
 if($button.Type -cne 'UILabel' -or $button.Text -cne $Class -or -not $button.Address -or -not $button.Panel){throw 'Grand class label identity changed'}
 $drawn=@($Snapshot.Widgets|Where-Object {$_.Address -eq $button.Address -and $_.Panel -eq $button.Panel -and $_.Type -ceq 'UILabel' -and $_.Text -ceq $Class})
 if(-not $drawn.Count -or -not $drawn[0].CenterVisible -or -not $drawn[0].FullyVisible){return $null}
 return Get-FgoMemoryButton $Snapshot -Text $Class -Type UILabel -OwnedAddress $button.Address -OwnedPanel $button.Panel -HorizontalPosition Right
}
function Wait-FgoGrandClassLabel {
 param($Context,[string]$Class,$Expected,[ValidateRange(1,30)][int]$Seconds=15)
 $name="冠位戴冠戦`n$Class";$rows=@($Expected.Classes|Where-Object Name -CEQ $name)
 if($rows.Count -ne 1 -or $rows[0].Index -ne $Expected.CurrentIndex){throw 'Label wait requires the requested centered grand class'}
 $row=$rows[0];$timer=[Diagnostics.Stopwatch]::StartNew();$attempts=0
 Write-FgoFlowEvent $Context 'grand-class-label-wait' @{class=$Class;index=$Expected.CurrentIndex;warId=$row.WarId;seconds=$Seconds}
 do{
  Assert-FgoFlowReadTarget $Context
  $snapshot=Read-FgoFlowSnapshot $Context;$current=Read-FgoFlowData $Context GrandClasses;$attempts++
  foreach($key in @('Root','Manager','GrandRoot','CurrentIndex','SceneState')){if($null -eq $Expected.$key -or $current.$key -cne $Expected.$key){throw "Grand class selector changed during label wait: $key"}}
  $fresh=@($current.Classes|Where-Object Name -CEQ $name)
  if($fresh.Count -ne 1){throw 'Grand class row changed during label wait'}
  foreach($key in @('Index','WarId','Board','Info')){if($null -eq $row.$key -or $fresh[0].$key -cne $row.$key){throw "Grand class row changed during label wait: $key"}}
  $button=Get-FgoGrandClassLabel $snapshot $current $Class
  if($button){
   Write-FgoFlowEvent $Context 'grand-class-label-ready' @{class=$Class;index=$current.CurrentIndex;warId=$fresh[0].WarId;attempts=$attempts;seconds=[Math]::Round($timer.Elapsed.TotalSeconds,3);address=$button.Address;panel=$button.Panel}
   return
  }
  Start-Sleep -Milliseconds 150
 }while($timer.Elapsed.TotalSeconds -lt $Seconds)
 throw 'Timed out waiting for the centered grand class label; no input sent'
}
function Show-FgoGrandClass($Context,[string]$Class){
 $name="冠位戴冠戦`n$Class"
 for($scroll=0;$scroll -le 16;$scroll++){
  $s=Read-FgoFlowSnapshot $Context
  $list=Read-FgoFlowData $Context GrandClasses
  $rows=@($list.Classes|Where-Object Name -CEQ $name)
  if($rows.Count -ne 1){throw 'Requested grand class is not in the current owned selector'}
  if(Get-FgoGrandClassLabel $s $list $Class){return}
  if(-not $list.InputEnabled){Start-Sleep -Milliseconds 300;continue}
  if($scroll -eq 16){throw 'Requested grand class did not become visible'}
  $delta=$rows[0].Index-$list.CurrentIndex;$count=$list.Classes.Count
  if($delta -gt $count/2){$delta-=$count}elseif($delta -lt -$count/2){$delta+=$count}
  if($delta -eq 0){Wait-FgoGrandClassLabel $Context $Class $list;return}
  $direction=if($delta -lt 0){'Up'}else{'Down'}
  Write-FgoFlowEvent $Context 'grand-class-scroll' (Invoke-FgoListScroll $Context {Read-FgoFlowData $Context GrandClasses} -Direction $direction -HorizontalFraction 0.8)
  $null=Wait-FgoFlow $Context {param($v)
   if(Test-FgoFlowText $v $Class){return $true}
   $current=Read-FgoFlowData $Context GrandClasses
   if($current.Root -ne $list.Root -or $current.Manager -ne $list.Manager -or $current.GrandRoot -ne $list.GrandRoot){throw 'Grand class selector owner changed'}
   $current.InputEnabled -and $current.CurrentIndex -ne $list.CurrentIndex
  } 15
 }
}
function Get-FgoGrandEntrance($Snapshot,$Terminal){
 $button=Get-FgoGrandEntranceButton $Snapshot $Terminal
 if($button){return $button.Text}
 return $null
}
function Get-FgoGrandEntranceButton($Snapshot,$Terminal){
 if($Snapshot.Status -cne 'matched' -or $Snapshot.Scene -cne 'TerminalSceneComponent' -or $Snapshot.SceneState -cne 'Idle' -or
  $Snapshot.SceneChanging -or $Terminal.Status -cne 'matched' -or $Terminal.SceneState -cne 'Idle' -or $Terminal.Root -ne $Snapshot.SceneRoot -or
  -not $Terminal.InputEnabled -or $Terminal.FolderWarId -ne 0 -or $Terminal.Quests.Count -ne 0){return $null}
 $row=$Terminal.GrandEntrance
 if(-not $row -or $Terminal.GrandCategoryWarId -le 0 -or $row.WarId -ne $Terminal.GrandCategoryWarId -or $row.BoardType -ne 8 -or
  -not $row.Row -or -not $row.Info -or -not $row.Area -or -not $row.View -or -not $row.Draw){return $null}
 $button=$row.Button
 if(-not $button -or $button.Type -cne 'UISprite' -or $button.Text -cnotmatch '^chaldea_category_[0-9]+$' -or
  -not $button.FullyVisible -or -not $button.CenterVisible -or -not $button.GeometrySupportsInput -or $button.Panel -ne $Terminal.Viewport.Panel){return $null}
 return Get-FgoMemoryButton $Snapshot -Text $button.Text -Type UISprite -OwnedAddress $button.Address -OwnedPanel $button.Panel
}
function Assert-FgoSameGrandEntrance($Current,$Expected){
 foreach($key in @('Root','ListRoot','Manager','GrandCategoryWarId')){if(-not $Expected.$key -or $Current.$key -ne $Expected.$key){throw "Grand category owner changed: $key"}}
 foreach($key in @('Row','Info','Area','View','Draw','WarId','BoardType')){if(-not $Expected.GrandEntrance.$key -or $Current.GrandEntrance.$key -ne $Expected.GrandEntrance.$key){throw "Grand category row changed: $key"}}
 foreach($key in @('Address','Panel','Type','Text')){if($Current.GrandEntrance.Button.$key -cne $Expected.GrandEntrance.Button.$key){throw "Grand category sprite changed: $key"}}
}
function Read-FgoRecoveryQuestList {
 param($Context,$RequestedQuest,[ValidateRange(1,8)][int]$MaxReadAttempts=8)
 # Only this already-verified return from battle can wait through a failed
 # full-UI read. Keep the same live scene and process; never reuse old widgets.
 Assert-FgoFlowReadTarget $Context
 $origin=Read-FgoFlowScene $Context
 if($origin.Status -cne 'matched' -or $origin.Scene -cne 'TerminalSceneComponent' -or $origin.SceneState -cne 'Idle' -or $origin.SceneChanging){throw 'AP recovery did not remain in the terminal quest-list scene'}
 $assertScene={param($Current)
  foreach($key in @('Status','SceneManager','SceneRoot','Scene','SceneState','SceneChanging')){
   if($Current.$key -cne $origin.$key){throw "AP recovery scene changed while waiting: $key"}
  }
 }
 for($attempt=1;$attempt -le $MaxReadAttempts;$attempt++){
  if($attempt -gt 1){Assert-FgoFlowReadTarget $Context}
  & $assertScene (Read-FgoFlowScene $Context)
  try{$snapshot=Read-FgoFlowSnapshot $Context}catch{
   $reason=$_.Exception.GetBaseException().Message
   if($reason -cnotin @('Flow snapshot unavailable: Pointer outside supported user address space','Flow snapshot unavailable: Flow state changed during read','Flow snapshot unavailable: Flow changed before snapshot validation')){throw}
   & $assertScene (Read-FgoFlowScene $Context)
   if($attempt -eq $MaxReadAttempts){throw}
   Write-FgoFlowEvent $Context 'recovery-quest-list-read-wait' @{attempt=$attempt;maxReadAttempts=$MaxReadAttempts;reason=$reason;questId=$RequestedQuest.id;sceneRoot=$origin.SceneRoot}
   Start-Sleep -Milliseconds 250
   continue
  }
  & $assertScene $snapshot
  $terminal=Read-FgoFlowData $Context Terminal
  if(-not (Test-FgoCoronationQuestList $snapshot $terminal $RequestedQuest)){throw 'AP recovery requires the same coronation quest list; no home or lobby navigation attempted'}
  return @{snapshot=$snapshot;terminal=$terminal}
 }
}
function Open-FgoMemoryQuest {
 param($Context,[ValidateSet('Lobby','QuestList','QuestConfirm','Support')][string]$StopAt='Support',[string]$QuestName='冠位研鑽戦〔エクストラⅡ〕 水Ⅶ',[scriptblock]$RecoverAp,[switch]$RequireQuestList,[int]$QuestId)
 $requestedQuest=Get-FgoCoronationQuest $QuestName $QuestId
 $selectionReceipt=$null
 $grandTitle="冠位戴冠戦`n$($requestedQuest.class)"
 Start-FgoFlowLap $Context.timing 'grand_extract' 'プロセスメモリ読取：冠位戴冠戦データ抽出'
 if($RequireQuestList){$ready=Read-FgoRecoveryQuestList $Context $requestedQuest;$s=$ready.snapshot;$t=$ready.terminal}
 else{$s=Read-FgoFlowSnapshot $Context}
 if($s.Scene -eq 'FollowerRootComponent' -and $StopAt -eq 'Support'){Complete-FgoFlowLap $Context.timing 'grand_extract' 'skipped' @{scene=$s.Scene};return}
 if($s.Scene -ne 'TerminalSceneComponent'){throw 'Quest navigation requires the terminal scene'}
 if((Get-FgoSilverApEntry $s) -ceq 'item-list'){throw 'An existing AP item list has no verified quest selection in this run'}
 if(-not $RequireQuestList){$t=(Read-FgoFlowData $Context Terminal)}
 if($RequireQuestList -and -not (Test-FgoCoronationQuestList $s $t $requestedQuest)){throw 'AP recovery requires the same coronation quest list; no home or lobby navigation attempted'}
 Complete-FgoFlowLap $Context.timing 'grand_extract' -Data @{banner=$t.GrandBanner;grandWarId=$t.GrandWarId;questCount=$t.Quests.Count}
 if((Test-FgoFlowText $s 'クエストを開始') -or (Test-FgoFlowText $s 'APを回復する')){
  $rows=@($t.Quests|Where-Object Name -CEQ $QuestName)
  if($rows.Count -ne 1 -or $rows[0].QuestId -ne $requestedQuest.id -or $rows[0].WarId -ne $t.GrandWarId){throw 'The open confirmation has no matching quest in the current grand class list'}
  $entryText=if(Test-FgoFlowText $s 'クエストを開始'){'クエストを開始'}else{'APを回復する'}
  $null=Get-FgoMemoryButton $s $entryText -RequiredText $QuestName
  if($StopAt -eq 'QuestConfirm'){return}
  if($StopAt -ne 'Support'){throw 'A quest confirmation is already open'}
 }else{
  if(-not $t.Quests.Count -and -not (Test-FgoFlowText $s 'btn_grand_select' UISprite)){
   Start-FgoFlowLap $Context.timing 'terminal_lobby' 'ターミナル→戴冠戦ロビー（バナー特定）'
   # The terminal list keeps its previous scroll position after a battle, so
   # the banner may be above the viewport. Search downward first, then upward.
   $downLimit=12;$totalLimit=48
   for($i=0;$i -le $totalLimit;$i++){
    $s=Read-FgoFlowSnapshot $Context;$t=(Read-FgoFlowData $Context Terminal)
    $entrance=Get-FgoGrandEntranceButton $s $t
    if($entrance){
     $entranceOwner=$t
     Push-FgoFlowButton $Context $entrance.Text UISprite '' {
      param($v)
      $live=Read-FgoFlowData $Context Terminal
      Assert-FgoSameGrandEntrance $live $entranceOwner
      $button=Get-FgoGrandEntranceButton $v $live
      $button -and $button.Address -eq $entrance.Address -and $button.Panel -eq $entrance.Panel
     } -OwnedAddress $entrance.Address -OwnedPanel $entrance.Panel
     break
    }
    if($i -eq $totalLimit){throw 'Grand quest category was not found in the live list'}
    $direction=if($i -lt $downLimit){'Down'}else{'Up'}
    Write-FgoFlowEvent $Context 'terminal-scroll' (Invoke-FgoListScroll $Context {(Read-FgoFlowData $Context Terminal)} -Direction $direction);Start-Sleep -Milliseconds 800
   }
   $s=Wait-FgoFlow $Context {param($v)Test-FgoFlowText $v 'btn_grand_select' UISprite}
   Complete-FgoFlowLap $Context.timing 'terminal_lobby'
  }
  if(-not $t.Quests.Count -and (Test-FgoFlowText $s 'btn_grand_select' UISprite)){
   if($StopAt -eq 'Lobby'){return}
   Start-FgoFlowLap $Context.timing 'challenge' '冠位戴冠戦ロビー「挑戦する」'
   $t=(Read-FgoFlowData $Context Terminal)
   if($t.GrandName -cne $grandTitle){
    Show-FgoGrandClass $Context $requestedQuest.class
    # The lobby's guide arrow can overlap the class label center. Use the
    # interior right half of that same live label; all overlay guards still apply.
    Push-FgoFlowButton $Context $requestedQuest.class -HorizontalPosition Right
    $null=Wait-FgoFlow $Context {param($v)(Read-FgoFlowData $Context Terminal).GrandName -ceq $grandTitle}
   }
   $t=(Read-FgoFlowData $Context Terminal);if($t.GrandClassState -ne 2){throw 'Grand class selection is not awaiting input'}
   $challengeButton=Get-FgoMemoryButton (Read-FgoFlowSnapshot $Context) 'btn_grand_select' -Type UISprite
   Push-FgoFlowButton $Context 'btn_grand_select' UISprite
   try{$null=Wait-FgoFlow $Context {param($v)@((Read-FgoFlowData $Context Terminal).Quests|Where-Object Name -CEQ $QuestName).Count -eq 1}}
   catch{
    if($_.Exception.Message -notlike 'Memory transition was not confirmed:*'){throw}
    $again=Read-FgoFlowData $Context Terminal
    if($again.Root -ne $t.Root -or $again.GrandRoot -ne $t.GrandRoot -or $again.GrandWarId -ne $t.GrandWarId -or
     $again.GrandName -cne $t.GrandName -or $again.GrandClassState -ne 2 -or $again.Quests.Count -ne 0){throw}
    $sameButton=Get-FgoMemoryButton (Read-FgoFlowSnapshot $Context) 'btn_grand_select' -Type UISprite
    if($sameButton.Address -ne $challengeButton.Address -or $sameButton.Panel -ne $challengeButton.Panel){throw 'Grand challenge button changed after unconfirmed input'}
    Write-FgoFlowEvent $Context 'challenge-input-unconfirmed' @{grandWarId=$t.GrandWarId;button=$sameButton.Address}
    Push-FgoFlowButton $Context 'btn_grand_select' UISprite
    $null=Wait-FgoFlow $Context {param($v)@((Read-FgoFlowData $Context Terminal).Quests|Where-Object Name -CEQ $QuestName).Count -eq 1}
   }
   Complete-FgoFlowLap $Context.timing 'challenge'
  }
  if($StopAt -eq 'QuestList'){return}
  if($StopAt -eq 'Lobby'){throw 'Already inside a grand quest list'}
  Start-FgoFlowLap $Context.timing 'quest_select' 'クエスト選択'
  for($i=0;$i -le 16;$i++){
   $t=(Read-FgoFlowData $Context Terminal);$q=@($t.Quests|Where-Object Name -CEQ $QuestName)
   if($q.Count -ne 1){throw 'Requested quest is not in the current grand class list'}
   if($q[0].QuestId -ne $requestedQuest.id){throw 'The live quest ID differs from the requested quest'}
   if($q[0].Button -and $q[0].Button.CenterVisible){$selectionReceipt=Invoke-FgoQuestRow $Context $QuestName -ExpectedQuestId $requestedQuest.id;Write-FgoFlowEvent $Context 'quest-selected' $selectionReceipt;break}
   if($i -eq 16){throw 'Requested quest did not become visible'}
   Write-FgoFlowEvent $Context 'quest-scroll' (Invoke-FgoListScroll $Context {(Read-FgoFlowData $Context Terminal)} -QuestName $QuestName);Start-Sleep -Milliseconds 800
  }
  # A successful selection may open the AP item list directly. Wait on reads
  # only; never repeat the quest tap because a different dialog appeared.
  $s=Wait-FgoFlow $Context {param($v)(Test-FgoFlowText $v 'クエストを開始') -or (Get-FgoSilverApEntry $v)}
  if((Get-FgoSilverApEntry $s) -cne 'item-list'){
   $entryText=if(Test-FgoFlowText $s 'クエストを開始'){'クエストを開始'}else{'APを回復する'}
   $null=Get-FgoMemoryButton $s $entryText -RequiredText $QuestName
  }
  if($StopAt -eq 'QuestConfirm'){Complete-FgoFlowLap $Context.timing 'quest_select';return}
 }
 $s=Read-FgoFlowSnapshot $Context
 if((Get-FgoSilverApEntry $s) -ceq 'item-list'){
  $cost=$Context.reader.ReadGrandQuestApCost($requestedQuest.id)
  Assert-FgoSilverApQuestSelection $cost $selectionReceipt $QuestName $requestedQuest.id
  if(-not $RecoverAp){throw 'AP is below the quest cost; no recovery item was used'}
  Write-FgoFlowEvent $Context 'quest-ap-recovery-entry' @{entry='item-list';questId=$cost.QuestId;cost=$cost.Cost}
  & $RecoverAp $Context $requestedQuest @{cost=$cost.Cost;selection=$selectionReceipt}
  $s=Wait-FgoFlow $Context {param($v)
   if(Test-FgoFlowText $v 'クエストを開始'){return $true}
   if($v.Scene -ne 'TerminalSceneComponent' -or $v.SceneChanging -or (Get-FgoSilverApEntry $v)){return $false}
   $t=Read-FgoFlowData $Context Terminal;$q=@($t.Quests|Where-Object {$_.QuestId -eq $requestedQuest.id -and $_.Name -ceq $QuestName})
   if($t.Root -ne $selectionReceipt.root -or -not $t.InputEnabled -or $q.Count -ne 1){return $false}
   Assert-FgoWidgetUncovered $v $q[0].Button;return $true
  } 30
  if(-not (Test-FgoFlowText $s 'クエストを開始')){
   # The verified recovery finished and returned to the list. This is a new
   # selection after recovery, not a retry of the earlier submitted input.
   $selectionReceipt=Invoke-FgoQuestRow $Context $QuestName -AcceptOpenedConfirmation -ExpectedQuestId $requestedQuest.id
   $event=if($selectionReceipt.status -ceq 'already-confirmed'){'quest-confirmation-open-after-recovery'}else{'quest-selected-after-recovery'}
   Write-FgoFlowEvent $Context $event $selectionReceipt
   $s=Wait-FgoFlow $Context {param($v)(Test-FgoFlowText $v 'クエストを開始') -or (Get-FgoSilverApEntry $v)}
   if(-not (Test-FgoFlowText $s 'クエストを開始')){throw 'AP recovery did not make the selected quest ready; no further recovery attempted'}
  }
 }
 if(Test-FgoFlowText $s 'APを回復する'){
  $ap=Get-FgoConfirmationAp $s 'APを回復する';Write-FgoFlowEvent $Context 'quest-ap' $ap
  if(-not $RecoverAp){throw 'AP is below the quest cost; no recovery item was used'}
  & $RecoverAp $Context $requestedQuest $ap
  $null=Wait-FgoFlow $Context {param($v)Test-FgoFlowText $v 'クエストを開始'} 30
 }
 $ap=Get-FgoConfirmationAp (Read-FgoFlowSnapshot $Context) 'クエストを開始'
 Write-FgoFlowEvent $Context 'quest-ap' $ap
 if(-not $ap.enough){throw 'AP is below the quest cost; no recovery item was used'}
 $pods=Get-FgoConfirmationStormPods (Read-FgoFlowSnapshot $Context) 'クエストを開始'
 Write-FgoFlowEvent $Context 'quest-pods' $pods
 if(-not $pods.enough){throw 'Insufficient storm pods for the selected quest'}
 Push-FgoFlowButton $Context 'クエストを開始' UILabel $QuestName {param($v) (Get-FgoConfirmationAp $v 'クエストを開始').enough -and (Get-FgoConfirmationStormPods $v 'クエストを開始').enough}
 $null=Wait-FgoFlow $Context {param($v)$v.Scene -eq 'FollowerRootComponent'}
 if($Context.timing -and $Context.timing.active.Contains('quest_select')){Complete-FgoFlowLap $Context.timing 'quest_select' -Data @{questName=$QuestName}}
}
function Start-FgoMemoryParty($Context,[int]$QuestId){
 $s=Wait-FgoFlow $Context {param($v)$v.Scene -eq 'BattleRootComponent' -or ($v.Scene -eq 'PartyOrganizationRootComponent' -and $v.SceneState -eq 'WaitQuest')} 90
 # Repeat sorties may pass through the party scene without awaiting input.
 # The next stage verifies the live battle quest before any battle action.
 if($s.Scene -eq 'BattleRootComponent'){return}
 if((Read-FgoFlowData $Context PartyQuest) -ne $QuestId){throw 'Prepared party belongs to another quest or is not ready'}
 Push-FgoFlowButton $Context 'buttontxt_queststart' UISprite
 $null=Wait-FgoFlow $Context {param($v)$v.Scene -eq 'BattleRootComponent'} 90
}

