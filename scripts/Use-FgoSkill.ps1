#requires -Version 7
param([Parameter(Mandatory)][ValidateSet('left','center','right','master')][string]$Position,
 [Parameter(Mandatory)][ValidateRange(1,3)][int]$Skill,[int]$ExpectedSkillId=0,[switch]$Preview,[switch]$MasterMenuOpen,
 [ValidateSet('left','center','right')][string]$Target)
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'tools/fgo-memory/SkillCommand.ps1')
$mutex=[Threading.Mutex]::new($false,'Local\LightDroid-FgoSkill');$locked=$false;$skillTapSent=$false;$targetTapSent=$false
function Read-Battle {
 $raw=& (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $PSScriptRoot 'Read-FgoBattle.ps1')
 if($LASTEXITCODE -ne 0){throw 'Could not obtain a stable battle state'}
 $raw|ConvertFrom-Json
}
function Read-Target {
 $raw=& (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $PSScriptRoot 'Read-FgoSkillTarget.ps1') -Environment $command.environment
 if($LASTEXITCODE -ne 0){throw 'Could not obtain a stable target dialog state'};$raw|ConvertFrom-Json
}
try {
 try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true};if(-not $locked){throw 'Another skill operation is running'}
 $before=Read-Battle
 $command=Get-FgoSkillCommand $before $Position $Skill $ExpectedSkillId $Target
 if($Preview){@{status='preview';command=$command}|ConvertTo-Json -Depth 5;exit 0}
 $dir=Join-Path $repo ('artifacts/runtime/fgo-skill-actions/'+[guid]::NewGuid().ToString('N'))
 New-Item -ItemType Directory -Force $dir|Out-Null
 $before|ConvertTo-Json -Depth 8|Set-Content (Join-Path $dir 'before.json')
 $screen=Join-Path $dir 'before.png'
 Invoke-WebRequest "http://127.0.0.1:5077/api/devices/$($before.deviceId)/screenshot" -OutFile $screen -TimeoutSec 10
 $png=[IO.File]::ReadAllBytes($screen)
 if($png.Length -lt 24 -or [Convert]::ToHexString($png[0..7]) -ne '89504E470D0A1A0A' -or [Convert]::ToHexString($png[16..23]) -ne '00000500000002D0'){throw 'Skill layout requires a 1280x720 PNG screenshot'}
 if($Target){$initialTarget=Read-Target;if($initialTarget.windowState -eq 3){throw 'A target dialog is already open; no second skill tap sent'}}
 if($Position -eq 'master' -and -not $MasterMenuOpen){
  $openBody=@{target=@{deviceIds=@($before.deviceId)};action=@{kind='tap';x=1187;y=319}}|ConvertTo-Json -Depth 5
  $opened=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $openBody -TimeoutSec 15)
  $opened|ConvertTo-Json -Depth 5|Set-Content (Join-Path $dir 'open-menu.json')
  if($opened.Count -ne 1 -or $opened[0].outcome -ne 'success'){throw 'Could not open master menu'}
  Start-Sleep -Milliseconds 400
  $check=Read-Battle
  if($check.environment -ne $before.environment -or $check.guestPid -ne $before.guestPid -or $check.turn -ne $before.turn){throw 'Battle changed while opening master menu'}
  $null=Get-FgoSkillCommand $check $Position $Skill $command.skillId
 }
 # Send one skill tap. Only an explicitly requested, verified ally target gets a follow-up tap.
 $body=@{target=@{deviceIds=@($before.deviceId)};action=@{kind='tap';x=$command.x;y=$command.y}}|ConvertTo-Json -Depth 5
 $skillTapSent=$true
 $sent=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec 15)
 $sent|ConvertTo-Json -Depth 5|Set-Content (Join-Path $dir 'tap.json')
 if($sent.Count -ne 1 -or $sent[0].outcome -ne 'success'){throw 'Skill tap failed; no automatic retry'}
 $targetPlan=$null;$targetReceipt=$null
 if($Target){
  $targetDeadline=[DateTimeOffset]::Now.AddSeconds(15)
  do{
   $dialog=Read-Target
   if($dialog.environment -ne $command.environment -or $dialog.dataAddress -ne $command.dataAddress -or $dialog.guestPid -ne $command.guestPid -or $dialog.turn -ne $command.turn -or $dialog.wave -ne $command.wave){throw 'Battle changed while awaiting target selection'}
   if($dialog.status -eq 'matched'){$targetPlan=Get-FgoSkillTargetCommand $dialog $command;break}
   if($dialog.cooldown -gt 0){throw 'Skill used without the requested target dialog'}
   Start-Sleep -Milliseconds 200
  }while([DateTimeOffset]::Now -lt $targetDeadline)
  if(-not $targetPlan){throw 'Single-ally target selection was not observed'}
  $dialog|ConvertTo-Json -Depth 6|Set-Content (Join-Path $dir 'target-before.json')
  $targetPlan|ConvertTo-Json -Depth 5|Set-Content (Join-Path $dir 'target-plan.json')
  Invoke-WebRequest "http://127.0.0.1:5077/api/devices/$($before.deviceId)/screenshot" -OutFile (Join-Path $dir 'target-before.png') -TimeoutSec 10
  $fresh=Read-Target;$freshPlan=Get-FgoSkillTargetCommand $fresh $command
  foreach($key in @('useObjectAddress','windowAddress','dialogIndex','targetUniqueId')){if($freshPlan.$key -ne $targetPlan.$key){throw 'Target dialog changed before target tap'}}
  $targetBody=@{target=@{deviceIds=@($before.deviceId)};action=@{kind='tap';x=$targetPlan.x;y=$targetPlan.y}}|ConvertTo-Json -Depth 5
  $targetTapSent=$true
  $targetSent=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $targetBody -TimeoutSec 15)
  $targetSent|ConvertTo-Json -Depth 5|Set-Content (Join-Path $dir 'target-tap.json')
  if($targetSent.Count -ne 1 -or $targetSent[0].outcome -ne 'success'){throw 'Target tap failed; no retry'}
  $receiptDeadline=[DateTimeOffset]::Now.AddSeconds(25)
  do{
   $receipt=Read-Target
   if(Test-FgoSkillTargetReceipt $receipt $targetPlan){$targetReceipt=$receipt;break}
   if($receipt.executionMatchesPending -and @($receipt.executedTargetIds|Where-Object {$_ -ge 0 -and $_ -ne $targetPlan.targetUniqueId}).Count){throw 'The game recorded a different target'}
   Start-Sleep -Milliseconds 200
  }while([DateTimeOffset]::Now -lt $receiptDeadline)
  if(-not $targetReceipt){throw 'Requested target selection was not confirmed; no retry'}
  $targetReceipt|ConvertTo-Json -Depth 5|Set-Content (Join-Path $dir 'target-receipt.json')
 }
 $deadline=[DateTimeOffset]::Now.AddSeconds(25);$reason='Cooldown change not observed; confirmation or target selection may be pending'
 do {
  try {
   $after=Read-Battle
   if($after.environment -ne $before.environment -or $after.guestPid -ne $before.guestPid -or $after.turn -ne $before.turn){$reason='Battle changed after tap';break}
   $actor=@(if($Position -eq 'master'){@([pscustomobject]@{skills=$after.masterSkills;npPercent=$null;hp=$null})}else{@($after.members|Where-Object { $_.position -eq $Position -and $_.uniqueId -eq $command.uniqueId -and $_.servantId -eq $command.servantId })})
   if($actor.Count -eq 1){$state=@($actor[0].skills|Where-Object { $_.number -eq $Skill })
    if($state.Count -eq 1 -and (Test-FgoSkillUseSuccess $state[0] $command)){
     $after|ConvertTo-Json -Depth 8|Set-Content (Join-Path $dir 'after.json')
     $targetAfter=$null;if($Target){$targetAfter=@($after.members|Where-Object {$_.uniqueId -eq $command.targetUniqueId -and $_.servantId -eq $command.targetServantId})|Select-Object -First 1}
     @{status='used';position=$Position;skill=$Skill;skillId=$command.skillId;resultSkillId=$state[0].skillId;cooldown=$state[0].cooldown;npPercent=$actor[0].npPercent;hp=$actor[0].hp;target=$Target;targetUniqueId=$command.targetUniqueId;targetConfirmed=($null -ne $targetReceipt);targetNpPercent=$targetAfter.npPercent;targetHp=$targetAfter.hp;evidence=$dir}|ConvertTo-Json;exit 0
    }
   }
  }catch{$reason=$_.Exception.Message}
  Start-Sleep -Milliseconds 500
 }while([DateTimeOffset]::Now -lt $deadline)
 Invoke-WebRequest "http://127.0.0.1:5077/api/devices/$($before.deviceId)/screenshot" -OutFile (Join-Path $dir 'pending.png') -TimeoutSec 10
 @{status='unconfirmed';reason=$reason;tapSent=$true;evidence=$dir}|ConvertTo-Json;exit 2
}catch{
 if($dir){try{Invoke-WebRequest "http://127.0.0.1:5077/api/devices/$($before.deviceId)/screenshot" -OutFile (Join-Path $dir 'pending.png') -TimeoutSec 10}catch{}}
 @{status='unconfirmed';reason=$_.Exception.Message;tapSent=$skillTapSent;targetTapSent=$targetTapSent;evidence=$dir}|ConvertTo-Json;exit 2
}finally{if($locked){$mutex.ReleaseMutex()};$mutex.Dispose()}


