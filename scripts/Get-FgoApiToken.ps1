#requires -Version 7.0
# Prints a secret intentionally, only when explicitly invoked by the local user.
$ErrorActionPreference = 'Stop'
$root = Join-Path (Split-Path $PSScriptRoot -Parent) 'artifacts/runtime/20260904-fgo-android16'
$id = '7ff1727df7b64fe5bf50979236450db0'
$state = Get-Content -LiteralPath (Join-Path $root 'state.json') -Raw | ConvertFrom-Json
$device = @($state.devices | Where-Object id -eq $id)
if ($device.Count -ne 1) { throw 'Registered FGO device not found.' }
Add-Type -AssemblyName System.Security.Cryptography.ProtectedData
$bytes = [Security.Cryptography.ProtectedData]::Unprotect(
    [Convert]::FromBase64String($device[0].protectedAgentToken), [Text.Encoding]::UTF8.GetBytes($id),
    [Security.Cryptography.DataProtectionScope]::CurrentUser)
try { [Text.Encoding]::UTF8.GetString($bytes) }
finally { [Array]::Clear($bytes, 0, $bytes.Length) }
