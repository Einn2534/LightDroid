[CmdletBinding()]
param(
    [string]$OutputPath = (Join-Path (Get-Location) 'artifacts\host\host-capability.json')
)

$ErrorActionPreference = 'Stop'
$os = Get-CimInstance Win32_OperatingSystem
$computer = Get-CimInstance Win32_ComputerSystem
$processor = Get-CimInstance Win32_Processor | Select-Object -First 1
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
$sdkRoot = Join-Path $env:LOCALAPPDATA 'LightDroid\android-sdk'
$emulatorPath = Join-Path $sdkRoot 'emulator\emulator.exe'
$acceleration = $null
$accelerationExitCode = $null
if (Test-Path -LiteralPath $emulatorPath) {
    $acceleration = (& $emulatorPath -accel-check 2>&1 | Out-String).Trim()
    $accelerationExitCode = $LASTEXITCODE
}

$report = [ordered]@{
    generatedAt = [DateTimeOffset]::UtcNow.ToString('o')
    evidenceClass = 'read-only observation of this Windows host'
    os = [ordered]@{
        caption = $os.Caption
        version = $os.Version
        architecture = $os.OSArchitecture
    }
    hardware = [ordered]@{
        manufacturer = $computer.Manufacturer
        model = $computer.Model
        totalPhysicalMemoryBytes = [uint64]$computer.TotalPhysicalMemory
        totalPhysicalMemoryGiB = [math]::Round($computer.TotalPhysicalMemory / 1GB, 2)
        freePhysicalMemoryGiB = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
        processor = $processor.Name
        virtualizationFirmwareEnabled = [bool]$processor.VirtualizationFirmwareEnabled
        vmMonitorModeExtensions = [bool]$processor.VMMonitorModeExtensions
        secondLevelAddressTranslation = [bool]$processor.SecondLevelAddressTranslationExtensions
        hypervisorPresent = [bool]$computer.HypervisorPresent
    }
    privileges = [ordered]@{
        isAdministrator = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    android = [ordered]@{
        sdkRoot = $sdkRoot
        adbExists = Test-Path -LiteralPath (Join-Path $sdkRoot 'platform-tools\adb.exe')
        emulatorExists = Test-Path -LiteralPath $emulatorPath
        avdManagerExists = Test-Path -LiteralPath (Join-Path $sdkRoot 'cmdline-tools\latest\bin\avdmanager.bat')
        accelerationCheck = $acceleration
        accelerationExitCode = $accelerationExitCode
    }
}

$resolvedOutput = [IO.Path]::GetFullPath($OutputPath)
New-Item -ItemType Directory -Force -Path ([IO.Path]::GetDirectoryName($resolvedOutput)) | Out-Null
$report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $resolvedOutput -Encoding UTF8
$report | ConvertTo-Json -Depth 8
Write-Output "Report: $resolvedOutput"
