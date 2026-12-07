function Test-FgoTransientSupportReadFailure($Result){
 return $Result.status -ceq 'unavailable' -and
  $Result.reason -cmatch '^Exception calling "ReadCandidates" with "[23]" argument\(s\): "No active support selection screen\. Invalid support read range"$'
}
function Wait-FgoSupportReady {
 param([Parameter(Mandatory)][scriptblock]$Probe,[Parameter(Mandatory)][scriptblock]$CheckLimit,
  [scriptblock]$OnTransient,[ValidateRange(1,1800)][int]$ReadinessTimeoutSeconds=60,
  [ValidateRange(0,60000)][int]$PollMilliseconds=600)
 $until=[DateTimeOffset]::UtcNow.AddSeconds($ReadinessTimeoutSeconds)
 do {
  & $CheckLimit
  $result=& $Probe
  if($result.status -ceq 'matched'){return $result}
  if(-not (Test-FgoTransientSupportReadFailure $result)){throw "Support read stopped: $($result.reason)"}
  if($OnTransient){$null=& $OnTransient $result}
  if([DateTimeOffset]::UtcNow -ge $until){break}
  Start-Sleep -Milliseconds $PollMilliseconds
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw "Support screen did not become readable within ${ReadinessTimeoutSeconds}s"
}
function Test-FgoTransientBattleReceiptFailure($Result){
 return $Result.status -ceq 'unavailable' -and $Result.reason -cin @(
  'Pointer outside supported user address space',
  'Current battle discovery is unavailable'
 )
}
function Wait-FgoBattleSupportReceipt {
 param([Parameter(Mandatory)][scriptblock]$Probe,[scriptblock]$OnTransient,
  [ValidateRange(1,1800)][int]$ReadinessTimeoutSeconds=60,
  [ValidateRange(0,60000)][int]$PollMilliseconds=600)
 $until=[DateTimeOffset]::UtcNow.AddSeconds($ReadinessTimeoutSeconds)
 do {
  $result=& $Probe
  if($result.status -ceq 'battle-receipt'){return $result}
  if(-not (Test-FgoTransientBattleReceiptFailure $result)){throw "遷移先のサポート確認に失敗しました: $($result.reason)"}
  if($OnTransient){$null=& $OnTransient $result}
  if([DateTimeOffset]::UtcNow -ge $until){break}
  Start-Sleep -Milliseconds $PollMilliseconds
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw "遷移先のサポート確認が${ReadinessTimeoutSeconds}秒以内に完了しませんでした"
}
