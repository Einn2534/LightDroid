#requires -Version 7
$ErrorActionPreference='Stop'
$root=Join-Path (Split-Path $PSScriptRoot -Parent) 'artifacts/runtime/fgo-friend-summon'
New-Item -ItemType Directory -Path $root -Force|Out-Null
[DateTimeOffset]::UtcNow.ToString('o')|Set-Content -LiteralPath (Join-Path $root 'stop-requested') -Encoding utf8
Write-Host 'フレポ召喚の停止を要求しました。次の入力前に停止します。'
