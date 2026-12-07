#requires -Version 7.0

function Test-FgoManagerRestartCandidate {
    param(
        [object]$Toolchain,
        [object[]]$Devices,
        [object[]]$Listeners,
        [object]$Manager,
        [object]$Binding,
        [object[]]$LiveEmulators,
        [string]$DeviceId,
        [string]$SdkRoot,
        [string]$DataRoot,
        [string]$Executable
    )

    # Only recover this launcher's stopped host when it cannot see SDK files
    # that are actually present. Missing installations and acceleration failures
    # need their own diagnosis, not repeated manager restarts.
    try {
        if ($null -eq $Toolchain -or $Toolchain.ready -or $Toolchain.sdkReady -or
            [IO.Path]::GetFullPath($Toolchain.sdkRoot) -ne [IO.Path]::GetFullPath($SdkRoot)) { return $false }
        $missing = @($Toolchain.missing)
        $expectedImage = Join-Path $SdkRoot 'system-images/android-36/google_apis_playstore/x86_64/system.img'
        if ($missing.Count -eq 0 -or $missing -notcontains $expectedImage) { return $false }
        foreach ($path in $missing) {
            if (-not [IO.File]::Exists($path)) { return $false }
        }
        if ($Devices.Count -ne 1 -or $Devices[0].id -ne $DeviceId -or
            $Devices[0].status -ne 'Stopped' -or $Devices[0].effectiveMemoryMb -ne 6144 -or
            $Devices[0].processId -or $LiveEmulators.Count -gt 0) { return $false }
        if ($null -eq $Manager -or $null -eq $Binding -or
            $Manager.Path -ne $Executable -or $Binding.executable -ne $Executable -or
            $Binding.dataRoot -ne $DataRoot -or $Binding.pid -ne $Manager.Id -or
            $Manager.StartTime.ToUniversalTime().Ticks -ne ([datetimeoffset]$Binding.startedAt).UtcDateTime.Ticks) { return $false }
        $owners = @($Listeners.OwningProcess | Sort-Object -Unique)
        $ports = @($Listeners.LocalPort | Sort-Object -Unique)
        return $owners.Count -eq 1 -and $owners[0] -eq $Manager.Id -and
            $ports.Count -eq 2 -and $ports -contains 5077 -and $ports -contains 5078
    } catch {
        return $false
    }
}

function Assert-FgoToolchainReady {
    param([object]$Toolchain, [string]$SdkRoot)
    if ($null -eq $Toolchain -or
        [IO.Path]::GetFullPath($Toolchain.sdkRoot) -ne [IO.Path]::GetFullPath($SdkRoot)) {
        throw '管理サーバーのSDK参照先が保存済みのFGO設定と一致しません。'
    }
    if (-not $Toolchain.ready) {
        $visible = @($Toolchain.missing | Where-Object { [IO.File]::Exists($_) })
        $detail = if ($visible.Count) {
            'SDKファイルは存在しますが、管理サーバーから参照できません。'
        } else {
            $Toolchain.blockers -join ' '
        }
        throw "FGOの起動準備が完了していません。$detail"
    }
}
