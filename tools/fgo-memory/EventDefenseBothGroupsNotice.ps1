function Get-FgoDefenseBothGroupsMessage {return "「浅草」の迎撃戦クエスト1つと、`n「川崎大師」と「六郷大橋」のどちらかの`n迎撃戦クエスト1つをクリアしたことにより`n新たなメインクエストが開放されました。`n`n※残りの迎撃戦クエストはメインクエストを`n進めても消滅しません。`nいつでも挑戦が可能です。"}
function Read-FgoDefenseBothGroupsNoticeContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[switch]$SingleRead){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow
 if($Before.QuestId -ne 94162506 -or -not $Before.Owner -or $Before.Phase -ne 0 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 0 -or $Before.Status -ne 0){throw 'Defense completion notice has no saved second first-clear context'}
 $c=Read-FgoLaterDefenseContext $Flow $Expected $CheckLimit -SingleRead:$SingleRead
 Assert-FgoDefenseBothGroupsProgress $c $Before.Owner
 $i=$Flow.reader.ReadSilverApInventory();if($i.Owner -ne $Before.Owner){throw 'Defense completion protected inventory owner changed'}
 return @{defense=$c;inventory=$i}
}
function Assert-FgoDefenseBothGroupsProgress($Context,$Owner){
 Assert-FgoLaterDefenseContext $Context
 if($Context.owner -ne $Owner -or $Context.count -ne 2 -or ($Context.counts -join '/') -cne '1/1'){throw 'Both-group notice lacks one distinct clear per group'}
 foreach($id in @(94162504,94162506)){$v=@($Context.progress|Where-Object QuestId -eq $id)[0];if($v.Phase -ne 1 -or $v.ClearCount -ne 1 -or $v.ChallengeCount -ne 1 -or $v.Status -ne 0){throw 'Both-group notice has another completed pair'}}
 foreach($id in @(94162505,94162507)){$v=@($Context.progress|Where-Object QuestId -eq $id)[0];if($v.Phase -ne 0 -or $v.ClearCount -ne 0 -or $v.ChallengeCount -ne 0 -or $v.Status -ne 0){throw 'An unnecessary later defense changed'}}
}
function Assert-FgoDefenseBothGroupsNoticeContextSame($Before,$After){
 Assert-FgoLaterDefenseContextSame $Before.defense $After.defense
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone')){if($Before.inventory.$key -ne $After.inventory.$key){throw 'Defense completion protected inventory changed'}}
}
function Assert-FgoDefenseBothGroupsNoticeIntent($Saved){
 $o=$Saved.source;$b=$Saved.before;$c=$Saved.context
 if($Saved.kind -cne 'defense-both-groups-notice' -or $Saved.target.versionCode -ne 503 -or $b.QuestId -ne 94162506 -or -not $b.Owner -or $b.Phase -ne 0 -or $b.ClearCount -ne 0 -or $b.ChallengeCount -ne 0 -or $b.Status -ne 0 -or $o.Owner -ne $b.Owner -or $o.Message -cne (Get-FgoDefenseBothGroupsMessage) -or $o.Button.Text -cne '閉じる' -or -not $o.Button.FullyVisible -or -not $o.Button.GeometrySupportsInput){throw 'Invalid saved defense notice input'}
 foreach($key in @('Root','ListRoot','Map','Common','Dialog','Click','Continuation','Closure','Entity','Simple','Chain','Open','MasterScope','Master','TerminalScope','Owner')){if(-not $o.$key){throw 'Defense notice lacks a saved owner'}}
 Assert-FgoDefenseBothGroupsProgress $c.defense $b.Owner
 if($c.inventory.Owner -ne $b.Owner){throw 'Saved completion notice inventory owner changed'}

}
function Complete-FgoDefenseBothGroupsNotice($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90){
 Assert-FgoDefenseBothGroupsNoticeIntent $Saved;$o=$Saved.source
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Defense notice belongs to another session; no retry'}}
 $common=Resolve-FgoFlowCommonUiClass $Flow;$until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0
 do{
  & $CheckLimit;Assert-FgoDefenseBothGroupsNoticeContextSame $Saved.context (Read-FgoDefenseBothGroupsNoticeContext $Flow $Expected $Saved.before $CheckLimit)
  if($Flow.reader.DefenseBothGroupsNoticeClosed(9206,80632,$common,[ulong]$o.Root,[ulong]$o.ListRoot,[ulong]$o.Map,[ulong]$o.Dialog)){
   $map=Read-FgoTerminalGrantReturnMap $Flow $Expected $o $CheckLimit
   if($map.InputEnabled -or $map.ListInputEnabled){$stable++}else{$stable=0}
  }else{$stable=0}
  if($stable -ge 2){& $Record 'defense-both-groups-notice-confirmed' @{owner=$o.Owner;root=$o.Root;dialog=$o.Dialog;proof='same-owned-both-groups-defense-completion-notice-closed-and-unchanged-resources-and-event-return-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Defense notice closure is unconfirmed; no retry'
}
function Invoke-FgoDefenseBothGroupsNotice($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Before.QuestId -ne 94162506){return $false}
 $noticeScreen=Read-FgoEventSnapshot $Flow $CheckLimit;if(Get-FgoCommonNotice $noticeScreen){return $false}
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;$common=Resolve-FgoFlowCommonUiClass $Flow;$o=$Flow.reader.ReadDefenseBothGroupsNotice(9206,80632,$common);if(-not $o){return $false}
 $c=Read-FgoDefenseBothGroupsNoticeContext $Flow $Expected $Before $CheckLimit;if($o.Owner -ne $Before.Owner){throw 'Defense notice belongs to another user'}
 $saved=@{kind='defense-both-groups-notice';source=$o;before=$Before;context=$c;target=@{}};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$saved.target[$key]=$Flow.target.$key};Assert-FgoDefenseBothGroupsNoticeIntent $saved
 $defenseFlow=$Flow;$defenseExpected=$Expected;$defenseBefore=$Before;$defenseSource=$o;$defenseContext=$c;$defenseSaved=$saved;$defenseLimit=$CheckLimit;$defenseRecord=$Record;$defenseCommon=$common
 $receipt=Invoke-FgoMemoryButton $Flow '閉じる' -OwnedAddress $o.Button.Address -OwnedPanel $o.Button.Panel -Preview:$Preview -SnapshotValidator {
  param($ui)& $defenseLimit
  Assert-FgoDefenseBothGroupsNoticeContextSame $defenseContext (Read-FgoDefenseBothGroupsNoticeContext $defenseFlow $defenseExpected $defenseBefore $defenseLimit -SingleRead)
  $freshDefense=$defenseFlow.reader.ReadDefenseBothGroupsNotice(9206,80632,$defenseCommon);Assert-FgoDefenseNoticeSame $defenseSource $freshDefense
  return $ui.Scene -ceq 'TerminalSceneComponent' -and $ui.SceneState -ceq 'Idle' -and -not $ui.SceneChanging -and $ui.SceneRoot -eq $defenseSource.Root
 } -BeforeSend {& $defenseLimit;Assert-FgoFlowInputTarget $defenseFlow;& $defenseLimit;& $defenseRecord 'defense-both-groups-notice-input-attempt' $defenseSaved}
 if($Preview){return @{inputSent=0;status='preview';saved=$saved;receipt=$receipt}}
 Complete-FgoDefenseBothGroupsNotice $Flow $Expected $saved $CheckLimit $Record;return $true
}

