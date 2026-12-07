#requires -Version 7.0
[CmdletBinding()]
param([switch]$ApiOnly,[switch]$RestartApp,[ValidateRange(0,1800)][int]$WaitForMemorySeconds=0)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$root = Join-Path $repo 'artifacts/runtime/20260904-fgo-android16'
$id = '7ff1727df7b64fe5bf50979236450db0'
$base = 'http://127.0.0.1:5077'
$exe = Join-Path $repo 'src/LightDroid/bin/Release/net10.0-windows/LightDroid.exe'
$localDotnet = Join-Path $env:LOCALAPPDATA 'Programs/dotnet'
$coreRuntimes = Join-Path $localDotnet 'shared/Microsoft.NETCore.App'
$webRuntimes = Join-Path $localDotnet 'shared/Microsoft.AspNetCore.App'
if ((Test-Path -LiteralPath (Join-Path $localDotnet 'dotnet.exe')) -and
    @(Get-ChildItem -LiteralPath $coreRuntimes -Directory -ErrorAction SilentlyContinue | Where-Object Name -Like '10.*').Count -gt 0 -and
    @(Get-ChildItem -LiteralPath $webRuntimes -Directory -ErrorAction SilentlyContinue | Where-Object Name -Like '10.*').Count -gt 0) {
    $env:DOTNET_ROOT = $localDotnet
    $env:DOTNET_ROOT_X64 = $localDotnet
}
. (Join-Path $repo 'tools/fgo-launcher/ManagedHost.ps1')
. (Join-Path $repo 'tools/fgo-launcher/FgoAppLaunch.ps1')
. (Join-Path $repo 'tools/fgo-launcher/FgoDeviceStart.ps1')
$mutex = [Threading.Mutex]::new($false, 'Local\LightDroid.FgoManagedLauncher')
$locked = $false
function Post([string]$Path, [object]$Body, [int]$Timeout = 900) {
    $httpStatus=0
    $response=Invoke-RestMethod "$base$Path" -Method Post -ContentType 'application/json; charset=utf-8' `
        -Body ([Text.Encoding]::UTF8.GetBytes(($Body | ConvertTo-Json -Depth 8))) -TimeoutSec $Timeout `
        -SkipHttpErrorCheck -StatusCodeVariable httpStatus
    if($httpStatus -ge 400){
        $detail=if($response.message){$response.message}elseif($response.detail){$response.detail}else{'No error detail returned'}
        throw "Management API $Path rejected (HTTP $httpStatus): $detail"
    }
    return $response
}
try {
    try { $locked = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked = $true }
    if (-not $locked) { throw 'Another FGO launcher is already starting this device.' }
    $provision = Get-Content -LiteralPath (Join-Path $root 'provision.json') -Raw | ConvertFrom-Json
    $avdPath = Join-Path $root "instances/$id"
    if ($provision.id -ne $id -or $provision.avdName -ne "lightdroid-$id" -or
        [IO.Path]::GetFullPath($provision.avdPath) -ne [IO.Path]::GetFullPath($avdPath) -or
        $provision.imagePackage -ne 'system-images;android-36;google_apis_playstore;x86_64') {
        throw 'Saved Android 16 provisioning identity does not match.'
    }
    $configPath = Join-Path $avdPath 'config.ini'
    $config = Get-Content -LiteralPath $configPath -Raw
    $pointer = Get-Content -LiteralPath (Join-Path $root "avds/lightdroid-$id.ini") -Raw
    if ($config -notmatch '(?m)^hw.ramSize=6144\r?$' -or
        $config -notmatch '(?m)^image.sysdir.1=system-images[\\/]android-36[\\/]google_apis_playstore[\\/]x86_64[\\/]?\r?$' -or
        $pointer -notmatch ('(?m)^path=' + [regex]::Escape($avdPath) + '\r?$')) {
        throw 'Saved AVD RAM, Android image, or path has changed; no data was modified.'
    }
    $statePath = Join-Path $root 'state.json'
    $listeners = @(Get-NetTCPConnection -State Listen -LocalPort 5077,5078 -ErrorAction SilentlyContinue)
    if ($listeners.Count -gt 0) {
        $current = Invoke-RestMethod "$base/api/devices" -TimeoutSec 10
        $fgo = @($current | ForEach-Object { $_ } | Where-Object id -eq $id)
        if ($fgo.Count -ne 1 -or $fgo[0].effectiveMemoryMb -ne 6144) {
            throw 'Port 5077 is occupied by another manager. Stop that manager first; no process was stopped automatically.'
        }
        if (-not $ApiOnly) {
            $toolchain = Invoke-RestMethod "$base/api/toolchain" -TimeoutSec 15
            $ownerIds = @($listeners.OwningProcess | Sort-Object -Unique)
            $manager = if ($ownerIds.Count -eq 1) { Get-Process -Id $ownerIds[0] -ErrorAction SilentlyContinue } else { $null }
            $live = @(Get-CimInstance Win32_Process | Where-Object {
                $_.Name -in @('emulator.exe','qemu-system-x86_64.exe') -and $_.CommandLine -like "*lightdroid-$id*"
            })
            $binding = $null
            if ($manager -and -not $toolchain.ready) {
                foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path $root 'manager-runs') -Filter 'host-binding.json' -Recurse -File)) {
                    try {
                        $candidate = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
                        if ($candidate.pid -eq $manager.Id -and
                            ([datetimeoffset]$candidate.startedAt).UtcDateTime.Ticks -eq $manager.StartTime.ToUniversalTime().Ticks) {
                            $binding = $candidate; break
                        }
                    } catch { }
                }
            }
            $restartCheck = @{Toolchain=$toolchain;Devices=@($current | ForEach-Object { $_ });Listeners=$listeners;
                Manager=$manager;Binding=$binding;LiveEmulators=$live;DeviceId=$id;SdkRoot=$provision.sdkRoot;
                DataRoot=$root;Executable=$exe}
            if (Test-FgoManagerRestartCandidate @restartCheck) {
                # Refresh mutable state immediately before stopping only the
                # process whose executable and launch receipt we just matched.
                $restartCheck.Devices = @(Invoke-RestMethod "$base/api/devices" -TimeoutSec 10 | ForEach-Object { $_ })
                $restartCheck.Listeners = @(Get-NetTCPConnection -State Listen -LocalPort 5077,5078 -ErrorAction SilentlyContinue)
                $restartCheck.Manager = Get-Process -Id $manager.Id -ErrorAction Stop
                $restartCheck.LiveEmulators = @(Get-CimInstance Win32_Process | Where-Object {
                    $_.Name -in @('emulator.exe','qemu-system-x86_64.exe') -and $_.CommandLine -like "*lightdroid-$id*"
                })
                if (-not (Test-FgoManagerRestartCandidate @restartCheck)) { throw 'Manager state changed before SDK visibility recovery.' }
                $recoveryPath = Join-Path $root ('manager-runs/sdk-recovery-' + [DateTimeOffset]::UtcNow.ToString('yyyyMMdd-HHmmssfff') + '.json')
                @{recordedAt=[DateTimeOffset]::UtcNow.ToString('o');reason='SDK files exist locally but are invisible to stopped manager';
                    previousHost=$binding;toolchain=$toolchain} | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $recoveryPath
                Write-Host 'SDKの参照状態が不整合のため、停止中のFGO管理サーバーを再起動します。'
                Stop-Process -InputObject $restartCheck.Manager -ErrorAction Stop
                if (-not $restartCheck.Manager.WaitForExit(10000)) { throw 'Manager did not exit during SDK visibility recovery.' }
                $listeners = @(Get-NetTCPConnection -State Listen -LocalPort 5077,5078 -ErrorAction SilentlyContinue)
                if ($listeners.Count) { throw 'Management ports are still occupied after SDK visibility recovery.' }
            } else {
                Assert-FgoToolchainReady -Toolchain $toolchain -SdkRoot $provision.sdkRoot
            }
        }
    }
    if ($listeners.Count -eq 0) {
        # Never register/launch over a standalone emulator. The user may have
        # meaningful state there, so require a normal close before migration.
        $live = @(Get-CimInstance Win32_Process | Where-Object {
            $_.Name -in @('emulator.exe','qemu-system-x86_64.exe') -and $_.CommandLine -like "*lightdroid-$id*"
        })
        if ($live.Count -and -not (Test-Path -LiteralPath $statePath)) {
            throw 'The standalone FGO emulator is running. Close its window normally and retry to register it.'
        }
        if (-not (Test-Path -LiteralPath $statePath)) {
            # Register in place: only state.json and a receipt are added. No AVD,
            # config, APK, userdata, snapshot or account files are copied/changed.
            Add-Type -AssemblyName System.Security.Cryptography.ProtectedData
            $token = [Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
            $cipher = [Security.Cryptography.ProtectedData]::Protect([Text.Encoding]::UTF8.GetBytes($token),
                [Text.Encoding]::UTF8.GetBytes($id), [Security.Cryptography.DataProtectionScope]::CurrentUser)
            $token = $null
            $now = [DateTimeOffset]::UtcNow.ToString('o')
            $definition = [ordered]@{id=$id; displayName='FGO Android 16'; avdName="lightdroid-$id"; avdPath=$avdPath;
                kind='Persistent'; memoryMb=6144; groups=@('fgo'); protectedAgentToken=[Convert]::ToBase64String($cipher);
                createdAt=$provision.createdAt; expectedApiLevel=36; preferColdBoot=$true}
            $runtimes = @{}; $runtimes[$id] = @{deviceId=$id;status='Stopped';updatedAt=$now}
            $state = @{schemaVersion=1;devices=@($definition);runtimes=$runtimes}
            $temporary = "$statePath.registering"
            [IO.File]::WriteAllText($temporary, ($state | ConvertTo-Json -Depth 8), [Text.UTF8Encoding]::new($false))
            [IO.File]::Move($temporary, $statePath, $false)
            @{registeredAt=$now;id=$id;avdPath=$avdPath;configSha256=(Get-FileHash $configPath).Hash;avdCopied=$false;
                dataCleared=$false;tokenStorage='DPAPI CurrentUser with device ID entropy'} |
                ConvertTo-Json | Set-Content -LiteralPath (Join-Path $root 'managed-registration.json')
        }
        $saved = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
        $registered = @($saved.devices | Where-Object id -eq $id)
        if ($registered.Count -ne 1 -or $registered[0].avdPath -ne $avdPath -or
            $registered[0].memoryMb -ne 6144 -or $registered[0].expectedApiLevel -ne 36 -or -not $registered[0].preferColdBoot) {
            throw 'Existing registry does not match the registered FGO profile; no overwrite attempted.'
        }
        if ($live.Count) {
            $runtime = $saved.runtimes.$id
            $recorded = if ($runtime.processId) { Get-Process -Id $runtime.processId -ErrorAction SilentlyContinue } else { $null }
            if ($runtime.status -notin @('Running','Starting','Recovering') -or $null -eq $recorded -or
                $recorded.Path -ne (Join-Path $provision.sdkRoot 'emulator/emulator.exe') -or
                $recorded.StartTime.ToUniversalTime().Ticks -ne ([datetimeoffset]$runtime.processStartedAt).UtcDateTime.Ticks) {
                throw 'A live FGO emulator is not bound to this registry. Close it normally before starting the manager.'
            }
        }
        $logRoot = Join-Path $root ('manager-runs/' + [DateTimeOffset]::UtcNow.ToString('yyyyMMdd-HHmmssfff'))
        New-Item -ItemType Directory -Path $logRoot -Force | Out-Null
        $argsForHost = @('--LightDroid:DataRoot', ('"'+$root+'"'),
            '--LightDroid:SdkRoot', ('"'+$provision.sdkRoot+'"'),
            '--LightDroid:SystemImagePackage', 'system-images;android-36;google_apis_playstore;x86_64')
        $hostProcess = Start-Process -FilePath $exe -ArgumentList $argsForHost -WindowStyle Hidden -PassThru `
            -RedirectStandardOutput (Join-Path $logRoot 'stdout.log') -RedirectStandardError (Join-Path $logRoot 'stderr.log')
        @{pid=$hostProcess.Id;startedAt=$hostProcess.StartTime.ToUniversalTime().ToString('o');executable=$exe;dataRoot=$root} |
            ConvertTo-Json | Set-Content -LiteralPath (Join-Path $logRoot 'host-binding.json')
        $ready = $false
        for ($i=0; $i -lt 30; $i++) {
            if ($hostProcess.HasExited) { throw "Manager exited. See $logRoot" }
            try {
                $health = Invoke-RestMethod "$base/api/health" -TimeoutSec 2
                if ($health.status -eq 'responsive') { $ready=$true; break }
            } catch { }
            Start-Sleep -Seconds 1
        }
        if (-not $ready) { throw "Manager did not become ready. See $logRoot" }
    }
    if ($ApiOnly) { Write-Output "FGO API ready: $base ; deviceId=$id (no device-start request sent)"; return }
    Assert-FgoToolchainReady -Toolchain (Invoke-RestMethod "$base/api/toolchain" -TimeoutSec 15) -SdkRoot $provision.sdkRoot
    $started = Invoke-FgoManagedDeviceStart -DeviceId $id -WaitForMemorySeconds $WaitForMemorySeconds -SendStart {
        param($request)
        Post "/api/devices/$id/start" $request
    } -ReadDevice {
        Invoke-RestMethod "$base/api/devices" -TimeoutSec 10 | ForEach-Object {$_} | Where-Object id -eq $id
    }
    $target = @{deviceIds=@($id)}
    $appLaunch = Invoke-FgoManagedAppLaunch -DeviceId $id -RestartApp:$RestartApp -SendAction {
        param($action)
        Post '/api/automation' @{target=$target;action=$action}
    }
    if ($appLaunch.restarted) { Write-Output 'FGO restarted before automation.' }
    Write-Output "FGO started through management API. Dashboard: $base ; deviceId=$id"
    # Resume the user's saved notification-monitor setting with no Codex dependency.
    # Failures here must not make the successful game launch appear to have failed.
    try { & (Join-Path $PSScriptRoot 'Start-FgoStaminaMonitor.ps1') -IfEnabled | Out-Host }
    catch { Write-Warning ('AP回復通知の監視を開始できませんでした: ' + $_.Exception.Message) }
} finally {
    if ($locked) { $mutex.ReleaseMutex() }
    $mutex.Dispose()
}
