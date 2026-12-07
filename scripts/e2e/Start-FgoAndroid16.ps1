[CmdletBinding()]
param([switch]$ResumeBootCheck)
$ErrorActionPreference = 'Stop'
$repo = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$root = Join-Path $repo 'artifacts/runtime/20260904-fgo-android16'
$provision = Get-Content -Raw -LiteralPath (Join-Path $root 'provision.json') | ConvertFrom-Json
$bindingPath = Join-Path $root 'binding.json'
if ((Test-Path -LiteralPath $bindingPath) -and -not $ResumeBootCheck) { throw 'Existing diagnostic runtime binding must be inspected before another launch.' }
$emulator = Join-Path $provision.sdkRoot 'emulator/emulator.exe'
$adb = Join-Path $provision.sdkRoot 'platform-tools/adb.exe'
$port = 5660
$serial = "emulator-$port"
$devices = Invoke-RestMethod 'http://127.0.0.1:5077/api/devices' -TimeoutSec 15
$health = Invoke-RestMethod 'http://127.0.0.1:5077/api/health' -TimeoutSec 15
if (-not $ResumeBootCheck -and $health.availablePhysicalBytes -lt 8960MB) { throw 'Insufficient memory: 6144 MiB guest + 768 MiB overhead + 2048 MiB reserve required.' }
if (-not $ResumeBootCheck -and ($health.commitLimitBytes -lt $health.commitUsedBytes + 8960MB)) { throw 'Insufficient commit capacity: 6144 MiB guest + 768 MiB overhead + 2048 MiB reserve required.' }
if (@($devices | Where-Object consolePort -eq $port).Count -ne 0) { throw 'Port is registered to a managed device.' }
foreach ($testPort in $(if ($ResumeBootCheck) { @() } else { @($port,($port + 1)) })) {
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,$testPort)
    try { $listener.Start() } finally { $listener.Stop() }
}
$env:ANDROID_AVD_HOME = $provision.avdHome
$env:ANDROID_SDK_ROOT = $provision.sdkRoot
$env:ANDROID_HOME = $provision.sdkRoot
$launchArgs = @('-avd',$provision.avdName,'-port',[string]$port,'-memory','6144','-cores','2','-gpu','auto','-camera-back','none','-camera-front','none','-no-audio','-no-boot-anim','-no-snapshot-load','-grpc-use-jwt')
if ($ResumeBootCheck) {
    $binding = Get-Content -Raw -LiteralPath $bindingPath | ConvertFrom-Json -AsHashtable
    if ($binding.id -ne $provision.id -or $binding.serial -ne $serial) { throw 'Cannot resume a different diagnostic runtime.' }
    $launcher = Get-Process -Id $binding.processId -ErrorAction Stop
    if ($launcher.Path -ne $emulator -or [Math]::Abs(($launcher.StartTime.ToUniversalTime() - ([DateTimeOffset]::Parse($binding.processStartedAt)).UtcDateTime).TotalSeconds) -gt 1) { throw 'Resume host identity mismatch.' }
} else {
    $launcher = Start-Process -FilePath $emulator -ArgumentList $launchArgs -WindowStyle Hidden -RedirectStandardOutput (Join-Path $root 'logs/emulator.stdout.log') -RedirectStandardError (Join-Path $root 'logs/emulator.stderr.log') -PassThru
    $binding = [ordered]@{ id=$provision.id; displayName='FGO Android 16 comparison'; avdName=$provision.avdName; avdPath=$provision.avdPath; status='Starting'; memoryMb=6144; effectiveMemoryMb=6144; serial=$serial; consolePort=$port; processId=$launcher.Id; processStartedAt=([DateTimeOffset]$launcher.StartTime.ToUniversalTime()).ToString('o'); emulatorPath=$emulator; expectedApiLevel=36; launchArguments=$launchArgs; dashboardManaged=$false }
    [IO.File]::WriteAllText($bindingPath,($binding | ConvertTo-Json -Depth 5))
}
$deadline = [DateTimeOffset]::UtcNow.AddSeconds(180)
$booted = $false
while ([DateTimeOffset]::UtcNow -lt $deadline) {
    if ($launcher.HasExited) { throw 'New diagnostic emulator exited before boot.' }
    $boot = & $adb -s $serial shell getprop sys.boot_completed 2>$null
    if ($LASTEXITCODE -eq 0 -and ($boot -join '').Trim() -eq '1') {
        $animation = & $adb -s $serial shell getprop init.svc.bootanim 2>$null
        $animationValue = ($animation -join '').Trim()
        if ($LASTEXITCODE -eq 0 -and ($animationValue -eq 'stopped' -or ($animationValue -eq '' -and $binding.launchArguments -contains '-no-boot-anim'))) {
            $resumedActivity = & $adb -s $serial shell dumpsys activity activities
            if ($LASTEXITCODE -eq 0 -and ($resumedActivity -join "`n") -match 'topResumedActivity=.*com.google.android.apps.nexuslauncher/') { $booted=$true; break }
        }
    }
    Start-Sleep -Seconds 2
}
if (-not $booted) { throw 'Android 16 boot exceeded 180 seconds.' }
$currentProcess = Get-Process -Id $binding.processId -ErrorAction Stop
if ($currentProcess.Path -ne $emulator -or [Math]::Abs(($currentProcess.StartTime.ToUniversalTime() - ([DateTimeOffset]::Parse($binding.processStartedAt)).UtcDateTime).TotalSeconds) -gt 1) { throw 'Host identity changed during boot.' }
$name = & $adb -s $serial emu avd name
if ($LASTEXITCODE -ne 0 -or $name -notcontains $provision.avdName) { throw 'New AVD identity mismatch.' }
$api = & $adb -s $serial shell getprop ro.build.version.sdk
if ($LASTEXITCODE -ne 0 -or ($api -join '').Trim() -ne '36') { throw 'New AVD did not boot Android API 36.' }
$binding.status = 'Running'
[IO.File]::WriteAllText($bindingPath,($binding | ConvertTo-Json -Depth 5))
& $adb -s $serial shell input keyevent KEYCODE_WAKEUP
& $adb -s $serial shell wm dismiss-keyguard
$children = @(Get-CimInstance Win32_Process | Where-Object { $_.ParentProcessId -eq $launcher.Id -and $_.Name -eq 'qemu-system-x86_64.exe' })
$ownedPids = @($launcher.Id) + @($children | ForEach-Object ProcessId)
$listeners = @(Get-NetTCPConnection -State Listen | Where-Object OwningProcess -in $ownedPids | Select-Object LocalAddress,LocalPort,OwningProcess)
$evidence = [ordered]@{ binding=$binding; apiLevel=($api -join '').Trim(); fingerprint=((& $adb -s $serial shell getprop ro.build.fingerprint) -join ''); pageSize=((& $adb -s $serial shell getconf PAGE_SIZE) -join ''); memory=((& $adb -s $serial shell head -n 6 /proc/meminfo) -join "`n"); listeners=$listeners; priorManagedDevices=$devices; healthBefore=$health; healthAfter=(Invoke-RestMethod 'http://127.0.0.1:5077/api/health' -TimeoutSec 15) }
[IO.File]::WriteAllText((Join-Path $root 'boot-evidence.json'),($evidence | ConvertTo-Json -Depth 8))
if (@($listeners | Where-Object LocalAddress -notin @('127.0.0.1','::1')).Count -ne 0) { & $adb -s $serial emu kill | Out-Null; throw 'Non-loopback listener found; stopped only the newly verified diagnostic AVD.' }
$evidence | ConvertTo-Json -Depth 8
