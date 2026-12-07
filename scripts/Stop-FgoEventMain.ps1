#requires -Version 7
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
$root=Join-Path $repo 'artifacts/runtime/fgo-event-main';New-Item -ItemType Directory -Path $root -Force|Out-Null
[DateTimeOffset]::UtcNow.ToString('o')|Set-Content -LiteralPath (Join-Path $root 'stop-requested') -Encoding utf8
Write-Host 'イベント攻略の停止を要求しました。次の入力前に停止します。'
