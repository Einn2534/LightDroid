#requires -Version 7
[CmdletBinding()]
param(
 [ValidateSet('Login','Lobby','QuestList','QuestConfirm','Support','Battle','Complete')][string]$StopAt='Complete',
 [ValidateRange(30,86400)][int]$TimeoutSeconds=600,
 [ValidateRange(1,1000)][int]$MaxRuns=50,
 [string[]]$SupportEquipment=@('カルデア・ティータイム','異星の神'),
 [string]$QuestName='冠位研鑽戦〔エクストラⅡ〕 水Ⅶ',
 [string]$Preset,[switch]$ShowPlan,
 [ValidateRange(0,9)][int]$StormPodThreshold=3,
 [ValidateRange(1,9)][int]$StormPodBuyCount=3,
 [switch]$SkipPodCheck,[switch]$ForceRestart,[switch]$SkipLaunch,[switch]$KeepAppOpen,[switch]$UseSilverApples,[switch]$UseGoldApples,[int]$QuestId
)
# Child readers emit UTF-8 JSON. Hidden Windows workers otherwise decode native
# stdout with the system code page, which can corrupt names and JSON quotes.
$OutputEncoding=[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent
if($UseSilverApples -and $UseGoldApples){throw 'Choose either -UseSilverApples or -UseGoldApples, not both'}
$useApRecovery=[bool]($UseSilverApples -or $UseGoldApples)
. (Join-Path $repo 'tools/fgo-memory/CoronationConfig.ps1')
$supportServant='';$supportEquipmentAnyOf=@();$supportEquipmentMinMatches=0;$battlePreset='default';$coronation=$null;$sendFriendRequests=$false
if($Preset){
 if($PSBoundParameters.ContainsKey('QuestName') -or $PSBoundParameters.ContainsKey('SupportEquipment')){throw 'A coronation preset cannot be combined with quest or support overrides'}
 $coronation=Resolve-FgoCoronationConfig $repo $Preset $QuestId
 $QuestName=$coronation.questName;$SupportEquipment=$coronation.supportEquipment
 $supportServant=$coronation.supportServant;$battlePreset=$coronation.battlePreset
 $supportEquipmentAnyOf=$coronation.supportEquipmentAnyOf;$supportEquipmentMinMatches=$coronation.supportEquipmentMinMatches
 $sendFriendRequests=$coronation.sendFriendRequests
 if(-not $PSBoundParameters.ContainsKey('SkipPodCheck')){$SkipPodCheck=$coronation.skipPodCheck}
}
$quest=if($coronation){$coronation.quest}else{Get-FgoCoronationQuest $QuestName $QuestId}
$battleSettings=Resolve-FgoFastRunConfig -Repo $repo -Preset $battlePreset
$battleReadyTimeoutSeconds=if($coronation){$coronation.battleReadyTimeoutSeconds}else{180}
if($ShowPlan){
  @{status='plan';preset=$Preset;quest=$quest;supportServant=$supportServant;supportEquipment=$SupportEquipment;supportEquipmentAnyOf=$supportEquipmentAnyOf;supportEquipmentMinMatches=$supportEquipmentMinMatches;sendFriendRequests=$sendFriendRequests;battle=$battleSettings;battleReadyTimeoutSeconds=$battleReadyTimeoutSeconds;skipPodCheck=[bool]$SkipPodCheck;maxRuns=$MaxRuns;stopAt=$StopAt;useSilverApples=[bool]$UseSilverApples;useGoldApples=[bool]$UseGoldApples;useGoldWhenSilverEmpty=[bool]$UseSilverApples}|ConvertTo-Json -Depth 8
 return
}
. (Join-Path $repo 'tools/fgo-memory/FlowRuntime.ps1')
. (Join-Path $repo 'tools/fgo-memory/FlowCommand.ps1')
. (Join-Path $repo 'tools/fgo-memory/FlowNavigation.ps1')
. (Join-Path $repo 'tools/fgo-memory/FlowTiming.ps1')
. (Join-Path $repo 'tools/fgo-memory/BattleReadyWait.ps1')
. (Join-Path $repo 'tools/fgo-memory/SupportReadyWait.ps1')
. (Join-Path $repo 'tools/fgo-memory/FlowSilverAp.ps1')
$appleReceipts=[Collections.Generic.List[object]]::new()
$recoveryArgs=@{}
if($useApRecovery){$recoveryArgs.RecoverAp={param($context,$requested,$ap)
 $context.appleReceipts=$appleReceipts
 $null=Invoke-FgoFlowSilverAp $context $requested.name $requested.id $ap.cost {Check-Limit} -SelectionReceipt $ap.selection -AllowGoldFallback:$UseSilverApples -GoldOnly:$UseGoldApples
}}
$appStart=@{status='skipped';restartRequested=[bool]($ForceRestart -or $StopAt -eq 'Complete')}
$ctx=$null;$locked=$false;$contextSaved=$false;$mutex=[Threading.Mutex]::new($false,'Local\LightDroid-FgoFlow')
$timer=[Diagnostics.Stopwatch]::StartNew();$runs=0;$reason='requested-stage';$stage='initialization';$flowFinished=$false
$cleanup=@{status='not-needed'}
$script:flowTimeoutSeconds=$TimeoutSeconds
$dir=Join-Path $repo ('artifacts/runtime/fgo-memory-flows/'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $dir -Force|Out-Null
@{preset=$Preset;quest=$quest;supportServant=$supportServant;supportEquipment=$SupportEquipment;supportEquipmentAnyOf=$supportEquipmentAnyOf;supportEquipmentMinMatches=$supportEquipmentMinMatches;sendFriendRequests=$sendFriendRequests;battle=$battleSettings;battleReadyTimeoutSeconds=$battleReadyTimeoutSeconds;skipPodCheck=[bool]$SkipPodCheck;useSilverApples=[bool]$UseSilverApples;useGoldApples=[bool]$UseGoldApples;useGoldWhenSilverEmpty=[bool]$UseSilverApples;maxRuns=$MaxRuns}|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $dir 'configuration.json') -Encoding utf8
$timing=@{timer=$timer;active=[ordered]@{};laps=[Collections.Generic.List[object]]::new();path=(Join-Path $dir 'laps.jsonl')}
function Check-Limit {if($timer.Elapsed.TotalSeconds -gt $script:flowTimeoutSeconds){throw 'Memory flow exceeded TimeoutSeconds'}}
function Child-Json([string]$File,[string[]]$Arguments,[string]$Evidence,[switch]$ReturnStopped,[switch]$ReturnUnavailable){
 Check-Limit;$raw=& (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $PSScriptRoot $File) @Arguments
 $code=$LASTEXITCODE;$raw|Set-Content -LiteralPath (Join-Path $dir $Evidence) -Encoding utf8
 if($code -ne 0 -and -not ($ReturnStopped -or $ReturnUnavailable)){
  $detail=''
  try{$failure=$raw -join "`n"|ConvertFrom-Json;if($failure.reason){$detail=' '+$failure.reason}}catch{}
  throw "$File stopped (exit $code);$detail see $Evidence. No automatic retry."
 }
 $result=$raw -join "`n"|ConvertFrom-Json
 if($code -ne 0 -and -not (($ReturnStopped -and $result.status -ceq 'stopped') -or ($ReturnUnavailable -and $result.status -ceq 'unavailable'))){throw "$File stopped (exit $code); see $Evidence. No automatic retry."}
 return $result
}
function Wait-Battle {
 $null=Wait-FgoBattleReady -ReadinessTimeoutSeconds $battleReadyTimeoutSeconds -CheckLimit {Check-Limit} -Probe {
  $check=Child-Json 'Invoke-FgoFastRun.ps1' @('-CheckRuntime') 'battle-ready.json' -ReturnStopped
  if(Test-FgoTransientBattleReadFailure $check){
   @{at=[DateTimeOffset]::Now.ToString('o');reason=$check.reason}|ConvertTo-Json -Compress|Add-Content -LiteralPath (Join-Path $dir 'battle-ready-transient.jsonl') -Encoding utf8
  }
  return $check
 }
}
function Test-ResourceStop($Snapshot){
 return (Test-FgoPodDepletedScreen $Snapshot) -or @($Snapshot.Widgets|Where-Object {$_.Type -eq 'UILabel' -and $_.CenterVisible -and $_.Text -match 'APが不足|APが足り|APを回復|ストーム・ポッド\s*が不足|ストーム・ポッド\s*が足り'}).Count -gt 0
}
function Resume-RepeatWithApRecovery {
 Exit-FgoRepeatForApRecovery $ctx $QuestName $quest.id
 Open-FgoMemoryQuest $ctx -StopAt Support -QuestName $QuestName -QuestId $quest.id -RequireQuestList @recoveryArgs
}
try{
 try{$locked=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$locked=$true};if(-not $locked){throw 'Another memory flow is running'}
 Start-FgoFlowLap $timing 'login' 'アプリ起動＆ログイン・ダイアログ解除'
 if(-not $SkipLaunch -or $ForceRestart){
  $stage='app-start';$appStart.status='starting'
  & (Join-Path $PSScriptRoot 'Start-FgoManaged.ps1') -RestartApp:$appStart.restartRequested | Out-Host
  $appStart.status='launched'
 }
 $startupRestarted=$false
 while($true){
  $stage='initialization';$startupFailure=$null
  $contextDeadline=[DateTimeOffset]::UtcNow.AddSeconds(120)
  do{
   Check-Limit
   try{$ctx=New-FgoFlowContext -Repo $repo;break}catch{
    $discoveryError=$_.Exception.GetBaseException().Message
    if(-not (Test-FgoRetryableLoginDiscoveryFailure $discoveryError)){throw}
    if([DateTimeOffset]::UtcNow -ge $contextDeadline){
     $startupFailure=$discoveryError;break
    }
    Write-Host ('[memory] Waiting for game runtime: '+$discoveryError)
    Start-Sleep -Seconds 1
   }
  }while($true)
  if($ctx){
   $ctx.eventPath=Join-Path $dir 'events.jsonl';$ctx.timing=$timing;$ctx.sendFriendRequests=$sendFriendRequests
   $stage='login'
   try{$s=Initialize-FgoMemoryLogin $ctx ([Math]::Min(180,$TimeoutSeconds))}
   catch{
    $loginError=$_.Exception.GetBaseException().Message
    $inputSent=(Test-Path -LiteralPath $ctx.eventPath) -and (Get-Item -LiteralPath $ctx.eventPath).Length -gt 0
    if(-not (Test-FgoRetryableLoginTimeout $loginError $inputSent)){throw}
    $startupFailure=$loginError
   }
  }
  if(-not $startupFailure){break}
  if($SkipLaunch -or $startupRestarted -or $timer.Elapsed.TotalSeconds -ge ($TimeoutSeconds-300)){throw $startupFailure}
  @{at=[DateTimeOffset]::Now.ToString('o');reason=$startupFailure;action='restart-emulator-once-before-farming'}|ConvertTo-Json -Compress|Add-Content -LiteralPath (Join-Path $dir 'login-recovery.jsonl') -Encoding utf8
  Write-Host '[memory] Game login stalled before farming; restarting the registered FGO emulator once.'
  if($ctx){Close-FgoFlowContext $ctx;$ctx=$null}
  $restartWait=[Math]::Min(300,[Math]::Max(0,[int][Math]::Floor($TimeoutSeconds-$timer.Elapsed.TotalSeconds-180)))
  & (Join-Path $PSScriptRoot 'Restart-FgoManagedEmulator.ps1') -WaitForMemorySeconds $restartWait | Out-Host
  $appStart.emulatorRestarted=$true
  $startupRestarted=$true
 }
 Complete-FgoFlowLap $timing 'login' -Data @{cacheDecision=$ctx.cacheDecision;guestPid=$ctx.target.guestPid;scene=$s.Scene}
 if($StopAt -ne 'Login'){
  $questId=$quest.id
  if($s.Scene -eq 'ShopRootComponent'){
   $stage='return-from-shop'
   for($back=0;$back -lt 2 -and $s.Scene -eq 'ShopRootComponent';$back++){
    $null=(Read-FgoFlowData $ctx Shop)
    Push-FgoFlowButton $ctx 'img_return_modoru' UISprite
    Start-Sleep -Milliseconds 900;$s=Read-FgoFlowSnapshot $ctx
   }
   $s=Wait-FgoFlow $ctx {param($v)$v.Scene -eq 'TerminalSceneComponent' -and $v.SceneState -eq 'Idle'}
  }
  if($s.Scene -eq 'BattleRootComponent' -and (Test-FgoFriendRequestScreen $s) -and $StopAt -in @('Support','Battle','Complete')){
   $stage='friend-request';$null=Close-FgoFriendRequest $ctx
   $s=Wait-FgoFlow $ctx {param($v)(Test-FgoFlowText $v '連続出撃') -or (Test-ResourceStop $v)}
  }
  if($s.Scene -eq 'BattleRootComponent' -and (Test-FgoFlowText $s '連続出撃') -and $StopAt -in @('Support','Battle','Complete')){
   $stage='resume-repeat';$previous=Read-FgoCurrentBattleQuest $ctx
   if($previous.QuestId -ne $questId -or $previous.Name -cne $QuestName){throw 'The pending repeat belongs to another quest'}
   $ap=Get-FgoConfirmationAp $s '連続出撃'
   if((Read-FgoFlowData $ctx Inventory).StormPods -lt 1){throw 'Insufficient storm pods for the pending repeat'}
   if(-not $ap.enough){
    if(-not $useApRecovery){throw 'Insufficient AP for the pending repeat'}
    Resume-RepeatWithApRecovery;$s=Read-FgoFlowSnapshot $ctx
   }else{
    Push-FgoFlowButton $ctx '連続出撃' UILabel '連続して同じクエストに出撃しますか'
    $s=Wait-FgoFlow $ctx {param($v)$v.Scene -eq 'FollowerRootComponent'}
   }
  }
  if($s.Scene -eq 'TerminalSceneComponent'){
   $stage='inventory'
   if(-not $SkipPodCheck -and $StopAt -in @('Support','Battle','Complete')){Invoke-FgoMemoryPodRefill $ctx $StormPodThreshold $StormPodBuyCount}
   $stage='quest-navigation';$navigationEnd=if($StopAt -in @('Lobby','QuestList','QuestConfirm')){$StopAt}else{'Support'}
   Open-FgoMemoryQuest $ctx -StopAt $navigationEnd -QuestName $QuestName -QuestId $questId @recoveryArgs
  }elseif($StopAt -in @('Lobby','QuestList','QuestConfirm')){throw 'Requested navigation stage requires the terminal'}
  if($StopAt -in @('Battle','Complete')){
   Start-FgoFlowLap $timing 'loop' '周回ループ'
   while($runs -lt $MaxRuns){
    $runKey='run-'+($runs+1)
    Check-Limit;$s=Read-FgoFlowSnapshot $ctx
    if(Test-ResourceStop $s){if(Test-FgoPodDepletedScreen $s){$null=Close-FgoPodDepletedScreen $ctx};$reason='resources-depleted';break}
    if($s.Scene -eq 'FollowerRootComponent'){
     $stage='support'
     Start-FgoFlowLap $timing ($runKey+'-support') 'サポート選択' 'loop'
     $supportArguments=Get-FgoCoronationSupportArguments $SupportEquipment $supportServant $questId $supportEquipmentAnyOf $supportEquipmentMinMatches
     Check-Limit
     $supportSearchSeconds=[int][Math]::Max(1,[Math]::Min(600,[Math]::Floor($script:flowTimeoutSeconds-$timer.Elapsed.TotalSeconds)))
     $supportArguments+=@('-SearchTimeoutSeconds',[string]$supportSearchSeconds)
     $selected=Child-Json 'Select-FgoSupport.ps1' $supportArguments "support-selected-$runs.json"
     if($selected.status -ne 'selected' -or $selected.receipt.QuestId -ne $questId){throw 'Support selection receipt is missing or belongs to another quest'}
     Write-FgoFlowEvent $ctx 'support-selected' @{questId=$questId;servantId=$selected.selected.servantId;selectionTaps=$selected.selectionTaps}
     $s=Wait-FgoFlow $ctx {param($v)$v.Scene -in @('PartyOrganizationRootComponent','BattleRootComponent') -and -not $v.SceneChanging} -SceneOnly
     Complete-FgoFlowLap $timing ($runKey+'-support')
    }
    if($s.Scene -eq 'PartyOrganizationRootComponent'){
     $stage='party';Start-FgoFlowLap $timing ($runKey+'-party') '編成確認・出撃' 'loop'
     Start-FgoMemoryParty $ctx $questId
     Complete-FgoFlowLap $timing ($runKey+'-party')
    }
    elseif($s.Scene -ne 'BattleRootComponent'){throw "Unexpected scene before battle: $($s.Scene)"}
    $stage='battle-ready';Start-FgoFlowLap $timing ($runKey+'-ready') '戦闘入力待ち・メモリ確認' 'loop';Wait-Battle
    $activeQuest=Read-FgoCurrentBattleQuest $ctx
    if($activeQuest.QuestId -ne $questId -or $activeQuest.Name -cne $QuestName){throw 'The live battle belongs to another quest'}
    Complete-FgoFlowLap $timing ($runKey+'-ready')
    if($StopAt -eq 'Battle'){break}
    $stage='battle';Check-Limit
    Start-FgoFlowLap $timing ($runKey+'-battle') '戦闘・リザルト' 'loop'
    $raw=& (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $PSScriptRoot 'Invoke-FgoFastRun.ps1') -Preset $battlePreset -MaxSeconds 240
    $code=$LASTEXITCODE;$raw|Set-Content -LiteralPath (Join-Path $dir "battle-$runs.jsonl") -Encoding utf8
    if($code -ne 0){throw "Battle stopped (exit $code); see battle-$runs.jsonl. No automatic retry."}
    Complete-FgoFlowLap $timing ($runKey+'-battle')
    $runs++;Write-FgoFlowEvent $ctx 'battle-completed' @{run=$runs;questId=$questId}
    if($runs -ge $MaxRuns){$reason='max-runs';break}
    $stage='repeat'
    $s=Wait-FgoFlow $ctx {param($v)(Test-FgoFlowText $v '連続出撃') -or (Test-FgoFriendRequestScreen $v) -or (Test-ResourceStop $v)}
    if(Test-ResourceStop $s){if(Test-FgoPodDepletedScreen $s){$null=Close-FgoPodDepletedScreen $ctx};$reason='resources-depleted';break}
    if(Test-FgoFriendRequestScreen $s){
     $null=Close-FgoFriendRequest $ctx
     $s=Wait-FgoFlow $ctx {param($v)(Test-FgoFlowText $v '連続出撃') -or (Test-ResourceStop $v)}
     if(Test-ResourceStop $s){if(Test-FgoPodDepletedScreen $s){$null=Close-FgoPodDepletedScreen $ctx};$reason='resources-depleted';break}
    }
    $inv=(Read-FgoFlowData $ctx Inventory)
    if($inv.StormPods -lt 1){$reason='storm-pods-depleted';break}
    $ap=Get-FgoConfirmationAp $s '連続出撃';Write-FgoFlowEvent $ctx 'repeat-ap' $ap
    if(-not $ap.enough){
     if(-not $useApRecovery){$reason='ap-depleted';break}
     $stage='apple-recovery';Resume-RepeatWithApRecovery
     continue
    }
    Push-FgoFlowButton $ctx '連続出撃' UILabel '連続して同じクエストに出撃しますか'
    $s=Wait-FgoFlow $ctx {param($v)$v.Scene -eq 'FollowerRootComponent' -or (Test-ResourceStop $v)}
    if(Test-ResourceStop $s){if(Test-FgoPodDepletedScreen $s){$null=Close-FgoPodDepletedScreen $ctx};$reason='resources-depleted';break}
   }
   Complete-FgoFlowLap $timing 'loop' -Data @{runs=$runs;reason=$reason}
   # A complete run with a known stopping reason has already finished farming.
   # A changed post-battle screen must not invalidate those finished runs.
   $flowFinished=($StopAt -eq 'Complete' -and $reason -in @('max-runs','ap-depleted','storm-pods-depleted','resources-depleted'))
   if($flowFinished){
    try{
     # Battle/result objects can be released during the transition back to the
     # terminal. Build a fresh read-only context before final navigation.
     $stage='refresh-context';Close-FgoFlowContext $ctx;$ctx=$null
     $ctx=New-FgoFlowContext -Repo $repo -NoCache
     $ctx.eventPath=Join-Path $dir 'events.jsonl';$ctx.timing=$timing;$ctx.sendFriendRequests=$sendFriendRequests
     $stage='return-home';Return-FgoMemoryHome $ctx
     $stage='save-context';Save-FgoFlowContext $ctx;$contextSaved=$true
     if($KeepAppOpen){$stage='background-app';$null=Background-FgoMemoryApp $ctx}else{$stage='task-kill';$null=Stop-FgoMemoryApp $ctx}
     $cleanup=@{status='completed';appDisposition=$(if($KeepAppOpen){'backgrounded'}else{'stopped'})}
    }catch{
     $cleanup=@{status='incomplete';stage=$stage;reason=$_.Exception.GetBaseException().Message}
     if($timing.active.Contains('return_home')){Complete-FgoFlowLap $timing 'return_home' 'failed' @{reason=$cleanup.reason}}
    }
   }elseif($StopAt -eq 'Complete'){
    $stage='return-home';Return-FgoMemoryHome $ctx
    $stage='save-context';Save-FgoFlowContext $ctx;$contextSaved=$true
    if($KeepAppOpen){$stage='background-app';$null=Background-FgoMemoryApp $ctx}else{$stage='task-kill';$null=Stop-FgoMemoryApp $ctx}
   }
  }
 }
 if($StopAt -eq 'Support'){
  $support=Child-Json 'Read-FgoSupport.ps1' @() 'support-final.json'
  if($support.status -ne 'matched' -or $support.questId -ne $questId){throw 'Final support screen belongs to a different or unreadable quest'}
 }
 if(-not $contextSaved -and -not $flowFinished){Save-FgoFlowContext $ctx}
 $result=@{status='completed';source='host-memory';stopAt=$StopAt;reason=$reason;runs=$runs;silverApplesUsed=@($appleReceipts|Where-Object itemId -EQ 101).Count;goldApplesUsed=@($appleReceipts|Where-Object itemId -EQ 100).Count;cleanup=$cleanup;appStart=$appStart;elapsedSeconds=[Math]::Round($timer.Elapsed.TotalSeconds,3);laps=@($timing.laps.ToArray());evidence=$dir}
 $result|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $dir 'result.json') -Encoding utf8
 $result|ConvertTo-Json -Depth 8
}catch{
 $failure=$_.Exception.GetBaseException().Message
 $unconfirmedAppleUses=@(if($ctx -and $ctx.pendingAppleUse){$ctx.pendingAppleUse})
 $failureDetails=@{reason=$failure;exception=$_.Exception.ToString();scriptStack=$_.ScriptStackTrace;stage=$stage;runs=$runs;silverApplesUsed=@($appleReceipts|Where-Object itemId -EQ 101).Count;goldApplesUsed=@($appleReceipts|Where-Object itemId -EQ 100).Count;unconfirmedAppleUses=$unconfirmedAppleUses;snapshotFailure=$(if($ctx){$ctx.lastSnapshotFailure}else{$null})}
 try{$failureDetails|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $dir 'failure-details.json') -Encoding utf8}catch{}
 foreach($key in @($timing.active.Keys)){Complete-FgoFlowLap $timing $key 'failed' @{reason=$failure}}
 $result=@{status='stopped';source='host-memory';stage=$stage;reason=$failure;runs=$runs;silverApplesUsed=@($appleReceipts|Where-Object itemId -EQ 101).Count;goldApplesUsed=@($appleReceipts|Where-Object itemId -EQ 100).Count;unconfirmedAppleUses=$unconfirmedAppleUses;appStart=$appStart;elapsedSeconds=[Math]::Round($timer.Elapsed.TotalSeconds,3);laps=@($timing.laps.ToArray());evidence=$dir}
 $result|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $dir 'result.json') -Encoding utf8
 $result|ConvertTo-Json -Depth 8;exit 2
}finally{if($ctx){Close-FgoFlowContext $ctx};if($locked){$mutex.ReleaseMutex()};$mutex.Dispose()}

