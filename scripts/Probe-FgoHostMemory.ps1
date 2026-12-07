param([string]$BaseUrl='http://127.0.0.1:5077', [ValidateRange(1,4096)][int]$ScanMb=64,
      [Nullable[int]]$HpValue=$null, [string]$PreviousScan, [switch]$CaptureNpZero,
      [Nullable[int]]$NpPercent=$null, [string]$NpZeroScan, [string]$PreviousNpScan,
      [string]$BattleProfile, [Nullable[int]]$MatchBattleNp=$null, [switch]$InspectLayout,
      [switch]$DiscoverBattle, [switch]$AutoBattle, [switch]$ResolvePaging)
$ErrorActionPreference='Stop'
if($AutoBattle){Write-Warning 'AutoBattle is a diagnostic heuristic only. Use scripts/Read-FgoBattle.ps1 for native-owner-validated automatic discovery.'}
if($null -ne $MatchBattleNp -and ($null -eq $HpValue -or $MatchBattleNp -lt 0 -or $MatchBattleNp -gt 300)){throw 'Layout matching needs HP and an NP percent from 0 to 300'}
if($NpZeroScan -and $PreviousNpScan){throw 'Select either a zero baseline or previous NP candidates'}
if(($null -ne $NpPercent) -ne [bool]($NpZeroScan -or $PreviousNpScan)){throw 'NP comparison needs NpPercent and a baseline together'}
if($null -ne $NpPercent -and ($NpPercent -le 0 -or $NpPercent -gt 300)){throw 'NP comparison requires an observed percent from 1 to 300'}
if($null -ne $HpValue -and $HpValue -lt 1){throw 'Use a positive observed HP value'}
if($PreviousScan -and $null -eq $HpValue){throw 'Refinement requires an observed HP value'}
$id='7ff1727df7b64fe5bf50979236450db0'
$devices=Invoke-RestMethod "$BaseUrl/api/devices" -TimeoutSec 5
$device=@($devices | Where-Object id -eq $id)
if($device.Count -ne 1 -or $device[0].status -ne 'Running'){throw 'Registered FGO device is not running'}
$device=$device[0]
$sdk=Join-Path $env:LOCALAPPDATA 'LightDroid/android-sdk'
$launcher=Get-Process -Id $device.processId
if($launcher.Path -ne (Join-Path $sdk 'emulator/emulator.exe') -or
   [Math]::Abs(($launcher.StartTime.ToUniversalTime()-([DateTimeOffset]$device.processStartedAt).UtcDateTime).TotalSeconds) -gt 1){throw 'Launcher identity mismatch'}
$avd=(& (Join-Path $sdk 'platform-tools/adb.exe') -s $device.serial emu avd name) -join "`n"
if($LASTEXITCODE -ne 0 -or ($avd -split "`n" | ForEach-Object Trim | Where-Object {$_ -and $_ -ne 'OK'}) -ne "lightdroid-$id"){throw 'Live AVD identity mismatch'}
$child=@(Get-CimInstance Win32_Process -Filter "name='qemu-system-x86_64.exe'" | Where-Object {
    $_.ParentProcessId -eq $device.processId -and $_.ExecutablePath -eq (Join-Path $sdk 'emulator/qemu/windows-x86_64/qemu-system-x86_64.exe') -and
    $_.CommandLine -match "-avd lightdroid-$id(?:\s|$)" -and $_.CommandLine -match "-port $($device.consolePort)(?:\s|$)"
})
if($child.Count -ne 1){throw 'QEMU child identity mismatch'}
$battle=$null
if($BattleProfile){
 if($CaptureNpZero -or $null -ne $HpValue -or $null -ne $NpPercent){throw 'Battle profile read cannot be combined with scans'}
 $battle=Get-Content -LiteralPath $BattleProfile -Raw|ConvertFrom-Json
 if($battle.deviceId -ne $id -or $battle.hostPid -ne $child[0].ProcessId -or
    ([DateTimeOffset]$battle.hostStartedAt).UtcDateTime -ne ([DateTimeOffset]$child[0].CreationDate).UtcDateTime){throw 'Battle profile expired: emulator process lifetime changed'}
}
$npBaseline=$null
if($NpZeroScan -or $PreviousNpScan){
 $npInput=if($NpZeroScan){$NpZeroScan}else{$PreviousNpScan}
 $npBaseline=Get-Content -LiteralPath $npInput -Raw | ConvertFrom-Json
 if($npBaseline.deviceId -ne $id -or $npBaseline.hostPid -ne $child[0].ProcessId -or
    ([DateTimeOffset]$npBaseline.hostStartedAt).UtcDateTime -ne ([DateTimeOffset]$child[0].CreationDate).UtcDateTime -or
    ($NpZeroScan -and $null -eq $npBaseline.npZeroMaps) -or
    ($PreviousNpScan -and $null -eq $npBaseline.npCandidates)){throw 'NP baseline process identity mismatch or missing data'}
 if($PreviousNpScan){foreach($entry in $npBaseline.npCandidates.PSObject.Properties){if($entry.Value.Truncated){throw 'Previous NP candidate set is truncated'}}}
}
$previous=$null
if($PreviousScan){
 $previous=Get-Content -LiteralPath $PreviousScan -Raw | ConvertFrom-Json
 if($previous.deviceId -ne $id -or $previous.hostPid -ne $child[0].ProcessId -or
    ([DateTimeOffset]$previous.hostStartedAt).UtcDateTime -ne ([DateTimeOffset]$child[0].CreationDate).UtcDateTime -or
    $null -eq $previous.hpCandidates -or $previous.hpCandidates.Truncated){throw 'Candidate file is invalid, truncated, or belongs to a different process lifetime'}
}
Add-Type -Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'tools/fgo-memory/HostMemory.cs')
if($battle){
 $addresses=@($battle.hpAddress,$battle.maxHpAddress,$battle.npAddress,$battle.hpMirrorAddress)|ForEach-Object {[Convert]::ToUInt64($_.Substring(2),16)}
 if($InspectLayout){
  $words=[FgoMemoryProbe]::Inspect([int]$child[0].ProcessId,$addresses[0])
  @{deviceId=$id;hostPid=$child[0].ProcessId;hostStartedAt=$child[0].CreationDate;profile=$BattleProfile;hpAddress=$battle.hpAddress;words=$words;startOffset=-512}|ConvertTo-Json -Depth 4
  exit
 }
 $values=[FgoMemoryProbe]::ReadBattle([int]$child[0].ProcessId,$addresses[0],$addresses[1],$addresses[2],$addresses[3])
 $again=[FgoMemoryProbe]::ReadBattle([int]$child[0].ProcessId,$addresses[0],$addresses[1],$addresses[2],$addresses[3])
 if(($values -join ',') -ne ($again -join ',') -or $values[0] -ne $values[3] -or $values[0] -lt 0 -or $values[1] -le 0 -or $values[0] -gt $values[1] -or $values[2] -lt 0 -or $values[2] -gt 30000){throw 'Battle candidate values inconsistent; re-identification required'}
 $ending=Get-CimInstance Win32_Process -Filter "ProcessId=$($child[0].ProcessId)"
 if($ending.CreationDate -ne $child[0].CreationDate){throw 'Process changed during read'}
 @{capturedAt=[DateTimeOffset]::Now.ToString('o');deviceId=$id;characterLabel=$battle.characterLabel;hp=$values[0];maxHp=$values[1];npPercent=$values[2]/100.0;npRaw=$values[2];source='host-memory';status='experimental-candidate-read';limitation='Character label is user supplied. Addresses are valid only for this observed process and battle; semantic identity is not guaranteed by range checks.'}|ConvertTo-Json
 exit
}
$result=[FgoMemoryProbe]::Probe([int]$child[0].ProcessId,$ScanMb)
if($DiscoverBattle -or $AutoBattle){
 $found=[FgoMemoryProbe]::Discover([int]$child[0].ProcessId,$result,$ScanMb)
 $ownerGroups=@($found|ForEach-Object {[uint64]$_.Words[299]+([uint64]$_.Words[300] -shl 32)}|Sort-Object -Unique|Group-Object {$_ -shr 12})
 $ownerPages=@()
 foreach($group in $ownerGroups){if($group.Count -ge 2){$ownerPages+=@([FgoMemoryProbe]::FindOwnerPages([int]$child[0].ProcessId,$result,$ScanMb,[uint64[]]$group.Group))}}
 $pagingRoots=@()
 if($ResolvePaging -and $ownerPages.Count){
  Add-Type -Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'tools/fgo-memory/GuestMemory.cs')
  foreach($region in $result){
   $ramBase=[Convert]::ToUInt64($region.Address.Substring(2),16)
   $possiblePages=@($ownerPages|ForEach-Object {[Convert]::ToUInt64($_.HostPage.Substring(2),16)}|Where-Object {$_ -ge $ramBase -and $_ -lt $ramBase+$region.Bytes})
   if($possiblePages.Count){$pagingRoots+=@([FgoGuestMemory]::FindRoots([int]$child[0].ProcessId,$ramBase,$region.Bytes,[uint64]$ownerGroups[0].Group[0],[uint64[]]$possiblePages))}
  }
 }
 $ending=Get-CimInstance Win32_Process -Filter "ProcessId=$($child[0].ProcessId)"
 if($ending.CreationDate -ne $child[0].CreationDate){throw 'Process changed during discovery'}
 $dir=Join-Path (Split-Path $PSScriptRoot -Parent) 'artifacts/diagnostics/20260911-auto-discovery'
 New-Item -ItemType Directory -Force -Path $dir|Out-Null
 $path=Join-Path $dir ('discovery-'+[DateTimeOffset]::UtcNow.ToString('yyyyMMdd-HHmmssfff')+'.json')
 @{capturedAt=[DateTimeOffset]::Now.ToString('o');deviceId=$id;hostPid=$child[0].ProcessId;hostStartedAt=$child[0].CreationDate;candidates=$found;ownerPages=$ownerPages;pagingRoots=$pagingRoots;windowStartOffset=-512;status='structural candidates, not yet classified'}|ConvertTo-Json -Depth 7|Set-Content -Encoding utf8 $path
 if($AutoBattle){
  $repo=Split-Path $PSScriptRoot -Parent
  . (Join-Path $repo 'tools/fgo-memory/Select-FgoBattle.ps1')
  $index=@{}
  $catalog=Get-Content (Join-Path $repo 'tools/fgo-memory/servant-index.json') -Raw|ConvertFrom-Json
  foreach($svt in $catalog.servants){$index[[string]$svt.id]=$svt}
  $selection=Select-FgoBattle -Candidates @($found) -ServantIndex $index
  if($selection.status -ne 'matched'){
   @{status=$selection.status;reason=$selection.reason;members=@();evidence=$path;candidateCount=$selection.candidateCount}|ConvertTo-Json -Depth 4
   exit 2
  }
  foreach($member in $selection.members){
   $a=[Convert]::ToUInt64($member.hpAddress.Substring(2),16)
   $values=[FgoMemoryProbe]::ReadBattle([int]$child[0].ProcessId,$a,($a+4),($a+32),($a+140))
   if($values[0] -ne $member.hp -or $values[1] -ne $member.maxHp -or $values[2] -ne $member.npRaw -or $values[3] -ne $member.hp){throw 'Battle changed during discovery; retry when stable'}
  }
  $ending=Get-CimInstance Win32_Process -Filter "ProcessId=$($child[0].ProcessId)"
  if($ending.CreationDate -ne $child[0].CreationDate){throw 'Process changed during discovery'}
  @{status='auto-discovered';source='host-memory';capturedAt=[DateTimeOffset]::Now.ToString('o');deviceId=$id;hostPid=$child[0].ProcessId;hostStartedAt=$child[0].CreationDate;members=$selection.members;candidateCount=$selection.candidateCount;excluded=$selection.rejected;evidence=$path;nameSource=$catalog.source;limitation='Experimental structure classifier; no HP/NP/address/name input. Reads are sequential. Unrecognized or ambiguous party is rejected.'}|ConvertTo-Json -Depth 6
 }else{@{path=$path;count=$found.Count;candidates=@($found|ForEach-Object {@{address=$_.HpAddress;hp=$_.Hp;maxHp=$_.MaxHp;npRaw=$_.NpRaw}})}|ConvertTo-Json -Depth 5}
 exit
}
$npCandidates=$null
if($npBaseline -and $NpZeroScan){
 $maps=[Collections.Generic.List[FgoMemoryProbe+ZeroMap]]::new()
 foreach($savedMap in $npBaseline.npZeroMaps){
  $map=[FgoMemoryProbe+ZeroMap]::new();$map.Address=$savedMap.Address;$map.Path=$savedMap.Path;$map.ScannedBytes=$savedMap.ScannedBytes
  if($map.ScannedBytes -gt 4GB -or $map.ScannedBytes % 4 -ne 0){throw 'Invalid NP baseline extent'}
  $maps.Add($map)
 }
 $npCandidates=[FgoMemoryProbe]::CompareZeros([int]$child[0].ProcessId,[int]$NpPercent,$maps)
}
if($PreviousNpScan){
 $npCandidates=[Collections.Generic.Dictionary[string,FgoMemoryProbe+Candidates]]::new()
 foreach($entry in $npBaseline.npCandidates.PSObject.Properties){
  $bits=switch -Regex ($entry.Name){
   '^int32 x(1|10|100|1000|10000)$' {[int]$NpPercent*[int]$Matches[1];break}
   '^float32 percent$' {[BitConverter]::SingleToInt32Bits([single]$NpPercent);break}
   '^float32 fraction$' {[BitConverter]::SingleToInt32Bits([single]($NpPercent/100.0));break}
   default {throw 'Unknown NP encoding'}
  }
  $candidate=[FgoMemoryProbe]::ScanValue([int]$child[0].ProcessId,$bits,$result,$ScanMb,[string[]]@($entry.Value.Addresses))
  $candidate.Encoding=$entry.Name+'; repeated-transition hypothesis, not verified NP'
  $npCandidates.Add($entry.Name,$candidate)
 }
}
$outDir=Join-Path (Split-Path $PSScriptRoot -Parent) 'artifacts/diagnostics/20260910-fgo-memory-feasibility'
New-Item -ItemType Directory -Force $outDir | Out-Null
$zeroMaps=$null
$npName='np-zero-'+[DateTimeOffset]::UtcNow.ToString('yyyyMMdd-HHmmssfff')
if($CaptureNpZero){$zeroMaps=[FgoMemoryProbe]::CaptureZeros([int]$child[0].ProcessId,$result,$ScanMb,(Join-Path $outDir $npName))}
$candidates=$null
if($null -ne $HpValue){
 $priorAddresses=$null
 if($previous){$priorAddresses=[string[]]@($previous.hpCandidates.Addresses)}
 $candidates=[FgoMemoryProbe]::ScanValue([int]$child[0].ProcessId,[int]$HpValue,$result,$ScanMb,$priorAddresses)
}
$layouts=@();$layoutReadFailures=0
if($null -ne $MatchBattleNp){
 if($candidates.Truncated){throw 'Cannot match a truncated HP candidate set'}
 foreach($address in $candidates.Addresses){
  $baseAddress=[Convert]::ToUInt64($address.Substring(2),16)
  try {
   $v=[FgoMemoryProbe]::ReadBattle([int]$child[0].ProcessId,$baseAddress,($baseAddress+4),($baseAddress+32),($baseAddress+140))
   if($v[0] -eq $HpValue -and $v[3] -eq $HpValue -and $v[1] -ge $HpValue -and $v[1] -le 1000000 -and $v[2] -ge 0 -and $v[2] -le 30000 -and [Math]::Floor($v[2]/100.0) -eq $MatchBattleNp){
    $again=[FgoMemoryProbe]::ReadBattle([int]$child[0].ProcessId,$baseAddress,($baseAddress+4),($baseAddress+32),($baseAddress+140))
    if(($v -join ',') -eq ($again -join ',')){$layouts+=@{hpAddress=$address;maxHpAddress='0x'+($baseAddress+4).ToString('X');npAddress='0x'+($baseAddress+32).ToString('X');hpMirrorAddress='0x'+($baseAddress+140).ToString('X');hp=$v[0];maxHp=$v[1];npRaw=$v[2];npPercent=$v[2]/100.0}}
   }
  }catch [System.Management.Automation.MethodInvocationException] {$layoutReadFailures++}
 }
}
$finalLauncher=Get-Process -Id $device.processId
$finalChild=Get-CimInstance Win32_Process -Filter "ProcessId=$($child[0].ProcessId)"
if($finalLauncher.StartTime -ne $launcher.StartTime -or $finalChild.CreationDate -ne $child[0].CreationDate){throw 'Process changed during probe'}
$report=@{capturedAt=[DateTimeOffset]::Now.ToString('o');deviceId=$id;hostPid=$child[0].ProcessId;hostStartedAt=$child[0].CreationDate;scanMbPerLargeRegion=$ScanMb;regions=$result;note='Read-only host memory probe. Markers alone do not identify FGO process memory or HP. Raw bytes are not saved.'}
if($candidates){$report.hpCandidates=$candidates;$report.previousScan=$PreviousScan}
if($null -ne $MatchBattleNp){$report.battleLayouts=$layouts;$report.layoutReadFailures=$layoutReadFailures;$report.observedNp=$MatchBattleNp}
if($npCandidates){$report.npCandidates=$npCandidates;$report.npPercent=$NpPercent;$report.npZeroScan=$NpZeroScan;$report.previousNpScan=$PreviousNpScan}
if($CaptureNpZero){$report.npZeroMaps=$zeroMaps;$report.npObservation=@{character='アルトリア';npPercent=0;source='user';note='Zero baseline only, NP storage and address not identified'}}
$outDir=Join-Path (Split-Path $PSScriptRoot -Parent) 'artifacts/diagnostics/20260910-fgo-memory-feasibility'
New-Item -ItemType Directory -Force $outDir | Out-Null
$name=if($candidates){'hp-candidates-'+[DateTimeOffset]::UtcNow.ToString('yyyyMMdd-HHmmssfff')+'.json'}else{"host-probe-$ScanMb.json"}
if($CaptureNpZero){$name=$npName+'.json'}
if($npCandidates){$name='np-candidates-'+[DateTimeOffset]::UtcNow.ToString('yyyyMMdd-HHmmssfff')+'.json'}
$outputPath=Join-Path $outDir $name
$report|ConvertTo-Json -Depth 9|Set-Content -Encoding utf8 $outputPath
if($npCandidates){@{path=$outputPath;npPercent=$NpPercent;hypotheses=@($npCandidates.GetEnumerator()|ForEach-Object {@{encoding=$_.Key;matches=$_.Value.TotalMatches;readFailures=$_.Value.ReadFailures;truncated=$_.Value.Truncated}})}|ConvertTo-Json -Depth 5}
elseif($null -ne $MatchBattleNp){@{path=$outputPath;layouts=$layouts;readFailures=$layoutReadFailures}|ConvertTo-Json -Depth 5}
elseif($candidates){@{path=$outputPath;observedValue=$HpValue;matches=$candidates.TotalMatches;truncated=$candidates.Truncated;readFailures=$candidates.ReadFailures}|ConvertTo-Json}else{$report|ConvertTo-Json -Depth 9}

