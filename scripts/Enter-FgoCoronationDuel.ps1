#requires -Version 7
[CmdletBinding()]
param()
& (Join-Path $PSScriptRoot 'Start-FgoMemoryFlow.ps1') -StopAt QuestList -SkipLaunch -SkipPodCheck
