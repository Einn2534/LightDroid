#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    $Remaining
)

$scriptPath = Join-Path $PSScriptRoot 'Open-FgoCoronation.ps1'
if ($Remaining -and $Remaining.Count -gt 0) {
    & $scriptPath @Remaining
} else {
    & $scriptPath
}
