[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [switch]$AcceptAndroidSdkLicense,
    [string]$SdkRoot = (Join-Path $env:LOCALAPPDATA 'LightDroid\android-sdk'),
    [string]$PlatformToolsArchive = ''
)

$ErrorActionPreference = 'Stop'
if (-not $AcceptAndroidSdkLicense) {
    throw 'This installer only proceeds after the user explicitly supplies -AcceptAndroidSdkLicense.'
}

$downloadUrl = 'https://dl.google.com/android/repository/commandlinetools-win-15859902_latest.zip'
$expectedSha256 = '90ae805d20434428bffcb699c290860f19bb5f66a67e6b330067e3de801fb04a'
$packages = @(
    'emulator',
    'platforms;android-35',
    'build-tools;35.0.1',
    'system-images;android-35;google_apis_playstore;x86_64'
)
if ([string]::IsNullOrWhiteSpace($PlatformToolsArchive)) {
    $packages = @('platform-tools') + $packages
}

$resolvedSdkRoot = [IO.Path]::GetFullPath($SdkRoot)
$latestRoot = Join-Path $resolvedSdkRoot 'cmdline-tools\latest'
$sdkManager = Join-Path $latestRoot 'bin\sdkmanager.bat'
$sdkManagerClassPath = Join-Path $latestRoot 'lib\sdkmanager-classpath.jar'
$temporaryRoot = Join-Path ([IO.Path]::GetTempPath()) ("LightDroid-Sdk-" + [Guid]::NewGuid().ToString('N'))
$archivePath = Join-Path $temporaryRoot 'commandline-tools.zip'
$extractRoot = Join-Path $temporaryRoot 'extract'
$platformExtractRoot = Join-Path $temporaryRoot 'platform-extract'
$resolvedPlatformToolsArchive = if ([string]::IsNullOrWhiteSpace($PlatformToolsArchive)) {
    $null
} else {
    [IO.Path]::GetFullPath($PlatformToolsArchive)
}

$javaCommand = Get-Command java.exe -ErrorAction SilentlyContinue
if (-not $javaCommand) {
    throw 'Java 17 or later is required by the Android command-line tools, but java.exe was not found.'
}
$savedErrorActionPreference = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
try {
    $javaVersionOutput = @(& $javaCommand.Source -version 2>&1 | ForEach-Object { [string]$_ }) -join "`n"
}
finally {
    $ErrorActionPreference = $savedErrorActionPreference
}
$javaVersionMatch = [regex]::Match($javaVersionOutput, 'version\s+"(?<major>\d+)')
if (-not $javaVersionMatch.Success -or [int]$javaVersionMatch.Groups['major'].Value -lt 17) {
    throw "Java 17 or later is required by the Android command-line tools. Observed: $javaVersionOutput"
}
$javaMajorVersion = [int]$javaVersionMatch.Groups['major'].Value

function ConvertTo-ProcessArgument {
    param([Parameter(Mandatory = $true)][string]$Value)
    if ($Value.Length -gt 0 -and $Value -notmatch '[\s"]') {
        return $Value
    }
    return '"' + ($Value -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"'
}

function Invoke-SdkManager {
    param(
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [string]$StandardInput = ''
    )

    if (-not (Test-Path -LiteralPath $sdkManagerClassPath -PathType Leaf)) {
        throw "SDK Manager classpath was not found: $sdkManagerClassPath"
    }
    $javaArguments = @(
        "-Dcom.android.sdklib.toolsdir=$latestRoot",
        '-classpath',
        $sdkManagerClassPath,
        'com.android.sdklib.tool.sdkmanager.SdkManagerCli'
    ) + $Arguments
    $startInfo = New-Object Diagnostics.ProcessStartInfo
    $startInfo.FileName = $javaCommand.Source
    $startInfo.Arguments = (($javaArguments | ForEach-Object { ConvertTo-ProcessArgument ([string]$_) }) -join ' ')
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.RedirectStandardInput = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.EnvironmentVariables['ANDROID_SDK_ROOT'] = $resolvedSdkRoot
    $startInfo.EnvironmentVariables['ANDROID_HOME'] = $resolvedSdkRoot

    $process = New-Object Diagnostics.Process
    $process.StartInfo = $startInfo
    try {
        if (-not $process.Start()) { throw 'Failed to start the official SDK Manager.' }
        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        if ($StandardInput.Length -gt 0) {
            $process.StandardInput.Write($StandardInput)
        }
        $process.StandardInput.Close()
        $process.WaitForExit()
        $stdout = $stdoutTask.GetAwaiter().GetResult()
        $stderr = $stderrTask.GetAwaiter().GetResult()
        if ($stdout) { Write-Output $stdout }
        if ($stderr) { Write-Warning $stderr }
        return [pscustomobject]@{ ExitCode = $process.ExitCode; StandardOutput = $stdout; StandardError = $stderr }
    }
    finally {
        $process.Dispose()
    }
}

try {
    if (-not (Test-Path -LiteralPath $sdkManager)) {
        if (Test-Path -LiteralPath $latestRoot) {
            throw "Refusing to overwrite partial or unknown command-line tools at $latestRoot"
        }
        New-Item -ItemType Directory -Force -Path $temporaryRoot,$extractRoot | Out-Null
        Invoke-WebRequest -Uri $downloadUrl -OutFile $archivePath -UseBasicParsing
        $actualHash = (Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actualHash -ne $expectedSha256) {
            throw "Command-line tools checksum mismatch. Expected $expectedSha256, got $actualHash."
        }
        Expand-Archive -LiteralPath $archivePath -DestinationPath $extractRoot
        $sourceRoot = Join-Path $extractRoot 'cmdline-tools'
        if (-not (Test-Path -LiteralPath (Join-Path $sourceRoot 'bin\sdkmanager.bat'))) {
            throw 'Downloaded archive did not contain the expected sdkmanager.bat.'
        }
        New-Item -ItemType Directory -Force -Path ([IO.Path]::GetDirectoryName($latestRoot)) | Out-Null
        Move-Item -LiteralPath $sourceRoot -Destination $latestRoot
    }

    if ($resolvedPlatformToolsArchive) {
        if (-not (Test-Path -LiteralPath $resolvedPlatformToolsArchive -PathType Leaf)) {
            throw "Platform-Tools archive was not found: $resolvedPlatformToolsArchive"
        }

        $platformToolsRoot = Join-Path $resolvedSdkRoot 'platform-tools'
        $adbPath = Join-Path $platformToolsRoot 'adb.exe'
        if (-not (Test-Path -LiteralPath $adbPath -PathType Leaf)) {
            if (Test-Path -LiteralPath $platformToolsRoot) {
                throw "Refusing to overwrite partial or unknown Platform-Tools at $platformToolsRoot"
            }

            New-Item -ItemType Directory -Force -Path $platformExtractRoot | Out-Null
            Expand-Archive -LiteralPath $resolvedPlatformToolsArchive -DestinationPath $platformExtractRoot
            $platformSourceRoot = Join-Path $platformExtractRoot 'platform-tools'
            if (-not (Test-Path -LiteralPath (Join-Path $platformSourceRoot 'adb.exe') -PathType Leaf) -or
                -not (Test-Path -LiteralPath (Join-Path $platformSourceRoot 'source.properties') -PathType Leaf)) {
                throw 'Provided Platform-Tools archive does not contain the expected files.'
            }

            New-Item -ItemType Directory -Force -Path $resolvedSdkRoot | Out-Null
            Move-Item -LiteralPath $platformSourceRoot -Destination $platformToolsRoot
        }
    }

    $env:ANDROID_SDK_ROOT = $resolvedSdkRoot
    $env:ANDROID_HOME = $resolvedSdkRoot
    # Invoke the official Java entry point directly. This avoids two launcher-only
    # issues: Windows PowerShell can drop piped stdin to a .bat file, and current
    # launcher batches misparse single-component versions such as Java "26".
    # The actual Java major was independently checked above before this call.
    $licenseInput = ((1..40 | ForEach-Object { 'y' }) -join [Environment]::NewLine) + [Environment]::NewLine
    $licenseResult = Invoke-SdkManager -Arguments @("--sdk_root=$resolvedSdkRoot", '--licenses') -StandardInput $licenseInput
    if ($licenseResult.ExitCode -ne 0) { throw "sdkmanager --licenses failed with exit code $($licenseResult.ExitCode)." }
    $packageResult = Invoke-SdkManager -Arguments (@("--sdk_root=$resolvedSdkRoot") + $packages)
    if ($packageResult.ExitCode -ne 0) { throw "sdkmanager package install failed with exit code $($packageResult.ExitCode)." }

    $emulator = Join-Path $resolvedSdkRoot 'emulator\emulator.exe'
    $requiredInstalledFiles = @(
        (Join-Path $resolvedSdkRoot 'platform-tools\adb.exe'),
        $emulator,
        (Join-Path $resolvedSdkRoot 'platforms\android-35\android.jar'),
        (Join-Path $resolvedSdkRoot 'build-tools\35.0.1\aapt2.exe'),
        (Join-Path $resolvedSdkRoot 'system-images\android-35\google_apis_playstore\x86_64\system.img')
    )
    $missingInstalledFiles = @($requiredInstalledFiles | Where-Object { -not (Test-Path -LiteralPath $_ -PathType Leaf) })
    if ($missingInstalledFiles.Count -gt 0) {
        throw "SDK package installation did not produce all required files: $($missingInstalledFiles -join ', ')"
    }
    $receipt = [ordered]@{
        installedAt = [DateTimeOffset]::UtcNow.ToString('o')
        sdkRoot = $resolvedSdkRoot
        commandLineToolsUrl = $downloadUrl
        commandLineToolsSha256 = $expectedSha256
        platformToolsArchive = $resolvedPlatformToolsArchive
        platformToolsArchiveSha256 = $(if ($resolvedPlatformToolsArchive) {
            (Get-FileHash -LiteralPath $resolvedPlatformToolsArchive -Algorithm SHA256).Hash.ToLowerInvariant()
        } else { $null })
        javaExecutable = $javaCommand.Source
        javaMajorVersion = $javaMajorVersion
        packages = $packages
        accelerationCheck = (& $emulator -accel-check 2>&1 | Out-String).Trim()
    }
    $receiptPath = Join-Path $resolvedSdkRoot 'lightdroid-install-receipt.json'
    $receipt | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $receiptPath -Encoding UTF8
    $receipt | ConvertTo-Json -Depth 5
    Write-Output "Receipt: $receiptPath"
}
finally {
    $resolvedTemporaryRoot = [IO.Path]::GetFullPath($temporaryRoot)
    $systemTemporaryRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar)
    if ($resolvedTemporaryRoot.StartsWith($systemTemporaryRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -and
        (Split-Path -Leaf $resolvedTemporaryRoot).StartsWith('LightDroid-Sdk-', [StringComparison]::Ordinal)) {
        if (Test-Path -LiteralPath $resolvedTemporaryRoot) {
            Remove-Item -LiteralPath $resolvedTemporaryRoot -Recurse -Force
        }
    }
}
