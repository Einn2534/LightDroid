#requires -Version 7
# Resume only the currently owned result. Never replay battle skills or attacks.
[CmdletBinding()]
param([ValidateRange(1,300)][int]$WaitSeconds=90,[uint32]$ExpectedBattleId=0,[switch]$Preview)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'tools/fgo-memory/Start-FgoAutomationSession.ps1')
. (Join-Path $repo 'tools/fgo-memory/FlowCommand.ps1')
. (Join-Path $repo 'tools/fgo-memory/ResultFlow.ps1')
$ctx=$null;$locked=$false;$tapCount=0;$dir=$null
$mutex=[Threading.Mutex]::new($false,'Local\LightDroid-FgoSkill')
try{
 try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true};if(-not $locked){throw 'Another FGO operation is running'}
 $ctx=New-FgoAutomationContext $repo -InspectRuntime
 $owners=if($ctx.owners){@($ctx.owners)}elseif($ctx.environment){@($ctx.environment)}else{@()}
 $results=@(foreach($owner in $owners){try{$s=$ctx.session.Reader.ReadResultNavigation([ulong]$owner);if($s.Status -eq 'matched'){$s}}catch{}})
 if($results.Count -ne 1){throw "Expected one live result, found $($results.Count); no game input sent"}
 $before=$results[0]
 if($ExpectedBattleId -and $before.BattleId -ne $ExpectedBattleId){throw 'The current result is from another battle'}
 $envAddress=[Convert]::ToUInt64($before.Environment.Substring(2),16)
 if($Preview){Assert-FgoAutomationProcess $ctx;@{status='preview';screen=$before;action=(Get-FgoResultAction $before);tapCount=0}|ConvertTo-Json -Depth 5;return}
 $dir=Join-Path $repo ('artifacts/runtime/fgo-result-actions/'+[guid]::NewGuid().ToString('N'));New-Item -ItemType Directory -Force $dir|Out-Null
 $before|ConvertTo-Json -Depth 5|Set-Content -LiteralPath (Join-Path $dir 'before.json') -Encoding utf8
 $timer=[Diagnostics.Stopwatch]::StartNew()
 $after=Invoke-FgoResultSequence -Deadline $WaitSeconds -Elapsed {$timer.Elapsed.TotalSeconds} -Read {
  $s=$ctx.session.Reader.ReadResultNavigation($envAddress)
  if($s.Status -eq 'matched'){Assert-FgoSameResult $s $before}
  $s
 } -Tap {param($action,$screen)
  if($screen.ScreenState -eq 'showEq'){Assert-FgoEquipmentRewardUncovered $repo}
  Assert-FgoFlowInputTarget $ctx
  $fresh=$ctx.session.Reader.ReadResultNavigation($envAddress);Assert-FgoSameResult $fresh $screen
  $current=Get-FgoResultAction $fresh
  if(-not $current -or $current.key -cne $action.key -or $current.kind -cne $action.kind -or $fresh.DialogWindow -cne $screen.DialogWindow){throw 'Result changed before tap'}
  if($timer.Elapsed.TotalSeconds -ge $WaitSeconds){throw 'Result deadline reached before tap'}
  $script:tapCount++
  @{step='tap-attempt';atSeconds=$timer.Elapsed.TotalSeconds;action=$action}|ConvertTo-Json -Compress|Add-Content -LiteralPath (Join-Path $dir 'events.jsonl') -Encoding utf8
  Send-FgoFlowTap $ctx $action.x $action.y
  if($screen.ScreenState -ceq 'showEq'){
   $closed=Complete-FgoEquipmentRewardDetail $repo $screen
   @{step='equipment-detail-closed';atSeconds=$timer.Elapsed.TotalSeconds;data=$closed}|ConvertTo-Json -Depth 5 -Compress|Add-Content -LiteralPath (Join-Path $dir 'events.jsonl') -Encoding utf8
  }
 } -Record {param($name,$data)
  @{step=$name;atSeconds=$timer.Elapsed.TotalSeconds;data=$data}|ConvertTo-Json -Depth 8 -Compress|Add-Content -LiteralPath (Join-Path $dir 'events.jsonl') -Encoding utf8
 }
 Assert-FgoAutomationProcess $ctx;Save-FgoAutomationMetadata $ctx
 $result=@{status='completed';battleId=$before.BattleId;finalScreenState=$after.ScreenState;tapCount=$tapCount;evidence=$dir}
 $result|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $dir 'result.json') -Encoding utf8
 $result|ConvertTo-Json
}catch{
 $result=@{status='stopped';reason=$_.Exception.GetBaseException().Message;tapCount=$tapCount;evidence=$dir}
 if($dir){$result|ConvertTo-Json|Set-Content -LiteralPath (Join-Path $dir 'result.json') -Encoding utf8}
 $result|ConvertTo-Json;exit 2
}finally{if($ctx){$ctx.session.Dispose()};if($locked){$mutex.ReleaseMutex()};$mutex.Dispose()}
