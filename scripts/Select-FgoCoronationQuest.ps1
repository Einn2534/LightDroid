#requires -Version 7
[CmdletBinding()]
param([ValidateSet('水VII','水7','水VI','水6')][string]$Quest='水VII',[switch]$Start)
$name=if($Quest -in @('水VII','水7')){'冠位研鑽戦〔エクストラⅡ〕 水Ⅶ'}else{'冠位研鑽戦〔エクストラⅡ〕 水Ⅵ'}
$stage=if($Start){'Support'}else{'QuestConfirm'}
& (Join-Path $PSScriptRoot 'Start-FgoMemoryFlow.ps1') -StopAt $stage -QuestName $name -SkipLaunch -SkipPodCheck
