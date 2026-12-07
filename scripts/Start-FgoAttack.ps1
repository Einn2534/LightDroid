#requires -Version 7
param([string]$Order,[switch]$Preview,[switch]$OpenOnly,[string]$Selection)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'tools/fgo-memory/AttackCommand.ps1')
$keys=@($Order -split ','|ForEach-Object Trim|Where-Object {$_})
if($Selection -and $Order){throw 'Specify Order or Selection, not both'}
if($Selection){$choices=@($Selection -split ','|ForEach-Object Trim);if($choices.Count -ne 3 -or @($choices|Where-Object {$_ -notmatch '^(L|C|R)(ほうぐ|宝具|NP|Buster|Arts|Quick)$'}).Count){throw 'Selection requires three entries such as LNP,LBuster,LBuster'}}
if(-not $OpenOnly -and -not $Selection -and ($keys.Count -ne 3 -or @($keys|Sort-Object -Unique).Count -ne 3 -or @($keys|Where-Object {$_ -notmatch '^(?:[1-5]|np-left|np-center|np-right)$'}).Count)){throw 'Order must contain three distinct keys: 1..5 or np-left/np-center/np-right'}
if($OpenOnly -and ($Order -or $Preview -or $Selection)){throw 'OpenOnly cannot be combined with Order/Selection/Preview'}
$mutex=[Threading.Mutex]::new($false,'Local\LightDroid-FgoSkill');$locked=$false;$taps=0
function Read-Battle {
 $raw=& (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $PSScriptRoot 'Read-FgoBattle.ps1') -Cards
 if($LASTEXITCODE -ne 0){throw 'Could not read a stable battle'};$raw|ConvertFrom-Json
}
function Read-Receipt {
 $raw=& (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $PSScriptRoot 'Read-FgoAttackReceipt.ps1') -Environment $before.environment
 if($LASTEXITCODE -ne 0){throw 'Could not read command receipt'};$raw|ConvertFrom-Json
}
function Screenshot([string]$Name) {
 $path=Join-Path $dir ($Name+'.png');Invoke-WebRequest "http://127.0.0.1:5077/api/devices/$($before.deviceId)/screenshot" -OutFile $path -TimeoutSec 10
 $png=[IO.File]::ReadAllBytes($path);if($png.Length -lt 24 -or [Convert]::ToHexString($png[0..7]) -ne '89504E470D0A1A0A' -or [Convert]::ToHexString($png[16..23]) -ne '00000500000002D0'){throw 'Attack layout requires a 1280x720 PNG'}
}
function Tap([int]$X,[int]$Y,[string]$Name) {
 $body=@{target=@{deviceIds=@($before.deviceId)};action=@{kind='tap';x=$X;y=$Y}}|ConvertTo-Json -Depth 5
 $sent=@(Invoke-RestMethod 'http://127.0.0.1:5077/api/automation' -Method Post -ContentType application/json -Body $body -TimeoutSec 15)
 $sent|ConvertTo-Json -Depth 5|Set-Content (Join-Path $dir ($Name+'.json'))
 if($sent.Count -ne 1 -or $sent[0].outcome -ne 'success'){throw 'Tap failed; no retry'}
}
try{
 try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true};if(-not $locked){throw 'Another FGO operation is running'}
 $before=Read-Battle
 if($Preview){if($Selection){$keys=Resolve-FgoCardSelection $before $choices};$plan=Get-FgoAttackPlan $before $keys;@{status='preview';plan=$plan;environment=$before.environment;turn=$before.turn}|ConvertTo-Json -Depth 5;exit 0}
 $dir=Join-Path $repo ('artifacts/runtime/fgo-attack-actions/'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Force $dir|Out-Null
 $before|ConvertTo-Json -Depth 9|Set-Content (Join-Path $dir 'before.json');Screenshot 'before'
 if($before.battlePhase -eq 'Faze_Tactical'){
  Tap 1129 609 'open-attack';Start-Sleep -Milliseconds 700;$opened=Read-Battle
  if($opened.environment -ne $before.environment -or $opened.guestPid -ne $before.guestPid -or $opened.turn -ne $before.turn){throw 'Battle changed while opening cards'};$before=$opened
 }
 if($before.battlePhase -ne 'Tactical_Command' -or $before.cardsStatus -ne 'matched'){throw 'Card screen did not become ready'}
 if($OpenOnly){@{status='cards-open';cards=$before.cards;selectedCards=$before.selectedCards;evidence=$dir}|ConvertTo-Json -Depth 6;exit 0}
 if($Selection){$keys=Resolve-FgoCardSelection $before $choices}
 $plan=Get-FgoAttackPlan $before $keys;$plan|ConvertTo-Json -Depth 5|Set-Content (Join-Path $dir 'plan.json')
 for($i=0;$i -lt 3;$i++){
  $state=Read-Battle
  if($state.environment -ne $before.environment -or $state.guestPid -ne $before.guestPid -or $state.turn -ne $before.turn -or $state.cardsStatus -ne 'matched'){throw 'Battle or hand changed before selection'}
  $expected=@();if($i -gt 0){$expected=@($keys[0..($i-1)])}
  if(-not (Test-FgoCardPrefix @($state.selectedCards) $expected)){throw 'Unexpected selected card order'}
  foreach($entry in $plan){$current=@($state.cards|Where-Object key -eq $entry.key)
   if($current.Count -ne 1 -or $current[0].ownerUniqueId -ne $entry.ownerUniqueId -or $current[0].servantId -ne $entry.servantId -or $current[0].treasureDeviceId -ne $entry.treasureDeviceId -or $current[0].type -ne $entry.type){throw 'Planned card identity changed'}
  }
  $card=@($state.cards|Where-Object key -eq $keys[$i])[0];if(-not $card.canSelect -or $card.selected){throw 'Planned card is no longer selectable'}
  Tap $plan[$i].x $plan[$i].y ('card-'+($i+1));$taps++;$deadline=[DateTimeOffset]::Now.AddSeconds(10);$matched=$false
  do{
   $receipt=Read-Receipt
   if($receipt.environment -ne $before.environment -or $receipt.guestPid -ne $before.guestPid -or $receipt.turn -ne $before.turn){throw 'Battle changed before selection receipt'}
   $actual=@($receipt.selectedCards);$expected=@($keys[0..$i])
   if(Test-FgoCardPrefix $actual $expected){$matched=$true;break}
   if($actual.Count -gt $i){throw 'Selected card differs from requested order'}
   Start-Sleep -Milliseconds 300
  }while([DateTimeOffset]::Now -lt $deadline)
  if(-not $matched){throw 'Selection not confirmed; target or confirmation dialog may be pending'}
  $receipt|ConvertTo-Json -Depth 5|Set-Content (Join-Path $dir ('receipt-'+($i+1)+'.json'))
 }
 Screenshot 'submitted'
 @{status='attack-submitted';order=$keys;selectedCards=$receipt.selectedCards;environment=$before.environment;turn=$before.turn;evidence=$dir;meaning='All three requested selections confirmed in game memory; battle outcome is not yet known.'}|ConvertTo-Json -Depth 5
}catch{
 if($dir){try{Screenshot 'stopped'}catch{}}
 @{status='unconfirmed';reason=$_.Exception.Message;cardTapsSent=$taps;evidence=$dir}|ConvertTo-Json;exit 2
}finally{if($locked){$mutex.ReleaseMutex()};$mutex.Dispose()}
