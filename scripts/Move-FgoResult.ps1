#requires -Version 7
param([Parameter(Mandatory)][ValidateSet('Touch','Next','BondUp','LevelUp')][string]$Action,
 [Parameter(Mandatory)][string]$Environment,[string]$ExpectedScreen,[uint32]$ExpectedBattleId=0,
 [ValidateRange(1,300)][int]$WaitSeconds=90,[switch]$Preview)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'tools/fgo-memory/ResultFlow.ps1')
$mutex=[Threading.Mutex]::new($false,'Local\LightDroid-FgoSkill');$locked=$false;$tapSent=$false;$dir=$null
function Read-Screen {
 $raw=& (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $PSScriptRoot 'Read-FgoResultScreen.ps1') -Environment $Environment
 if($LASTEXITCODE -ne 0){throw 'Result screen could not be verified'};return ($raw|ConvertFrom-Json)
}
function Same-Result($a,$b){
 foreach($key in @('environment','dataAddress','deviceId','guestPid','resultWindow','payloadAddress','battleId')){if($a.$key -ne $b.$key){return $false}};return $true
}
function Ready($s){$plan=Get-FgoResultAction $s;return $null -ne $plan -and $plan.kind -ceq $Action}
function Screenshot($s,[string]$Name){
 $path=Join-Path $dir ($Name+'.png');Invoke-WebRequest "http://127.0.0.1:5077/api/devices/$($s.deviceId)/screenshot" -OutFile $path -TimeoutSec 10
 $png=[IO.File]::ReadAllBytes($path);if($png.Length -lt 24 -or [Convert]::ToHexString($png[0..7]) -ne '89504E470D0A1A0A' -or [Convert]::ToHexString($png[16..23]) -ne '00000500000002D0'){throw 'Result navigation requires 1280x720 PNG'}
}
try{
 try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true};if(-not $locked){throw 'Another FGO operation is running'}
 $deadline=[DateTimeOffset]::Now.AddSeconds($WaitSeconds);$before=$null
 do{
  $s=Read-Screen
  if($ExpectedBattleId -and $s.status -eq 'matched' -and $s.battleId -ne $ExpectedBattleId){throw 'Result battle changed'}
  if($s.battlePhase -in @('Faze_Tactical','Tactical_Command')){throw 'Battle is still awaiting combat input'}
  if(Ready $s){if($ExpectedScreen -and $s.screenState -ne $ExpectedScreen){throw 'Result is on a different input screen'};$before=$s;break}
  if($s.awaitingTouch -or $s.nextAvailable -or $s.bondUpAvailable -or $s.levelUpAvailable){throw 'A different result action is required'}
  Start-Sleep -Milliseconds 350
 }while([DateTimeOffset]::Now -lt $deadline)
 if(-not $before){throw 'Requested result input did not become ready'}
 $plan=Get-FgoResultAction $before;$x=$plan.x;$y=$plan.y
 if($Preview){@{status='preview';action=$Action;x=$x;y=$y;screen=$before}|ConvertTo-Json -Depth 5;exit 0}
 $dir=Join-Path $repo ('artifacts/runtime/fgo-result-actions/'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Force $dir|Out-Null
 $before|ConvertTo-Json -Depth 5|Set-Content -Encoding utf8 (Join-Path $dir 'before.json');Screenshot $before 'before'
 $fresh=Read-Screen;if(-not(Same-Result $fresh $before) -or $fresh.inputKey -cne $before.inputKey -or $fresh.dialogWindow -cne $before.dialogWindow -or -not(Ready $fresh)){throw 'Result changed before tap'}
 $body=@{target=@{deviceIds=@($before.deviceId)};action=@{kind='tap';x=$x;y=$y}}|ConvertTo-Json -Depth 5
 $tapSent=$true;$sent=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec 15)
 $sent|ConvertTo-Json -Depth 5|Set-Content -Encoding utf8 (Join-Path $dir 'tap.json')
 if($sent.Count -ne 1 -or $sent[0].outcome -ne 'success'){throw 'Result tap failed; no retry'}
 $deadline=[DateTimeOffset]::Now.AddSeconds(30)
 do{
  $after=Read-Screen;if(-not(Same-Result $after $before)){throw 'Result identity changed before receipt'}
  if(Test-FgoResultAdvanced $after $before){
   $after|ConvertTo-Json -Depth 5|Set-Content -Encoding utf8 (Join-Path $dir 'after.json');Screenshot $after 'after'
   @{status='advanced';action=$Action;from=$before.screenState;to=$after.screenState;environment=$Environment;battleId=$before.battleId;evidence=$dir}|ConvertTo-Json;exit 0
  }
  Start-Sleep -Milliseconds 300
 }while([DateTimeOffset]::Now -lt $deadline)
 throw 'Result transition not confirmed; no retry'
}catch{@{status='unconfirmed';action=$Action;reason=$_.Exception.Message;tapSent=$tapSent;evidence=$dir}|ConvertTo-Json;exit 2}
finally{if($locked){$mutex.ReleaseMutex()};$mutex.Dispose()}
