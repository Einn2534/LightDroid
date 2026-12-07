function Get-FgoMemoryTarget {
 param([string]$BaseUrl='http://127.0.0.1:5077')
 $id='7ff1727df7b64fe5bf50979236450db0'
 $devices=Invoke-RestMethod "$BaseUrl/api/devices" -TimeoutSec 5
 $device=@($devices|Where-Object id -eq $id)
 if($device.Count -ne 1 -or $device[0].status -ne 'Running'){throw 'Registered FGO device is not running'}
 $device=$device[0];$sdk=Join-Path $env:LOCALAPPDATA 'LightDroid/android-sdk'
 $launcher=Get-Process -Id $device.processId
 if($launcher.Path -ne (Join-Path $sdk 'emulator/emulator.exe') -or [Math]::Abs(($launcher.StartTime.ToUniversalTime()-([DateTimeOffset]$device.processStartedAt).UtcDateTime).TotalSeconds) -gt 1){throw 'Launcher identity mismatch'}
 $adb=Join-Path $sdk 'platform-tools/adb.exe'
 function Invoke-TargetAdb([string[]]$Arguments,[int]$TimeoutMs=15000){
  $info=[Diagnostics.ProcessStartInfo]::new($adb);$info.UseShellExecute=$false;$info.CreateNoWindow=$true
  $info.RedirectStandardOutput=$true;$info.RedirectStandardError=$true;$info.StandardOutputEncoding=[Text.Encoding]::UTF8
  foreach($a in (@('-s',$device.serial)+$Arguments)){$info.ArgumentList.Add($a)}
  $p=[Diagnostics.Process]::new();$p.StartInfo=$info
  try{
   if(-not $p.Start()){throw 'ADB did not start'}
   $outTask=$p.StandardOutput.ReadToEndAsync();$errTask=$p.StandardError.ReadToEndAsync()
   if(-not $p.WaitForExit($TimeoutMs)){$p.Kill($true);$p.WaitForExit(3000)|Out-Null;throw "ADB command timed out: $($Arguments -join ' ')"}
   $outText=if($outTask.Wait(3000)){$outTask.Result}else{''};$errText=if($errTask.Wait(3000)){$errTask.Result}else{''}
   if($p.ExitCode -ne 0){throw "ADB command failed ($($p.ExitCode)): $errText"}
   return $outText
  }finally{$p.Dispose()}
 }
 $name=Invoke-TargetAdb @('emu','avd','name')
 if(($name -split "`n"|ForEach-Object Trim|Where-Object {$_ -and $_ -ne 'OK'}) -ne "lightdroid-$id"){throw 'Live AVD identity mismatch'}
 $child=@(Get-CimInstance Win32_Process -Filter "name='qemu-system-x86_64.exe'"|Where-Object {$_.ParentProcessId -eq $device.processId -and $_.ExecutablePath -eq (Join-Path $sdk 'emulator/qemu/windows-x86_64/qemu-system-x86_64.exe') -and $_.CommandLine -match "-avd lightdroid-$id(?:\s|$)" -and $_.CommandLine -match "-port $($device.consolePort)(?:\s|$)"})
 if($child.Count -ne 1){throw 'QEMU child identity mismatch'}
 $package=Invoke-TargetAdb @('shell','dumpsys','package','com.aniplex.fategrandorder')
 if($package -notmatch 'versionCode=(\d+)\b'){throw 'Cannot verify installed FGO version'}
 $versionCode=[int]$Matches[1]
 $gamePid=(Invoke-TargetAdb @('shell','pidof','com.aniplex.fategrandorder')).Trim()
 if($gamePid -notmatch '^\d+$'){throw 'FGO process is not running uniquely'}
 $stat=(Invoke-TargetAdb @('shell','cat',"/proc/$gamePid/stat")).Trim()
 if($stat -notmatch '^\d+ \(.+\) (.+)$'){throw 'Cannot bind the FGO process start time'}
 $fields=$Matches[1] -split ' '
 if($fields.Count -lt 20 -or $fields[19] -notmatch '^\d+$'){throw 'Invalid FGO process stat'}
 @{deviceId=$id;hostPid=[int]$child[0].ProcessId;hostStartedAt=$child[0].CreationDate;guestPid=[int]$gamePid;guestStartTicks=$fields[19];versionCode=$versionCode;device=$device}
}
