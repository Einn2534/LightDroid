#requires -Version 7
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'tools/fgo-memory/Start-FgoAutomationSession.ps1')
$timer=[Diagnostics.Stopwatch]::StartNew();$context=$null
try{
 $context=New-FgoAutomationContext $repo;$initial=$timer.Elapsed.TotalMilliseconds;$reads=@()
 for($i=0;$i -lt 10;$i++){$start=$timer.Elapsed.TotalMilliseconds;$null=$context.session.Reader.ReadControl($context.environment);$reads+=$timer.Elapsed.TotalMilliseconds-$start}
 $start=$timer.Elapsed.TotalMilliseconds;$battle=$context.session.Reader.ReadParty([uint64[]]@($context.environment),$true,$false);$partyMs=$timer.Elapsed.TotalMilliseconds-$start
 $start=$timer.Elapsed.TotalMilliseconds;Assert-FgoAutomationProcess $context;$guardMs=$timer.Elapsed.TotalMilliseconds-$start
 Save-FgoAutomationMetadata $context
 @{status='measured';initializationMs=[Math]::Round($initial,1);controlReadAverageMs=[Math]::Round(($reads|Measure-Object -Average).Average,2);partyReadMs=[Math]::Round($partyMs,2);processGuardMs=[Math]::Round($guardMs,2);metadataClasses=$context.session.MetadataClasses;control=$context.control;battle=(ConvertTo-FgoAutomationBattle $battle $context)}|ConvertTo-Json -Depth 8
}finally{if($context){$context.session.Dispose()}}
