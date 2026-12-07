#requires -Version 7
[CmdletBinding()]
param([string]$Preset='chikai-farm',[ValidateRange(1,500)][int]$MaxRuns=50,[switch]$Inspect,[switch]$Continuous,[switch]$UseSilverApples,
 [switch]$UseGoldApples,[ValidateRange(1,100)][int]$GoldAppleLimit,[ValidatePattern('^[0-9a-f]{32}$')][string]$GoldRecoveryId,[switch]$RetryFailedQuest,[switch]$Background)
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
$config=if($Preset -match '^[a-zA-Z0-9_-]+$'){Join-Path $repo "presets/fgo-event/$Preset.json"}else{$Preset}
$goldArgs=@{}
if($UseGoldApples){$goldArgs.UseGoldApples=$true}
if($PSBoundParameters.ContainsKey('GoldAppleLimit')){$goldArgs.GoldAppleLimit=$GoldAppleLimit}
if($PSBoundParameters.ContainsKey('GoldRecoveryId')){$goldArgs.GoldRecoveryId=$GoldRecoveryId}
if($Background){
 if($Inspect){throw 'Inspection cannot run in the background'}
 . (Join-Path $repo 'tools/fgo-memory/EventPolicy.ps1')
 $root=Get-FgoQuestFarmStateRoot (Join-Path $repo 'artifacts/runtime/fgo-quest-farm') (Read-FgoEventConfig $config)
 $statePath=Join-Path $root 'state.json'
 if(Test-Path -LiteralPath $statePath){
  $saved=Get-Content -LiteralPath $statePath -Raw|ConvertFrom-Json
  if($saved.workerPid){
   $process=Get-Process -Id $saved.workerPid -ErrorAction SilentlyContinue
   if($process -and $process.StartTime.ToUniversalTime() -eq ([DateTimeOffset]$saved.workerStartedAt).UtcDateTime){throw 'Quest farming is already running'}
  }
 }
 $launch=Join-Path $root ('workers/'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Path $launch -Force|Out-Null
 if($config.Contains('"')){throw 'Invalid farming preset path'}
 $arguments=@('-NoProfile','-File',('"'+(Join-Path $PSScriptRoot 'Start-FgoEventMain.ps1')+'"'),'-ConfigPath',('"'+$config+'"'),'-Farm','-MaxRuns',[string]$MaxRuns)
 if($Continuous){$arguments+='-Continuous'};if($UseSilverApples){$arguments+='-UseSilverApples'};if($RetryFailedQuest){$arguments+='-RetryFailedQuest'}
 foreach($name in $goldArgs.Keys){
  $arguments+="-$name"
  if($name -ne 'UseGoldApples'){$arguments+=[string]$goldArgs[$name]}
 }
 $child=Start-Process -FilePath (Join-Path $PSHOME 'pwsh.exe') -ArgumentList $arguments -WorkingDirectory $repo -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $launch 'stdout.json') -RedirectStandardError (Join-Path $launch 'stderr.txt')
 $until=[DateTimeOffset]::UtcNow.AddSeconds(30)
 do{
  $child.Refresh();if($child.HasExited){throw "Farming worker exited; see $launch"}
  if(Test-Path -LiteralPath $statePath){
   $saved=Get-Content -LiteralPath $statePath -Raw|ConvertFrom-Json
   if($saved.workerPid -eq $child.Id -and $saved.status -ceq 'running'){
    @{status='started';pid=$child.Id;continuous=[bool]$Continuous;useSilverApples=[bool]$UseSilverApples;evidence=$saved.evidence;logs=$launch}|ConvertTo-Json;return
   }
  }
  Start-Sleep -Milliseconds 300
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw "Farming worker startup is pending; inspect $statePath before another launch"
}
& (Join-Path $PSScriptRoot 'Start-FgoEventMain.ps1') -ConfigPath $config -Farm -MaxRuns $MaxRuns -Inspect:$Inspect -Continuous:$Continuous -UseSilverApples:$UseSilverApples -RetryFailedQuest:$RetryFailedQuest @goldArgs
exit $LASTEXITCODE
