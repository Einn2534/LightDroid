#requires -Version 7
param([string]$ProfileDirectory,[switch]$NoCache,[switch]$Cards)
$ErrorActionPreference='Stop'
if(-not $ProfileDirectory){
 & (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $PSScriptRoot 'Read-FgoBattleAuto.ps1') -NoCache:$NoCache -Cards:$Cards
 exit $LASTEXITCODE
}
$started=[DateTimeOffset]::Now
$members=@()
$pwsh=Join-Path $PSHOME 'pwsh.exe'
foreach($slot in @('left','center','right')){
 $profile=Join-Path $ProfileDirectory ($slot+'-battle-profile.json')
 $label=Get-Content -LiteralPath $profile -Raw|ConvertFrom-Json
 if($label.position -ne $slot){throw 'Battle profile position label mismatch'}
 $raw=& $pwsh -NoProfile -File (Join-Path $PSScriptRoot 'Probe-FgoHostMemory.ps1') -BattleProfile $profile
 if($LASTEXITCODE -ne 0){throw "Battle read failed for $slot"}
 $value=$raw|ConvertFrom-Json
 $members+=@{position=$slot;characterLabel=$value.characterLabel;hp=$value.hp;maxHp=$value.maxHp;npPercent=$value.npPercent;npDisplayPercent=[Math]::Floor($value.npPercent);npRaw=$value.npRaw;capturedAt=$value.capturedAt}
}
@{source='host-memory';status='experimental-candidate-read';captureStartedAt=$started.ToString('o');captureEndedAt=[DateTimeOffset]::Now.ToString('o');members=$members;limitation='Sequential reads, not an atomic snapshot. Names and positions are user supplied. Re-identify after battle changes; process restart invalidates profiles.'}|ConvertTo-Json -Depth 5

