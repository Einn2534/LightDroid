#requires -Version 7
[CmdletBinding()]
param([ValidateRange(5,600)][int]$TimeoutSeconds=120,[switch]$SkipMemoryScan,[switch]$Challenge)
if($SkipMemoryScan){Write-Warning '-SkipMemoryScan is deprecated. Live memory validation is always required.'}
$stage=if($Challenge){'QuestList'}else{'Lobby'}
& (Join-Path $PSScriptRoot 'Start-FgoMemoryFlow.ps1') -StopAt $stage -TimeoutSeconds ([Math]::Max(30,$TimeoutSeconds)) -SkipLaunch -SkipPodCheck
