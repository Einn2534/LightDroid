@echo off
setlocal
set "PWSH_PATH=C:\Users\einn\.cache\codex-runtimes\codex-primary-runtime\dependencies\native\powershell\pwsh.exe"
if not exist "%PWSH_PATH%" set "PWSH_PATH=pwsh.exe"
"%PWSH_PATH%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Start-FgoCoronationFullFlow.ps1" -Preset berserker7 -TimeoutSeconds 1800 %*
pause
