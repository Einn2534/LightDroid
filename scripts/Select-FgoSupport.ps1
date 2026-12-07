#requires -Version 7.0
<#
.SYNOPSIS
サポートを礼装名・サーヴァント名などで絞り込み、選択する。
.EXAMPLE
.\scripts\Select-FgoSupport.ps1 -Equipment 'カルデア・ティータイム','異星の神' -Servant 'Ｕ－オルガマリー'
.EXAMPLE
.\scripts\Select-FgoSupport.ps1 -ServantId 4000100 -Preview
#>
[CmdletBinding()]
param(
 [string]$Servant,
 [ValidateRange(1,2147483647)][int]$ServantId,
 [Alias('Equip','CE')][string[]]$Equipment,
 [string[]]$EquipmentAnyOf,
 [ValidateRange(0,3)][int]$MinEquipmentMatches=0,
 [Alias('EquipId')][ValidateRange(1,2147483647)][int[]]$EquipmentId,
 [string]$MasterName,
 [ValidateRange(1,200)][int]$MinLevel=1,
 [ValidateRange(1,200)][int]$ExactLevel,
 [ValidateRange(1,5)][int]$MinNpLevel=1,
 [switch]$Mlb,
 [ValidateRange(1,2048)][int]$MatchIndex,
 [switch]$FirstAvailable,
 [switch]$UseVisibleRowScroll,
 [ValidateRange(1,2147483647)][int]$ExpectedQuestId,
 [ValidateRange(1,100)][int]$ExpectedQuestPhase,
 [ValidatePattern('^0x[0-9A-Fa-f]{1,16}$')][string]$OwnedManager,
 [ValidatePattern('^0x[0-9A-Fa-f]{1,16}$')][string]$OwnedRoot,
 [ValidateRange(0,60)][int]$MaxScrolls=40,
 [ValidateRange(0,100)][int]$MaxRefreshes=20,
 [ValidateRange(1,3600)][int]$SearchTimeoutSeconds=600,
 [switch]$Preview,
 [switch]$CaptureScreenshots,
 [switch]$AllowBattleTransitionReceipt,
 [string]$BaseUrl='http://127.0.0.1:5077'
)
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'tools/fgo-memory/SupportCommand.ps1')
. (Join-Path $repo 'tools/fgo-memory/Get-FgoMemoryTarget.ps1')
. (Join-Path $repo 'tools/fgo-memory/FlowCommand.ps1')
. (Join-Path $repo 'tools/fgo-memory/FlowRuntime.ps1')
. (Join-Path $repo 'tools/fgo-memory/FlowNavigation.ps1')
. (Join-Path $repo 'tools/fgo-memory/SupportReadyWait.ps1')
. (Join-Path $repo 'tools/fgo-memory/EventMapSupport.ps1')
$locked=$false;$mutex=$null;$dir=$null;$tapAttempts=0;$scrollAttempts=0;$matchesFound=@()
$deliveryPending=$false
$refreshAttempts=0;$failureCode='selection-stopped'
$supportReadSession=@{};$readTimings=[Collections.Generic.List[object]]::new();$selectionTimer=[Diagnostics.Stopwatch]::StartNew()
$nextRefreshSeconds=0.0;$refreshBackoffSeconds=30.0
function Check-SupportSearchLimit {
 if($selectionTimer.Elapsed.TotalSeconds -ge $SearchTimeoutSeconds){
  $script:failureCode='support-search-timeout'
  throw "サポート候補の検索が上限${SearchTimeoutSeconds}秒に達しました（一覧更新${refreshAttempts}回）。"
 }
}
function Record-SupportSearch($Snapshot){
 @{refreshes=$refreshAttempts;seconds=[Math]::Round($selectionTimer.Elapsed.TotalSeconds,3);candidates=@($Snapshot.candidates).Count;matches=$matchesFound.Count;criteria=$criteria}|ConvertTo-Json -Depth 6 -Compress|Add-Content -LiteralPath (Join-Path $dir 'search.jsonl') -Encoding utf8
}
function Wait-SupportRefreshWindow {
 while($selectionTimer.Elapsed.TotalSeconds -lt $nextRefreshSeconds){
  Check-SupportSearchLimit
  Start-Sleep -Milliseconds 250
 }
 Check-SupportSearchLimit
}
function Read-Support([switch]$Receipt,[switch]$AllowUnavailable) {
 $arguments=@{BaseUrl=$BaseUrl;AsObject=$true;ReadSession=$supportReadSession}
 if($OwnedManager){$arguments.OwnedManager=$OwnedManager;$arguments.OwnedRoot=$OwnedRoot}
 if($Receipt){$arguments.ReceiptManager=$before.managerAddress;$arguments.ReceiptRoot=$before.rootAddress}elseif(-not $Preview){$arguments.Layout=$true}
 $watch=[Diagnostics.Stopwatch]::StartNew()
 $value=& (Join-Path $PSScriptRoot 'Read-FgoSupport.ps1') @arguments
 $readTimings.Add(@{kind=$(if($Receipt){'receipt'}else{'candidates'});seconds=[Math]::Round($watch.Elapsed.TotalSeconds,3);status=$value.status;cacheDecision=$value.cacheDecision})
 if ($value.status -notin @('matched','receipt')) {
  if($AllowUnavailable -and $value.status -eq 'unavailable'){return $value}
  throw "サポートの読み取りに失敗しました: $($value.reason)"
 }
 $value
}
function Refresh-SupportList($Previous,[int]$Attempt){
 $flow=$null
 try {
  Wait-SupportRefreshWindow
  $flow=New-FgoFlowContext -Repo $repo
  Check-SupportSearchLimit
  $s=Read-FgoFlowSnapshot $flow
  if($s.Status -ne 'matched' -or $s.Scene -ne 'FollowerRootComponent' -or $s.SceneChanging){throw 'サポート更新前の画面が確認できません。'}
  $refresh=Get-FgoMemoryButton $s -Text 'buttontxt_formation_14' -Type 'UISprite' -RequiredText 'btn_bg_13'
  $null=Invoke-FgoMemoryButton $flow -Text 'buttontxt_formation_14' -Type 'UISprite' -RequiredText 'btn_bg_13' -SnapshotValidator {param($v) Check-SupportSearchLimit;return $true}
  @{attempt=$Attempt;step='refresh-requested';button=$refresh.Address}|ConvertTo-Json -Compress|Add-Content -LiteralPath (Join-Path $dir 'refresh.jsonl') -Encoding utf8
  $response=Wait-FgoFlow $flow {param($v)Check-SupportSearchLimit;(Test-FgoSupportRefreshConfirmScreen $v) -or (Test-FgoSupportRefreshCooldownScreen $v)} 20
  if(Test-FgoSupportRefreshCooldownScreen $response){
   $null=Invoke-FgoMemoryButton $flow -Text '閉じる' -RequiredText (Get-FgoSupportRefreshCooldownText) -SnapshotValidator {param($v)Check-SupportSearchLimit;Test-FgoSupportRefreshCooldownScreen $v}
   $script:refreshBackoffSeconds=[Math]::Min(120,$refreshBackoffSeconds*2)
   $script:nextRefreshSeconds=$selectionTimer.Elapsed.TotalSeconds+$refreshBackoffSeconds
   @{attempt=$Attempt;step='refresh-rate-limited';waitSeconds=$refreshBackoffSeconds}|ConvertTo-Json -Compress|Add-Content -LiteralPath (Join-Path $dir 'refresh.jsonl') -Encoding utf8
  }else{
  $message="「サポート選択」画面のメンバーリストを更新します。`nよろしいですか？"
  $null=Invoke-FgoMemoryButton $flow -Text 'はい' -RequiredText $message -SnapshotValidator {param($v) Check-SupportSearchLimit;return Test-FgoSupportRefreshConfirmScreen $v}
  @{attempt=$Attempt;step='refresh-confirmed'}|ConvertTo-Json -Compress|Add-Content -LiteralPath (Join-Path $dir 'refresh.jsonl') -Encoding utf8
   $script:refreshBackoffSeconds=30.0;$script:nextRefreshSeconds=$selectionTimer.Elapsed.TotalSeconds+$refreshBackoffSeconds
  }
 }finally{Close-FgoFlowContext $flow}
 $updated=Wait-FgoSupportReady -Probe {Read-Support -AllowUnavailable} -CheckLimit {Check-SupportSearchLimit} -ReadinessTimeoutSeconds 60
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode','managerAddress','rootAddress','questId','questPhase')){
  if([string]$Previous.$key -cne [string]$updated.$key){throw "サポート更新中に画面が変わりました: $key"}
 }
 $updated|ConvertTo-Json -Depth 9|Set-Content -LiteralPath (Join-Path $dir ("refreshed-$Attempt.json")) -Encoding utf8
 return $updated
}
function Save-Screen([string]$Name) {
 if(-not $CaptureScreenshots){return}
 $path=Join-Path $dir ($Name+'.png')
 Invoke-WebRequest "$BaseUrl/api/devices/$($before.deviceId)/screenshot" -OutFile $path -TimeoutSec 15
 $png=[IO.File]::ReadAllBytes($path)
 if ($png.Length -lt 24 -or [Convert]::ToHexString($png[0..7]) -ne '89504E470D0A1A0A' -or [Convert]::ToHexString($png[16..23]) -ne '00000500000002D0') { throw '1280x720 の画面が必要です。' }
}
function Send-Action($Action,[string]$Name) {
 Check-SupportSearchLimit
 $target=Get-FgoMemoryTarget -BaseUrl $BaseUrl
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if($target.$key -ne $before.$key){throw 'Support input target changed'}}
 Assert-FgoFlowInputTarget @{repo=$repo;target=$target;adb=(Join-Path $env:LOCALAPPDATA 'LightDroid/android-sdk/platform-tools/adb.exe')}
 Check-SupportSearchLimit
 $requestTimeout=20
 if($UseVisibleRowScroll -and $Action.kind -ceq 'swipe' -and $Action.durationMs -eq 8000){
  if($ExpectedQuestId -ne 94163006 -or $ExpectedQuestPhase -ne 1){throw 'Slow support drag requires the expected Kanda quest'}
  Assert-FgoKandaSupportScrollAction $before $Action;$requestTimeout=70
 }else{$Action.timeoutSeconds=10}
 # Record the attempt before sending: a timeout can still have delivered the input.
 $Action | ConvertTo-Json | Set-Content (Join-Path $dir ($Name+'-request.json'))
 if($Action.kind -eq 'tap'){$script:tapAttempts++}else{$script:scrollAttempts++}
 $script:deliveryPending=$true
 $body=@{target=@{deviceIds=@($before.deviceId)};action=$Action}|ConvertTo-Json -Depth 5
 $sent=@(Invoke-RestMethod "$BaseUrl/api/automation" -Method Post -ContentType application/json -Body $body -TimeoutSec $requestTimeout)
 $sent | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $dir ($Name+'-result.json'))
 if ($sent.Count -ne 1 -or $sent[0].outcome -ne 'success') { throw '操作の結果が確認できません。再送はしません。' }
 $script:deliveryPending=$false
}
function Revalidate {
 $current=Read-Support
 Assert-FgoSupportContext $before $current
 $rows=@($current.candidates | Where-Object identity -ceq $chosen.identity)
 if ($rows.Count -ne 1 -or (Get-FgoSupportFingerprint $rows[0]) -cne $fingerprint) { throw '選択予定の候補または装備が変わりました。' }
 $stillMatching=Get-FgoSupportMatches $current $criteria
 if (-not @($stillMatching | Where-Object identity -ceq $chosen.identity).Count) { throw '候補が指定条件から外れました。' }
 @{snapshot=$current;row=$rows[0]}
}
try {
 $equipmentNames=@(foreach($entry in $Equipment){foreach($part in ($entry -split ',')){if([string]::IsNullOrWhiteSpace($part)){throw '空の礼装名は指定できません。'};$part.Trim()}})
 $poolNames=@(foreach($entry in $EquipmentAnyOf){foreach($part in ($entry -split ',')){if([string]::IsNullOrWhiteSpace($part)){throw '空の礼装名は指定できません。'};$part.Trim()}})
 $equipmentPool=Resolve-FgoSupportEquipmentPool $poolNames $MinEquipmentMatches
 foreach($key in @('Servant','MasterName')) { if ($PSBoundParameters.ContainsKey($key) -and [string]::IsNullOrWhiteSpace((Get-Variable $key -ValueOnly))) { throw "空の $key は指定できません。" } }
 if (-not ($FirstAvailable -or $Servant -or $ServantId -or $equipmentNames.Count -or $EquipmentId.Count -or $equipmentPool.names.Count -or $MasterName)) { throw 'Servant / ServantId / Equipment / EquipmentId / EquipmentAnyOf / MasterName のいずれかを指定してください。' }
 if($FirstAvailable -and $MatchIndex){throw 'FirstAvailable and MatchIndex cannot be combined'}
 if([bool]$ExpectedQuestId -ne [bool]$ExpectedQuestPhase){throw 'ExpectedQuestId and ExpectedQuestPhase must be specified together'}
 if([bool]$OwnedManager -ne [bool]$OwnedRoot -or ($OwnedManager -and ($ExpectedQuestId -ne 94164108 -or $ExpectedQuestPhase -ne 1 -or
    (-not $FirstAvailable -and ($ServantId -ne 4000100 -or $ExactLevel -ne 120))))){
  throw 'Owned support location requires the exact 90++ quest and a supported selection mode'
 }
 if($UseVisibleRowScroll -and -not $ExpectedQuestId){throw 'Visible-row scrolling requires an expected event quest phase'}
 if ($Mlb -and -not ($equipmentNames.Count -or $EquipmentId.Count -or $equipmentPool.names.Count)) { throw 'Mlb は礼装の指定と組み合わせてください。' }
 $criteria=@{Servant=$Servant;ServantId=$ServantId;Equipment=$equipmentNames;EquipmentId=@($EquipmentId | Where-Object { $null -ne $_ });EquipmentAnyOf=$equipmentPool.names;MinEquipmentMatches=$equipmentPool.minimum;MasterName=$MasterName;MinLevel=$MinLevel;MinNpLevel=$MinNpLevel;Mlb=[bool]$Mlb}
 if($PSBoundParameters.ContainsKey('ExactLevel')){$criteria.ExactLevel=$ExactLevel}
 $mutex=[Threading.Mutex]::new($false,'Local\LightDroid-FgoSkill');try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true}
 if (-not $locked) { throw '別の FGO 操作が実行中です。' }
 $before=Wait-FgoSupportReady -Probe {Read-Support -AllowUnavailable} -CheckLimit {Check-SupportSearchLimit} -ReadinessTimeoutSeconds 60
 if($UseVisibleRowScroll -and $before.versionCode -ne 503){throw 'Visible-row support scrolling is verified only for build503'}
 if($ExpectedQuestId -and ($before.questId -ne $ExpectedQuestId -or $before.questPhase -ne $ExpectedQuestPhase)){throw 'Support belongs to another expected quest phase'}
 $matchesFound=Get-FgoSupportMatches $before $criteria
 if(-not $Preview){
  $dir=Join-Path $repo ('artifacts/runtime/fgo-support-actions/'+[guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Force $dir | Out-Null
  $before|ConvertTo-Json -Depth 9|Set-Content -LiteralPath (Join-Path $dir 'initial.json') -Encoding utf8
  Record-SupportSearch $before
  for($refreshAttempt=1;$matchesFound.Count -eq 0 -and $refreshAttempt -le $MaxRefreshes;$refreshAttempt++){
   Check-SupportSearchLimit
   $refreshAttempts=$refreshAttempt
   $before=Refresh-SupportList $before $refreshAttempt
   $matchesFound=Get-FgoSupportMatches $before $criteria
   Record-SupportSearch $before
  }
 }
 $choices=@(for($i=0;$i -lt $matchesFound.Count;$i++){@{matchIndex=$i+1;candidate=$matchesFound[$i]}})
 if(-not $Preview -and $matchesFound.Count -eq 0){
  $failureCode='support-no-matches'
  throw "指定条件に一致するサポート候補がありません（一覧更新${refreshAttempts}回、最終一覧$(@($before.candidates).Count)件）。サーヴァントと礼装の条件を維持して停止しました。"
 }
 if ($MatchIndex -gt $matchesFound.Count) { throw "MatchIndex が候補数 $($matchesFound.Count) を超えています。" }
 $chosen=if($FirstAvailable -and $matchesFound.Count){$matchesFound[0]}elseif($MatchIndex){$matchesFound[$MatchIndex-1]}elseif($matchesFound.Count -eq 1){$matchesFound[0]}else{$null}
 if ($Preview) { @{status='preview';matchCount=$matchesFound.Count;selected=$chosen;matches=$choices;criteria=$criteria;gameInputSent=$false} | ConvertTo-Json -Depth 9;return }
 if (-not $chosen) { @{status='ambiguous';reason='複数候補が一致しました。MasterName などで絞るか MatchIndex を指定してください。';matchCount=$matchesFound.Count;matches=$choices;gameInputSent=$false} | ConvertTo-Json -Depth 9;exit 3 }
 if (-not $chosen.identity) { throw '候補の識別情報がありません。' }
 $fingerprint=Get-FgoSupportFingerprint $chosen
 $before | ConvertTo-Json -Depth 9 | Set-Content (Join-Path $dir 'before.json')
 @{criteria=$criteria;selected=$chosen;matchIndex=$(if($MatchIndex){$MatchIndex}else{1})} | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $dir 'plan.json')
 Save-Screen 'before'
 $previousPosition=$null;$stalledScrolls=0
 while ($true) {
  $checked=Revalidate;$current=$checked.snapshot;$row=$checked.row
  if ($row.layout -and $row.layout.fullyVisible) { break }
  if ($scrollAttempts -ge $MaxScrolls) { throw 'スクロール上限に達しました。候補の選択は送信していません。' }
  $position=(@($current.candidates | Where-Object {$_.layout.fullyVisible} | ForEach-Object {"$($_.identity):$([Math]::Round($_.layout.y))"}) -join ',')
  if ($position -ceq $previousPosition) {
   $stalledScrolls++
   if($stalledScrolls -gt 1){throw 'スクロールしても表示位置が変わりませんでした。'}
  }else{$stalledScrolls=0}
  $previousPosition=$position
  if($UseVisibleRowScroll){
   $plan=Get-FgoEventMapSupportScroll $current $row;$action=$plan.action;$dragFlow=$null
   try{
    $dragFlow=New-FgoFlowContext -Repo $repo
    Assert-FgoEventMapSupportDrag $dragFlow $current $plan
    $rechecked=Revalidate
    $freshPlan=Get-FgoEventMapSupportScroll $rechecked.snapshot $rechecked.row
    if($freshPlan.anchor.identity -cne $plan.anchor.identity -or ($freshPlan.action|ConvertTo-Json -Compress) -cne ($plan.action|ConvertTo-Json -Compress)){throw 'Visible support drag changed before input'}
    Assert-FgoEventMapSupportDrag $dragFlow $rechecked.snapshot $freshPlan
   }finally{Close-FgoFlowContext $dragFlow}
  }else{$action=Get-FgoSupportScroll $current $row}
  Send-Action $action ('scroll-'+($scrollAttempts+1))
  Start-Sleep -Milliseconds 700
 }
 Save-Screen 'ready'
 # The loop's final read already verified the visible row immediately before
 # this tap. Only a requested screenshot introduces a delay requiring reread.
 if($CaptureScreenshots){$checked=Revalidate}
 $row=$checked.row
 $action=Get-FgoSupportTap $row
 if($UseVisibleRowScroll){
  $tapFlow=$null
  try{
   $tapFlow=New-FgoFlowContext -Repo $repo
   Assert-FgoEventMapSupportDrag $tapFlow $checked.snapshot @{anchor=$row;action=$action}
   $checked=Revalidate;$row=$checked.row;$freshTap=Get-FgoSupportTap $row
   if(($freshTap|ConvertTo-Json -Compress) -cne ($action|ConvertTo-Json -Compress)){throw 'Support tap moved before input'}
   Assert-FgoEventMapSupportDrag $tapFlow $checked.snapshot @{anchor=$row;action=$freshTap}
  }finally{Close-FgoFlowContext $tapFlow}
 }
 $checked.snapshot | ConvertTo-Json -Depth 9 | Set-Content (Join-Path $dir 'verified.json')
 Send-Action $action 'select'
 Start-Sleep -Milliseconds 700
 try{$after=Read-Support -Receipt}catch{
  if(-not $AllowBattleTransitionReceipt){throw}
  $transition=Wait-FgoBattleSupportReceipt -Probe {
   $raw=& (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $PSScriptRoot 'Read-FgoBattleSupportReceipt.ps1') -SelectionDirectory $dir
   $code=$LASTEXITCODE;$value=$raw|ConvertFrom-Json
   if($code -ne 0 -and $value.status -ne 'unavailable'){throw "遷移先のサポート確認に失敗しました (exit $code)"}
   return $value
  } -OnTransient {
   param($failure)
   @{at=[DateTimeOffset]::Now.ToString('o');reason=$failure.reason}|ConvertTo-Json -Compress|Add-Content -LiteralPath (Join-Path $dir 'battle-receipt-transient.jsonl') -Encoding utf8
  }
  $transition|ConvertTo-Json -Depth 7|Set-Content (Join-Path $dir 'battle-receipt.json') -Encoding utf8
  @{status='selected';selected=$row;receipt=$transition;scrolls=$scrollAttempts;selectionTaps=$tapAttempts;evidence=$dir}|ConvertTo-Json -Depth 8
  return
 }
 Assert-FgoSupportContext $before $after
 $after | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $dir 'receipt.json')
 Save-Screen 'after'
 $receipt=$after.receipt
 Assert-FgoSupportReceipt $before $row $after
 @{status='selected';selected=$row;receipt=$receipt;scrolls=$scrollAttempts;selectionTaps=$tapAttempts;evidence=$dir} | ConvertTo-Json -Depth 8
} catch {
 if ($dir) { try { Save-Screen 'stopped' } catch {} }
 @{status=$(if($tapAttempts -or $deliveryPending){'unconfirmed'}else{'not-selected'});reason=$_.Exception.Message;reasonCode=$failureCode;matchCount=$matchesFound.Count;criteria=$criteria;refreshAttempts=$refreshAttempts;selectionTapAttempts=$tapAttempts;scrollAttempts=$scrollAttempts;deliveryPending=$deliveryPending;evidence=$dir} | ConvertTo-Json -Depth 5
 exit 2
} finally {
 try {
  if($supportReadSession.metadata){$supportReadSession.metadata.Dispose()};$supportReadSession.Clear()
  if($dir){@{seconds=[Math]::Round($selectionTimer.Elapsed.TotalSeconds,3);reads=@($readTimings.ToArray());supportReaderChildProcesses=0;refreshes=$refreshAttempts;scrolls=$scrollAttempts;selectionTaps=$tapAttempts}|ConvertTo-Json -Depth 5|Set-Content -LiteralPath (Join-Path $dir 'timing.json') -Encoding utf8}
 } finally {if($locked){$mutex.ReleaseMutex()};if($mutex){$mutex.Dispose()}}
}
