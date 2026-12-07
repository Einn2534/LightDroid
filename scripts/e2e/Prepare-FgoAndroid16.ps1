[CmdletBinding()]
param([Parameter(Mandatory)][switch]$AcceptAndroidSdkLicense,[switch]$ResumeProvision)
$ErrorActionPreference = 'Stop'
if (-not $AcceptAndroidSdkLicense) { throw 'Explicit Android SDK license acceptance is required.' }
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$root = Join-Path $repo 'artifacts/runtime/20260904-fgo-android16'
if (Test-Path -LiteralPath $root) {
    if (-not $ResumeProvision -or (Test-Path -LiteralPath (Join-Path $root 'provision.json')) -or @(Get-ChildItem -LiteralPath (Join-Path $root 'instances') -Force).Count -ne 0 -or @(Get-ChildItem -LiteralPath (Join-Path $root 'avds') -Force).Count -ne 0) { throw "Refusing to overwrite an existing test environment: $root" }
}
$sdk = Join-Path $env:LOCALAPPDATA 'LightDroid/android-sdk'
$latest = Join-Path $sdk 'cmdline-tools/latest'
$java = (Get-Command java.exe -ErrorAction Stop).Source
$imagePackage = 'system-images;android-36;google_apis_playstore;x86_64'
$imagePath = Join-Path $sdk 'system-images/android-36/google_apis_playstore/x86_64'
if ((Get-PSDrive -Name C).Free -lt 12GB) { throw 'At least 12 GiB of free disk is required for this isolated comparison.' }
New-Item -ItemType Directory -Force -Path $root,(Join-Path $root 'avds'),(Join-Path $root 'logs') | Out-Null

function Invoke-OfficialJava([string]$Name,[string]$ClassPath,[string]$MainClass,[string[]]$ToolArguments,[string]$InputText,[int]$TimeoutSeconds) {
    $info = [Diagnostics.ProcessStartInfo]::new($java)
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardInput = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    foreach ($arg in (@("-Dcom.android.sdklib.toolsdir=$latest","-Dcom.android.sdkmanager.toolsdir=$latest",'-classpath',$ClassPath,$MainClass) + $ToolArguments)) { $info.ArgumentList.Add($arg) }
    $info.Environment['ANDROID_SDK_ROOT'] = $sdk
    $info.Environment['ANDROID_HOME'] = $sdk
    $info.Environment['ANDROID_AVD_HOME'] = Join-Path $root 'avds'
    $process = [Diagnostics.Process]::Start($info)
    $stdout = $process.StandardOutput.ReadToEndAsync()
    $stderr = $process.StandardError.ReadToEndAsync()
    $process.StandardInput.Write($InputText)
    $process.StandardInput.Close()
    $timedOut = -not $process.WaitForExit($TimeoutSeconds * 1000)
    if ($timedOut) { $process.Kill($true); $process.WaitForExit(5000) | Out-Null }
    $stdoutText = if ($stdout.Wait(3000)) { $stdout.Result } else { '' }
    $stderrText = if ($stderr.Wait(3000)) { $stderr.Result } else { '' }
    [IO.File]::WriteAllText((Join-Path $root "logs/$Name.stdout.log"), $stdoutText)
    [IO.File]::WriteAllText((Join-Path $root "logs/$Name.stderr.log"), $stderrText)
    $code = $process.ExitCode
    $process.Dispose()
    if ($timedOut -or $code -ne 0) { throw "$Name failed: exit=$code timeout=$timedOut; see $root/logs" }
}

Write-Output 'Installing only the official API 36 Google Play x86_64 image; existing SDK packages and AVDs are retained.'
if (-not (Test-Path -LiteralPath (Join-Path $imagePath 'system.img'))) {
    Invoke-OfficialJava -Name 'sdkmanager' -ClassPath (Join-Path $latest 'lib/sdkmanager-classpath.jar') -MainClass 'com.android.sdklib.tool.sdkmanager.SdkManagerCli' -ToolArguments @("--sdk_root=$sdk",'--channel=0',$imagePackage) -InputText ((1..20 | ForEach-Object { 'y' }) -join "`n") -TimeoutSeconds 1200
}
if (-not (Test-Path -LiteralPath (Join-Path $imagePath 'system.img'))) { throw 'Official system image was not installed.' }
$id = [Guid]::NewGuid().ToString('N')
$avdName = "lightdroid-$id"
$avdPath = Join-Path $root "instances/$id"
New-Item -ItemType Directory -Force -Path (Split-Path $avdPath -Parent) | Out-Null
Write-Output "Creating a fresh Android 16 AVD: $avdName"
Invoke-OfficialJava -Name $(if ($ResumeProvision) { 'avdmanager-resumed' } else { 'avdmanager' }) -ClassPath (Join-Path $latest 'lib/avdmanager-classpath.jar') -MainClass 'com.android.sdklib.tool.AvdManagerCli' -ToolArguments @('create','avd','--name',$avdName,'--package',$imagePackage,'--device','pixel_6','--path',$avdPath) -InputText "no`n" -TimeoutSeconds 180
$receipt = [ordered]@{
    createdAt = [DateTimeOffset]::UtcNow.ToString('o'); id=$id; avdName=$avdName; avdPath=$avdPath
    root=$root; avdHome=(Join-Path $root 'avds'); sdkRoot=$sdk; imagePackage=$imagePackage
    imageProperties=[IO.File]::ReadAllText((Join-Path $imagePath 'source.properties'))
    state='fresh-not-started'; existingAvdsCopied=$false; appDataCopied=$false
    note='Isolated official-SDK diagnostic AVD; not registered in the LightDroid dashboard and not product acceptance evidence.'
}
[IO.File]::WriteAllText((Join-Path $root 'provision.json'),($receipt | ConvertTo-Json -Depth 5))
$receipt | ConvertTo-Json -Depth 5
