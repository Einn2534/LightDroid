#requires -Version 7
[CmdletBinding()]
param([ValidateRange(30,1800)][int]$TimeoutSeconds=600,[switch]$ForceRestartApp,[switch]$KeepAlive)
& (Join-Path $PSScriptRoot 'Start-FgoMemoryFlow.ps1') -StopAt Login -TimeoutSeconds $TimeoutSeconds -ForceRestart:$ForceRestartApp -SkipPodCheck
