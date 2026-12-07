#requires -Version 7
[CmdletBinding()]
param([switch]$NoCache,[switch]$IncludeSprites,[switch]$Inventory)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;$context=$null
. (Join-Path $repo 'tools/fgo-memory/FlowRuntime.ps1')
try {
 $context=New-FgoFlowContext -Repo $repo -NoCache:$NoCache
 if($Inventory){$value=$context.reader.ReadInventory();Save-FgoFlowContext $context;$value|ConvertTo-Json -Depth 4;return}
 $snapshot=Read-FgoFlowSnapshot $context
 Save-FgoFlowContext $context
 @{status=$snapshot.Status;source='host-memory';versionCode=$context.target.versionCode;deviceId=$context.target.deviceId;guestPid=$context.target.guestPid;
 cacheDecision=$context.cacheDecision;scene=$snapshot.Scene;sceneState=$snapshot.SceneState;sceneChanging=$snapshot.SceneChanging;
 widgets=@($snapshot.Widgets | Where-Object {$IncludeSprites -or $_.Type -eq 'UILabel'})} | ConvertTo-Json -Depth 6
}catch{@{status='unavailable';source='host-memory';reason=$_.Exception.GetBaseException().Message;widgets=@()}|ConvertTo-Json -Depth 3;exit 2}
finally{Close-FgoFlowContext $context}
