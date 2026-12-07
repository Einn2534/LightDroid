#requires -Version 7.0
# Compatibility entry point: all future launches use the managed API.
[CmdletBinding()]
param()
& (Join-Path (Split-Path $PSScriptRoot -Parent) 'Start-FgoManaged.ps1')