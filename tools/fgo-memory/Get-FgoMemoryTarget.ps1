function Get-FgoMemoryTarget {
 param([string]$BaseUrl='http://127.0.0.1:5077')
 $id='7ff1727df7b64fe5bf50979236450db0'
 $devices=Invoke-RestMethod "$BaseUrl/api/devices" -TimeoutSec 5
 $device=@($devices|Where-Object id -eq $id)
 if($device.Count -ne 1 -or $device[0].status -ne 'Running'){throw 'Registered FGO device is not running'}
 $device=$device[0];$sdk=Join-Path $env:LOCALAPPDATA 'LightDroid/android-sdk'
 $launcher=Get-Process -Id $device.processId
 if($launcher.Path -ne (Join-Path $sdk 'emulator/emulator.exe') -or [Math]::Abs(($launcher.StartTime.ToUniversalTime()-([DateTimeOffset]$device.processStartedAt).UtcDateTime).TotalSeconds) -gt 1){throw 'Launcher identity mismatch'}
 $name=(& (Join-Path $sdk 'platform-tools/adb.exe') -s $device.serial emu avd name) -join "`n"
 if($LASTEXITCODE -ne 0 -or ($name -split "`n"|ForEach-Object Trim|Where-Object {$_ -and $_ -ne 'OK'}) -ne "lightdroid-$id"){throw 'Live AVD identity mismatch'}
 $child=@(Get-CimInstance Win32_Process -Filter "name='qemu-system-x86_64.exe'"|Where-Object {$_.ParentProcessId -eq $device.processId -and $_.ExecutablePath -eq (Join-Path $sdk 'emulator/qemu/windows-x86_64/qemu-system-x86_64.exe') -and $_.CommandLine -match "-avd lightdroid-$id(?:\s|$)" -and $_.CommandLine -match "-port $($device.consolePort)(?:\s|$)"})
 if($child.Count -ne 1){throw 'QEMU child identity mismatch'}
 $adb=Join-Path $sdk 'platform-tools/adb.exe'
 $package=((& $adb -s $device.serial shell dumpsys package com.aniplex.fategrandorder)-join "`n")
 if($LASTEXITCODE -ne 0 -or $package -notmatch 'versionCode=(\d+)\b'){throw 'Cannot verify installed FGO version'}
 $versionCode=[int]$Matches[1]
 $gamePid=((& $adb -s $device.serial shell pidof com.aniplex.fategrandorder)-join '').Trim()
 if($LASTEXITCODE -ne 0 -or $gamePid -notmatch '^\d+$'){throw 'FGO process is not running uniquely'}
 $stat=((& $adb -s $device.serial shell cat "/proc/$gamePid/stat")-join '').Trim()
 if($LASTEXITCODE -ne 0 -or $stat -notmatch '^\d+ \(.+\) (.+)$'){throw 'Cannot bind the FGO process start time'}
 $fields=$Matches[1] -split ' '
 if($fields.Count -lt 20 -or $fields[19] -notmatch '^\d+$'){throw 'Invalid FGO process stat'}
 @{deviceId=$id;hostPid=[int]$child[0].ProcessId;hostStartedAt=$child[0].CreationDate;guestPid=[int]$gamePid;guestStartTicks=$fields[19];versionCode=$versionCode;device=$device}
}
