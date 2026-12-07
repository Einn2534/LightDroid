#requires -Version 7
# Called after an equipment reward opens its detail view; never resend its touch.
[CmdletBinding()]
param([Parameter(Mandatory)][uint32]$ExpectedBattleId,
 [Parameter(Mandatory)][ValidatePattern('^0x[0-9A-Fa-f]+$')][string]$Environment,
 [Parameter(Mandatory)][ValidatePattern('^0x[0-9A-Fa-f]+$')][string]$ResultWindow,
 [Parameter(Mandatory)][ValidatePattern('^0x[0-9A-Fa-f]+$')][string]$PayloadAddress,
 [ValidateRange(5,60)][int]$WaitSeconds=20)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;$ctx=$null;$tapCount=0
. (Join-Path $repo 'tools/fgo-memory/FlowRuntime.ps1')
. (Join-Path $repo 'tools/fgo-memory/FlowCommand.ps1')
. (Join-Path $repo 'tools/fgo-memory/ResultFlow.ps1')
function Read-ExpectedResult {
 # A separate read-only process avoids combining the UI and battle assemblies.
 $raw=& (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $PSScriptRoot 'Read-FgoResultScreen.ps1') -Environment $Environment
 $code=$LASTEXITCODE;$r=($raw -join "`n")|ConvertFrom-Json
 if($code -ne 0 -or $r.status -cne 'matched' -or $r.battleId -ne $ExpectedBattleId -or
  $r.environment -cne $Environment -or $r.resultWindow -cne $ResultWindow -or $r.payloadAddress -cne $PayloadAddress -or
  $r.deviceId -cne $ctx.target.deviceId -or $r.guestPid -ne $ctx.target.guestPid){throw 'Equipment detail belongs to another or unavailable result'}
 return $r
}
try{
 $ctx=New-FgoFlowContext -Repo $repo
 $until=[DateTimeOffset]::UtcNow.AddSeconds($WaitSeconds)
 do{
  $r=Read-ExpectedResult
  if($r.screenState -cne 'showEq'){@{status='already-advanced';tapCount=0}|ConvertTo-Json;return}
  $ui=Read-FgoFlowSnapshot $ctx
  $button=Get-FgoEquipmentRewardDetailButton $ui
  if($button){
   $r=Read-ExpectedResult
   if($r.screenState -cne 'showEq'){@{status='already-advanced';tapCount=0}|ConvertTo-Json;return}
   $tapCount=1
   $closed=Invoke-FgoMemoryButton $ctx -Text 'btn_servantdetail_return2' -Type UISprite -RequiredText '概念礼装'
   Save-FgoFlowContext $ctx
   @{status='closed';battleId=$ExpectedBattleId;tapCount=$tapCount;action=$closed}|ConvertTo-Json -Depth 4;return
  }
  Start-Sleep -Milliseconds 300
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Equipment reward did not open a supported detail view'
}catch{@{status='stopped';reason=$_.Exception.GetBaseException().Message;tapCount=$tapCount}|ConvertTo-Json;exit 2}
finally{Close-FgoFlowContext $ctx}
