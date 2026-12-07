#requires -Version 7
# Compatibility entry point. All decisions are made by the memory flow.
[CmdletBinding()]
param(
 [switch]$ForceRestart,[switch]$SkipMemoryScan,[switch]$KeepAppOpen,
 [ValidateRange(60,86400)][int]$TimeoutSeconds=600,
 [string[]]$SupportEquipment=@('カルデア・ティータイム','異星の神'),
 [string]$Preset,[switch]$ShowPlan,
 [ValidateRange(1,1000)][int]$MaxRuns=50,[switch]$Once,
 [ValidateRange(0,9)][int]$StormPodThreshold=3,
 [ValidateRange(1,9)][int]$StormPodBuyCount=3,[switch]$SkipPodCheck,[switch]$UseSilverApples,[switch]$UseGoldApples,[int]$QuestId
)
if($SkipMemoryScan){Write-Warning '-SkipMemoryScan is deprecated. Live memory validation is always required.'}
$argsForFlow=@{ForceRestart=$ForceRestart;TimeoutSeconds=$TimeoutSeconds;MaxRuns=$MaxRuns;StormPodThreshold=$StormPodThreshold;StormPodBuyCount=$StormPodBuyCount;KeepAppOpen=$KeepAppOpen;StopAt=$(if($Once){'Battle'}else{'Complete'});ShowPlan=$ShowPlan}
foreach($key in @('Preset','QuestId','SupportEquipment','SkipPodCheck','UseSilverApples','UseGoldApples')){if($PSBoundParameters.ContainsKey($key)){$argsForFlow[$key]=$PSBoundParameters[$key]}}
& (Join-Path $PSScriptRoot 'Start-FgoMemoryFlow.ps1') @argsForFlow
