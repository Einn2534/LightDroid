. (Join-Path $PSScriptRoot 'EventDefenseInterludeContext.ps1')
function Get-FgoDefenseLaterMessage {return "「浅草」「川崎大師」「六郷大橋」に`n新たな迎撃戦クエストが開放されました。`n`n「浅草」には迎撃戦クエストが2つあり、`nそのうちどちらか1つと、`n「川崎大師」と「六郷大橋」の`nどちらか1つをクリアすることで`n新たなメインクエストが開放されます。"}
function Read-FgoDefenseLaterNoticeContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[switch]$SingleRead){
 $c=Read-FgoCompletedDefenseInterludeContext $Flow $Expected $Before $CheckLimit -SingleRead:$SingleRead
 Assert-FgoCompletedDefenseInterludeProgress $c $Before.Owner;return $c
}
function Assert-FgoDefenseLaterProgress($Context,$Owner){Assert-FgoCompletedDefenseInterludeProgress $Context $Owner}
function Assert-FgoDefenseLaterNoticeContextSame($Before,$After){Assert-FgoCompletedDefenseInterludeContextSame $Before $After}
function Assert-FgoDefenseLaterNoticeIntent($Saved){
 $o=$Saved.source;$b=$Saved.before;$c=$Saved.context
 if($Saved.kind -cne 'defense-later-release-notice' -or $Saved.target.versionCode -ne 503 -or $b.QuestId -ne 94162404 -or -not $b.Owner -or $b.Phase -ne 1 -or $b.ClearCount -ne 0 -or $b.ChallengeCount -ne 1 -or $b.Status -ne 0 -or $o.Owner -ne $b.Owner -or $o.Message -cne (Get-FgoDefenseLaterMessage) -or $o.Button.Text -cne '閉じる' -or -not $o.Button.FullyVisible -or -not $o.Button.GeometrySupportsInput){throw 'Invalid saved defense notice input'}
 foreach($key in @('Root','ListRoot','Map','Common','Dialog','Click','Continuation','Closure','Entity','Simple','Chain','Open','MasterScope','Master','TerminalScope','Owner')){if(-not $o.$key){throw 'Defense notice lacks a saved owner'}}
 Assert-FgoDefenseLaterProgress $c $b.Owner
 if($c.inventory.Owner -ne $b.Owner){throw 'Saved completion notice inventory owner changed'}

}
function Complete-FgoDefenseLaterNotice($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90){
 Assert-FgoDefenseLaterNoticeIntent $Saved;$o=$Saved.source
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Defense notice belongs to another session; no retry'}}
 $common=Resolve-FgoFlowCommonUiClass $Flow;$until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0
 do{
  & $CheckLimit;Assert-FgoDefenseLaterNoticeContextSame $Saved.context (Read-FgoDefenseLaterNoticeContext $Flow $Expected $Saved.before $CheckLimit)
  if($Flow.reader.DefenseLaterReleaseNoticeClosed(9206,80632,$common,[ulong]$o.Root,[ulong]$o.ListRoot,[ulong]$o.Map,[ulong]$o.Dialog)){
   $map=Read-FgoTerminalGrantReturnMap $Flow $Expected $o $CheckLimit
   if($map.InputEnabled -or $map.ListInputEnabled){$stable++}else{$stable=0}
  }else{$stable=0}
  if($stable -ge 2){& $Record 'defense-later-release-notice-confirmed' @{owner=$o.Owner;root=$o.Root;dialog=$o.Dialog;proof='same-owned-later-defense-release-notice-closed-and-completed-interlude-and-unchanged-resources-and-event-return-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Defense notice closure is unconfirmed; no retry'
}
function Invoke-FgoDefenseLaterNotice($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Before.QuestId -ne 94162404){return $false}
 $noticeScreen=Read-FgoEventSnapshot $Flow $CheckLimit;if(Get-FgoCommonNotice $noticeScreen){return $false}
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;$common=Resolve-FgoFlowCommonUiClass $Flow;$o=$Flow.reader.ReadDefenseLaterReleaseNotice(9206,80632,$common);if(-not $o){return $false}
 $c=Read-FgoDefenseLaterNoticeContext $Flow $Expected $Before $CheckLimit;if($o.Owner -ne $Before.Owner){throw 'Defense notice belongs to another user'}
 $saved=@{kind='defense-later-release-notice';source=$o;before=$Before;context=$c;target=@{}};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$saved.target[$key]=$Flow.target.$key};Assert-FgoDefenseLaterNoticeIntent $saved
 $defenseFlow=$Flow;$defenseExpected=$Expected;$defenseBefore=$Before;$defenseSource=$o;$defenseContext=$c;$defenseSaved=$saved;$defenseLimit=$CheckLimit;$defenseRecord=$Record;$defenseCommon=$common
 $receipt=Invoke-FgoMemoryButton $Flow '閉じる' -OwnedAddress $o.Button.Address -OwnedPanel $o.Button.Panel -Preview:$Preview -SnapshotValidator {
  param($ui)& $defenseLimit
  Assert-FgoDefenseLaterNoticeContextSame $defenseContext (Read-FgoDefenseLaterNoticeContext $defenseFlow $defenseExpected $defenseBefore $defenseLimit -SingleRead)
  $freshDefense=$defenseFlow.reader.ReadDefenseLaterReleaseNotice(9206,80632,$defenseCommon);Assert-FgoDefenseNoticeSame $defenseSource $freshDefense
  return $ui.Scene -ceq 'TerminalSceneComponent' -and $ui.SceneState -ceq 'Idle' -and -not $ui.SceneChanging -and $ui.SceneRoot -eq $defenseSource.Root
 } -BeforeSend {& $defenseLimit;Assert-FgoFlowInputTarget $defenseFlow;& $defenseLimit;& $defenseRecord 'defense-later-release-notice-input-attempt' $defenseSaved}
 if($Preview){return @{inputSent=0;status='preview';saved=$saved;receipt=$receipt}}
 Complete-FgoDefenseLaterNotice $Flow $Expected $saved $CheckLimit $Record;return $true
}



