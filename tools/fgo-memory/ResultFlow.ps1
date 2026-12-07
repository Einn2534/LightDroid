# Result navigation is driven by the current owned screen, not a fixed tap count.
function Get-FgoEquipmentRewardDetailButton($Snapshot){
 if($Snapshot.Status -cne 'matched' -or $Snapshot.Scene -cne 'BattleRootComponent' -or $Snapshot.SceneChanging){return $null}
 $back=@($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UISprite' -and $_.Text -ceq 'btn_servantdetail_return2' -and $_.CenterVisible})
 if($back.Count -ne 1){return $null}
 $title=@($Snapshot.Widgets|Where-Object {$_.Type -ceq 'UILabel' -and $_.Text -ceq '概念礼装' -and $_.CenterVisible -and $_.Panel -eq $back[0].Panel})
 if($title.Count -eq 1){return $back[0]}
 return $null
}
function Complete-FgoEquipmentRewardDetail([string]$Repo,$Screen){
 $raw=& (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $Repo 'scripts/Close-FgoEquipmentRewardDetail.ps1') `
  -ExpectedBattleId $Screen.BattleId -Environment $Screen.Environment -ResultWindow $Screen.ResultWindow -PayloadAddress $Screen.PayloadAddress
 $code=$LASTEXITCODE;$result=($raw -join "`n")|ConvertFrom-Json
 if($code -ne 0 -or $result.status -notin @('closed','already-advanced')){throw "Equipment reward detail did not close: $($result.reason)"}
 return $result
}
function Assert-FgoEquipmentRewardUncovered([string]$Repo){
 $raw=& (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $Repo 'scripts/Read-FgoFlow.ps1') -IncludeSprites
 if($LASTEXITCODE -ne 0){throw 'Equipment reward overlay could not be checked'}
 $ui=$raw|ConvertFrom-Json
 if($ui.status -ne 'matched' -or $ui.scene -ne 'BattleRootComponent' -or $ui.sceneChanging){throw 'Equipment reward scene changed before input'}
 if(@($ui.widgets|Where-Object {$_.Type -eq 'UISprite' -and $_.Text -ceq 'btn_servantdetail_return2' -and $_.CenterVisible}).Count){throw 'Equipment detail is open; result touch was not sent'}
}
function Assert-FgoSameResult($Current,$Expected){
 if($Current.Status -ne 'matched' -or $Expected.Status -ne 'matched'){throw 'Result identity is unavailable'}
 foreach($key in @('Environment','DataAddress','ResultWindow','PayloadAddress','BattleId')){
  if($null -eq $Current.$key -or $Current.$key -cne $Expected.$key){throw "Result identity changed: $key"}
 }
}
function Get-FgoResultAction($Screen){
 if($Screen.Status -ne 'matched'){return $null}
 $kind=switch -CaseSensitive ($Screen.ScreenState){
  'TouchWait_Bonds' {if($Screen.AwaitingTouch){'Touch'}}
  'TouchWait_Exp' {if($Screen.AwaitingTouch){'Touch'}}
  'showEq' {if($Screen.AwaitingTouch -and $Screen.Screen -eq 'equipment-reward' -and $Screen.TouchSprite -ceq 'img_txt_touchscreen'){'Touch'}}
  'action_BondUp' {if($Screen.BondUpAvailable){'BondUp'}}
  'twait' {if($Screen.LevelUpAvailable){'LevelUp'}}
  'Open_Eqlevelup' {if($Screen.LevelUpAvailable){'LevelUp'}}
  'wait_touchitem' {if($Screen.NextAvailable){'Next'}}
 }
 if(-not $kind){return $null}
 if([string]::IsNullOrWhiteSpace($Screen.InputKey)){throw 'Result input identity is unavailable'}
 return @{kind=$kind;key=$Screen.InputKey;x=$(if($kind -eq 'Next'){1110}elseif($Screen.ScreenState -eq 'showEq'){1050}else{640});y=$(if($kind -eq 'Next'){640}else{650})}
}
function Test-FgoResultAdvanced($Current,$Before){
 Assert-FgoSameResult $Current $Before
 return $Current.ScreenState -cne $Before.ScreenState -or
  ($Before.BondUpAvailable -and $Current.BondUpAvailable -and
   ($Current.BondServantIndex -gt $Before.BondServantIndex -or
    ($Current.BondServantIndex -eq $Before.BondServantIndex -and $Current.BondIndex -gt $Before.BondIndex)))
}
function Invoke-FgoResultSequence {
 param([Parameter(Mandatory)][scriptblock]$Read,[Parameter(Mandatory)][scriptblock]$Tap,
  [Parameter(Mandatory)][scriptblock]$Record,[Parameter(Mandatory)][scriptblock]$Elapsed,
  [double]$Deadline,[int]$TransitionSeconds=15,[int]$MaxActions=24,
  [scriptblock]$CheckLimit={},[scriptblock]$ReadCompletion,
  [scriptblock]$Delay={param($Milliseconds) Start-Sleep -Milliseconds $Milliseconds})
 $owner=$null;$pending=$null;$count=0;$last='No result state observed';$lastObservation=$null
 $sent=[Collections.Generic.HashSet[string]]::new()
 while((& $Elapsed) -lt $Deadline){
  & $CheckLimit
  if($ReadCompletion){
   $completion=& $ReadCompletion $owner
   if($completion){& $Record 'result-completed' $completion;return $completion}
  }
  $screen=$null
  try{$screen=& $Read;$last="state=$($screen.ScreenState); phase=$($screen.BattlePhase); status=$($screen.Status); reason=$($screen.Reason)"}
  catch{$last=$_.Exception.GetBaseException().Message}
  $observation=if($screen){"$($screen.Status)/$($screen.ScreenState)/$($screen.InputKey)/$($screen.Reason)"}else{"read-error/$last"}
  if($observation -cne $lastObservation){& $Record 'result-observed' @{screen=$screen;detail=$last};$lastObservation=$observation}
  if($screen -and $screen.Status -eq 'matched'){
   if($null -eq $owner){$owner=$screen}else{Assert-FgoSameResult $screen $owner}
   if($pending){
    if(Test-FgoResultAdvanced $screen $pending.screen){
     & $Record 'result-advanced' @{from=$pending.screen.ScreenState;to=$screen.ScreenState;fromInput=$pending.action.key;toInput=$screen.InputKey;battleId=$screen.BattleId;action=$pending.action.kind}
     if($pending.action.kind -eq 'Next'){return $screen}
     $pending=$null
    }
   }else{
    $action=Get-FgoResultAction $screen
    if($action){
     if($count -ge $MaxActions){throw 'Too many result dialogs; no further input sent'}
     if($sent.Contains($action.key)){throw "Result input returned without a new notification: $($action.key); no retry"}
     # Retain the observed bond animation settling time, then verify again.
     if($action.kind -in @('BondUp','LevelUp')){& $Delay 800}
     $fresh=& $Read;Assert-FgoSameResult $fresh $screen
     $confirmed=Get-FgoResultAction $fresh
     if(-not $confirmed -or $confirmed.key -cne $action.key -or $confirmed.kind -cne $action.kind -or $fresh.DialogWindow -cne $screen.DialogWindow){throw 'Result input changed before tap'}
     if((& $Elapsed) -ge $Deadline){throw 'Result deadline reached before tap'}
     $null=$sent.Add($action.key);$count++
     # The caller verifies process/foreground and the screen once more immediately
     # before transport. A thrown/uncertain transport is never automatically retried.
     & $CheckLimit;& $Tap $action $fresh
     $pending=@{screen=$fresh;action=$action;until=[Math]::Min($Deadline,((& $Elapsed)+$TransitionSeconds))}
    }
   }
  }
  if($pending -and (& $Elapsed) -ge $pending.until){throw "Result transition not confirmed after $($pending.action.key); $last; no retry"}
  & $Delay 75
 }
 throw "Timed out waiting for result input; $last"
}
