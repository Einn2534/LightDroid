# Reconcile the Kanda quest tap from its owned, unselected support destination.
# This adds no support selection, sortie or replay of the saved quest input.
function Test-FgoKandaSupportEntryScope($Expected,$Quest){
 return $Expected.warId -eq 9206 -and $Expected.eventId -eq 80632 -and $Quest.QuestId -eq 94163006 -and $Quest.WarId -eq 9206 -and $Quest.Phase -eq 0 -and $Quest.PhaseCount -eq 1 -and $Quest.Type -eq 1 -and $Quest.AfterClear -eq 1 -and $Quest.ConsumeType -eq 1 -and $Quest.Cost -eq 5 -and $Quest.Flags -eq 0
}
function Test-FgoKandaSupportEntrySceneChange($Expected,$Quest,$Pending,$Scene){
 return (Test-FgoKandaSupportEntryScope $Expected $Quest) -and $Pending.action -ceq 'input-attempt' -and $Pending.data.kind -ceq 'quest' -and $Pending.data.questId -eq 94163006 -and $Pending.data.phase -eq 0 -and $Scene.Status -ceq 'matched' -and -not $Scene.SceneChanging -and $Scene.Scene -ceq 'FollowerRootComponent' -and $Scene.SceneState -ceq 'WaitShowFriend' -and [ulong]$Scene.SceneRoot -ge 4096 -and [ulong]$Scene.SceneRoot -lt 0x800000000000
}
function Get-FgoEventSupportChildWaitSeconds($Name,$Settings,$Quest){
 # The child's bounded search allows 600 seconds. Kanda's verified slow
 # drags must not be interrupted by the legacy 240-second parent deadline.
 if($Name -ceq 'Select-FgoSupport.ps1' -and $Settings.navigationType -ceq 'map' -and (Test-FgoKandaSupportEntryScope $Settings.expectedEvent $Quest)){return 720}
 return 240
}
function Confirm-FgoKandaQuestSupportEntry($Context,$Expected,$Quest,$Before,$Pending,[scriptblock]$ReadSupport,[scriptblock]$CheckLimit={}){
 Assert-FgoEventMapRuntime $Context
 if(-not (Test-FgoKandaSupportEntryScope $Expected $Quest) -or $Pending.action -cne 'input-attempt' -or $Pending.data.kind -cne 'quest' -or $Pending.data.questId -ne 94163006 -or $Pending.data.phase -ne 0 -or $Before.QuestId -ne 94163006 -or -not $Before.Owner -or $Before.Phase -ne 0 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 0 -or $Before.Status -ne 0 -or $Before.Entity -ne 0){throw 'Kanda support entry has no unstarted quest intent'}
 $last=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit
  Assert-FgoEventTarget ($Context.reader.ReadEventTarget(9206,80632)) $Expected
  $support=& $ReadSupport
  if($support.status -cne 'matched' -or $support.state -cne 'WaitShowFriend' -or $support.questId -ne 94163006 -or $support.questPhase -ne 1 -or $support.versionCode -ne 503 -or -not @($support.candidates).Count){throw 'Kanda support destination is not ready'}
  foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$support.$key -cne [string]$Context.target.$key){throw 'Kanda support destination belongs to another session'}}
  foreach($address in @($support.rootAddress,$support.managerAddress)){if($address -notmatch '^0x[0-9A-Fa-f]+$' -or [Convert]::ToUInt64($address.Substring(2),16) -lt 4096 -or [Convert]::ToUInt64($address.Substring(2),16) -ge 0x800000000000){throw 'Invalid Kanda support owner'}}
  $root=[Convert]::ToUInt64($support.rootAddress.Substring(2),16);$manager=[Convert]::ToUInt64($support.managerAddress.Substring(2),16)
  $ui=$Context.reader.Read()
  if($ui.Status -cne 'matched' -or $ui.Scene -cne 'FollowerRootComponent' -or $ui.SceneState -cne 'WaitShowFriend' -or $ui.SceneChanging -or $ui.SceneRoot -ne $root){throw 'Kanda support scene changed'}
  $progress=$Context.reader.ReadEventProgress(94163006)
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status','Entity')){if($progress.$key -ne $Before.$key){throw 'Kanda quest progressed before support reconciliation'}}
  $signature="$root/$manager/$($progress.Owner)"
  if($last -and $last -cne $signature){throw 'Kanda support owner changed between confirmations'};$last=$signature
 }
 return @{kind='quest';questId=94163006;phase=0;owner=$Before.Owner;root=$root;manager=$manager;inputSent=0;proof='same-owned-kanda-unstarted-support-and-unchanged-progress-twice'}
}
