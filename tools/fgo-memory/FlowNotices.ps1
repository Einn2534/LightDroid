# Shared memory-verified notices for farming login and event navigation.
function Test-FgoLoginBonusScreen($Snapshot){
 if($Snapshot.Status -ne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -ne 'TerminalSceneComponent' -or $Snapshot.SceneState -ne 'Idle'){return $false}
 $close=@($Snapshot.Widgets|Where-Object {$_.Type -eq 'UILabel' -and $_.Text -ceq '閉じる' -and $_.CenterVisible})
 if($close.Count -ne 1){return $false}
 $owned=@($Snapshot.Widgets|Where-Object {$_.Panel -eq $close[0].Panel -and $_.Type -eq 'UILabel' -and $_.CenterVisible})
 return @($owned|Where-Object {$_.Text -and ($_.Text -ceq 'ログインボーナス！' -or $_.Text.EndsWith('ログインボーナス'))}).Count -eq 1 -and
  @($owned|Where-Object {$_.Text -and $_.Text.Contains('GET!')}).Count -eq 1
}
function Test-FgoMasterMissionUpdateScreen($Snapshot){
 if($Snapshot.Status -ne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -ne 'TerminalSceneComponent' -or $Snapshot.SceneState -ne 'Idle'){return $false}
 $message="マスターミッションが更新されました。`n新たに開放されたミッションに挑戦しましょう。"
 $labels=@($Snapshot.Widgets|Where-Object {$_.Type -eq 'UILabel' -and $_.CenterVisible})
 $prompt=@($labels|Where-Object Text -CEQ $message)
 $close=@($labels|Where-Object Text -CEQ '閉じる')
 $open=@($labels|Where-Object Text -CEQ 'マスターミッションへ')
 return $prompt.Count -eq 1 -and $close.Count -eq 1 -and $open.Count -eq 1 -and
  $prompt[0].Panel -eq $close[0].Panel -and $close[0].Panel -eq $open[0].Panel
}
function Get-FgoPodCapacityNoticeText {
 param([switch]$Full)
 if($Full){return "ストーム・ポッドの所持数が`n所持上限に達しているため`nログインボーナスのストーム・ポッドを`n受け取れませんでした。"}
 return "ストーム・ポッドの所持数が所持上限に`n近づいています。`n`n次回ログインボーナス獲得時に`n所持上限に到達します。`n`n所持上限に到達した場合、`nログインボーナスのストーム・ポッドの`n一部または全部を受け取れません。"
}
function Get-FgoPodCapacityNoticeMessage($Snapshot){
 if($Snapshot.Status -ne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -ne 'TerminalSceneComponent' -or $Snapshot.SceneState -ne 'Idle'){return $null}
 $labels=@($Snapshot.Widgets|Where-Object {$_.Type -eq 'UILabel' -and $_.CenterVisible})
 $messages=@((Get-FgoPodCapacityNoticeText),(Get-FgoPodCapacityNoticeText -Full))
 $prompt=@($labels|Where-Object {$_.Text -cin $messages})
 $close=@($labels|Where-Object Text -CEQ '閉じる')
 if($prompt.Count -eq 1 -and $close.Count -eq 1 -and $prompt[0].Panel -eq $close[0].Panel){return $prompt[0].Text}
 return $null
}
function Test-FgoPodCapacityNoticeScreen($Snapshot){
 return [bool](Get-FgoPodCapacityNoticeMessage $Snapshot)
}
function Get-FgoFullscreenImageNotice($Snapshot){
 if($Snapshot.Status -cne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -cne 'TerminalSceneComponent' -or $Snapshot.SceneState -cne 'Idle'){return $null}
 $closes=@($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UISprite' -and $_.Text -ceq 'btn_close01' -and $_.CenterVisible -and $_.GeometrySupportsInput -ne $false})
 if($closes.Count -ne 1 -or -not $closes[0].PanelOwner){return $null};$close=$closes[0]
 # A masked image is descriptive only. Input is authorized solely by the
 # separate unmasked close control, shared owner, and fresh button checks.
 $images=@($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UITexture' -and $_.CenterVisible -and $_.FullyVisible -and $_.PanelOwner -eq $close.PanelOwner -and $_.Panel -ne $close.Panel -and $_.PanelDepth -eq $close.PanelDepth-1 -and [Math]::Abs($_.Left) -lt 2 -and [Math]::Abs($_.Top) -lt 2 -and [Math]::Abs($_.Right-1280) -lt 2 -and [Math]::Abs($_.Bottom-720) -lt 2})
 if($images.Count -ne 1){return $null};$image=$images[0]
 $owned=@($Snapshot.Widgets|Where-Object {$_.CenterVisible -and $_.Panel -in @($image.Panel,$close.Panel)})
 if($owned.Count -ne 2 -or $close.X -lt $image.Right-128 -or $close.Y -gt $image.Top+96){return $null}
 return @{close=$close;image=$image;identity=(@($Snapshot.SceneRoot,$image.PanelOwner,$image.Address,$close.Address)|ConvertTo-Json -Compress)}
}
function Test-FgoImageNoticeScreen($Snapshot){
 if($Snapshot.Status -ne 'matched' -or $Snapshot.SceneChanging -or $Snapshot.Scene -ne 'TerminalSceneComponent' -or $Snapshot.SceneState -ne 'Idle'){return $false}
 $close=@($Snapshot.Widgets|Where-Object {$_.Type -eq 'UILabel' -and $_.Text -ceq '閉じる' -and $_.CenterVisible})
 if($close.Count -ne 1){return $false}
 $owned=@($Snapshot.Widgets|Where-Object Panel -eq $close[0].Panel)
 # Recognize the reusable image notice layout, independently of event title,
 # dates, artwork or image dimensions. Only its lone Close control is actionable.
 $images=@($owned|Where-Object {$_.Type -eq 'UITexture' -and $_.CenterVisible})
 $backgrounds=@($owned|Where-Object {$_.Type -eq 'UISprite' -and $_.Text -ceq 'clear00' -and $_.CenterVisible})
 $buttons=@($owned|Where-Object {$_.Type -eq 'UISprite' -and $_.Text -ceq 'btn_bg_01' -and $_.CenterVisible})
 if($images.Count -ne 1 -or $backgrounds.Count -ne 1 -or $buttons.Count -ne 1){return $false}
 if(-not $images[0].FullyVisible -or $images[0].Width -lt 160 -or $images[0].Height -lt 80){return $false}
 $button=$buttons[0];$label=$close[0];$background=$backgrounds[0];$image=$images[0]
 # Text baselines can shift by one logical pixel (1.25 screen pixels).
 # Keep equal dimensions, a <=2px center offset and interior hit geometry.
 if([Math]::Abs($button.X-$label.X) -gt 2 -or [Math]::Abs($button.Y-$label.Y) -gt 2 -or
   $button.Width -ne $label.Width -or $button.Height -ne $label.Height){return $false}
 if(-not $button.FullyVisible -or -not $label.FullyVisible -or $label.GeometrySupportsInput -eq $false -or $button.GeometrySupportsInput -eq $false -or
  $label.X -le $button.Left+2 -or $label.X -ge $button.Right-2 -or $label.Y -le $button.Top+2 -or $label.Y -ge $button.Bottom-2){return $false}
 if($background.Left -gt $image.Left -or $background.Top -gt $image.Top -or $background.Right -lt $image.Right -or
   $background.Bottom -lt $image.Bottom -or $label.X -lt $background.Left -or $label.X -gt $background.Right -or
   $label.Y -lt $background.Top -or $label.Y -gt $background.Bottom){return $false}
 return @($owned|Where-Object {$_.Type -eq 'UILabel' -and $_.CenterVisible -and $_.Text -and $_.Text -cne '閉じる'}).Count -eq 0 -and
  @($owned|Where-Object {$_.Type -eq 'UISprite' -and $_.CenterVisible -and $_.Text -cnotin @('clear00','btn_bg_01')}).Count -eq 0
}
function Get-FgoImageNoticeIdentity($Snapshot){
 if(-not (Test-FgoImageNoticeScreen $Snapshot)){throw 'The current dialog is not an image notice'}
 $button=@($Snapshot.Widgets|Where-Object {$_.Type -eq 'UILabel' -and $_.Text -ceq '閉じる' -and $_.CenterVisible})[0]
 $owned=@($Snapshot.Widgets|Where-Object Panel -eq $button.Panel)
 $image=@($owned|Where-Object {$_.Type -eq 'UITexture' -and $_.CenterVisible})[0]
 # Captions distinguish consecutive notices that reuse the same panel. Their
 # wording is an identity check only; it never determines whether to close.
 $captions=@($owned|Where-Object {$_.Type -eq 'UILabel' -and $_.Text -and $_.Text -cne '閉じる'}|ForEach-Object Text|Sort-Object -Unique)
 return (@($Snapshot.SceneRoot,$button.Panel,$image.Address)+$captions|ConvertTo-Json -Compress)
}
function Get-FgoCommonNotice($Snapshot){
 $kind=$null;$text='閉じる';$type='UILabel';$required=$null;$layoutIdentity=$null
 if(@($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UILabel' -and $_.CenterVisible -and $_.Text -and $_.Text.Contains('データが更新されました。')}).Count){$kind='data-updated';$required='データが更新されました。'}
 elseif(@($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UILabel' -and $_.CenterVisible -and $_.Text -and $_.Text.Contains('フレンドポイントを獲得しました。')}).Count){$kind='friend-points';$required='フレンドポイントを獲得しました。'}
 elseif(Test-FgoLoginBonusScreen $Snapshot){$kind='login-bonus';$required='ログインボーナス'}
 elseif(Test-FgoMasterMissionUpdateScreen $Snapshot){$kind='master-mission';$required="マスターミッションが更新されました。`n新たに開放されたミッションに挑戦しましょう。"}
 elseif(Test-FgoPodCapacityNoticeScreen $Snapshot){$kind='pod-capacity';$required=Get-FgoPodCapacityNoticeMessage $Snapshot}
 elseif(Test-FgoSupportRefreshCooldownScreen $Snapshot){$kind='support-refresh-cooldown';$required=Get-FgoSupportRefreshCooldownText}
 elseif(Test-FgoImageNoticeScreen $Snapshot){$kind='image';$layoutIdentity=Get-FgoImageNoticeIdentity $Snapshot}
 elseif($fullscreen=Get-FgoFullscreenImageNotice $Snapshot){$kind='fullscreen-image';$text='btn_close01';$type='UISprite';$layoutIdentity=$fullscreen.identity}
 if(-not $kind){return $null}
 $button=Get-FgoMemoryButton $Snapshot $text -Type $type -RequiredText $required
 $captions=@($Snapshot.Widgets|Where-Object {$_.Panel -eq $button.Panel -and $_.Type -ceq 'UILabel' -and $_.Text}|ForEach-Object Text|Sort-Object -Unique)
 $identity=(@($Snapshot.SceneRoot,$button.Panel,$button.Address,$kind,$layoutIdentity)+$captions|ConvertTo-Json -Compress)
 return @{kind=$kind;text=$text;type=$type;requiredText=$required;button=$button;identity=$identity}
}
function Invoke-FgoCommonNotice {
 param($Context,$Notice,[scriptblock]$CheckLimit={},[scriptblock]$Record,[scriptblock]$ReadSnapshot,[ValidateRange(1,180)][int]$Seconds=90)
 if(-not $ReadSnapshot){$ReadSnapshot={Read-FgoFlowSnapshot $Context}}
 & $CheckLimit;$before=& $ReadSnapshot;$current=Get-FgoCommonNotice $before
 if(-not $current -or ($Notice -and $current.identity -cne $Notice.identity)){throw 'Common notice changed before input'}
 $identity=$current.identity
 $receipt=Invoke-FgoMemoryButton $Context -Text $current.text -Type $current.type -RequiredText $current.requiredText -SnapshotValidator {
  param($v)& $CheckLimit;$fresh=Get-FgoCommonNotice $v;return $fresh -and $fresh.identity -ceq $identity
 } -BeforeSend {
  param($button,$frame)& $CheckLimit
  if($Record){& $Record 'input-attempt' @{kind='common-notice';noticeKind=$current.kind;identity=$identity;address=$button.Address;panel=$button.Panel}}
 }
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)
 $successorIdentity=$null;$successorSince=$null
 do {
  & $CheckLimit;Start-Sleep -Milliseconds 250;$after=& $ReadSnapshot
  try{$remaining=if(-not $after.SceneChanging){Get-FgoCommonNotice $after}else{$null}}catch{
   # A successor panel can cover the outgoing notice during its animation.
   # This is observation after the one submitted input; never tap again.
   if($_.Exception.GetBaseException().Message -cne 'Another active UI panel covers the button' -or [DateTimeOffset]::UtcNow -ge $until){throw}
   $successorIdentity=$null;$successorSince=$null;continue
  }
  $originalStillVisible=@($after.Widgets|Where-Object {$_.CenterVisible -and $_.Address -eq $current.button.Address -and $_.Panel -eq $current.button.Panel -and $_.Type -ceq $current.type -and $_.Text -ceq $current.text}).Count -gt 0
  if($after.SceneChanging -or ($remaining -and $remaining.identity -cne $identity) -or (-not $remaining -and -not $originalStillVisible)){
   # Consecutive login notices reuse their widgets while animating. Require
   # a stable successor instead of returning during a one-frame mismatch.
   $nextIdentity=if($after.SceneChanging){'scene-changing'}elseif($remaining){$remaining.identity}else{"$($after.SceneRoot)/notice-absent"}
   if($nextIdentity -cne $successorIdentity){$successorIdentity=$nextIdentity;$successorSince=[DateTimeOffset]::UtcNow}
   if(-not $after.SceneChanging -and ([DateTimeOffset]::UtcNow-$successorSince).TotalMilliseconds -lt 500){continue}
   if($Record){& $Record 'input-confirmed' @{kind='common-notice';noticeKind=$current.kind;identity=$identity;receipt=$receipt}}
   else{Write-FgoFlowEvent $Context 'common-notice-closed' @{kind=$current.kind;receipt=$receipt}}
   return $receipt
  }else{$successorIdentity=$null;$successorSince=$null}
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Common notice input did not advance; no retry'
}
