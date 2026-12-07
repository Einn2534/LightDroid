#requires -Version 7
$ErrorActionPreference='Stop'
$path=Join-Path (Split-Path $PSScriptRoot -Parent) 'artifacts/runtime/fgo-friend-summon/state.json'
if(-not (Test-Path -LiteralPath $path)){@{status='not-started'}|ConvertTo-Json;return}
$state=Get-Content -LiteralPath $path -Raw|ConvertFrom-Json
$p=Get-Process -Id $state.workerPid -ErrorAction SilentlyContinue
$alive=$p -and $p.StartTime.ToUniversalTime() -eq ([DateTimeOffset]$state.workerStartedAt).UtcDateTime
if(-not $alive -and $state.status -cin @('starting','running')){$state.status='interrupted'}
$state|Add-Member -NotePropertyName workerAlive -NotePropertyValue ([bool]$alive) -Force
$state|ConvertTo-Json -Depth 8
