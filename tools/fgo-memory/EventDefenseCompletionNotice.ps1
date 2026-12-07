function Get-FgoDefenseCompletionMessage {return "迎撃戦クエストを2つクリアしたことにより`n新たなメインクエストが開放されました。`n`n※残りの迎撃戦クエストはメインクエストを`n進めても消滅しません。`nいつでも挑戦が可能です。"}
function Read-FgoDefenseCompletionNoticeContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[switch]$SingleRead){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow
 if($Before.QuestId -ne 94162501 -or -not $Before.Owner -or $Before.Phase -ne 0 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 0 -or $Before.Status -ne 0){throw 'Defense completion notice has no saved second first-clear context'}
 $c=Read-FgoRequiredDefenseContext $Flow $Expected $CheckLimit -SingleRead:$SingleRead
 Assert-FgoDefenseCompletionProgress $c $Before.Owner
 $i=$Flow.reader.ReadSilverApInventory();if($i.Owner -ne $Before.Owner){throw 'Defense completion protected inventory owner changed'}
 return @{defense=$c;inventory=$i}
}
function Assert-FgoDefenseCompletionProgress($Context,$Owner){
 if($Context.owner -ne $Owner -or $Context.count -ne 2 -or $Context.profile.GroupId -ne 94162301 -or $Context.profile.Target -ne 2 -or @($Context.progress).Count -ne 4){throw 'Defense completion notice lacks two owned distinct clears'}
 foreach($id in @(94162500,94162501)){$p=@($Context.progress|Where-Object QuestId -eq $id);if($p.Count -ne 1 -or $p[0].Owner -ne $Owner -or $p[0].Phase -ne 1 -or $p[0].ClearCount -ne 1 -or $p[0].ChallengeCount -ne 1 -or $p[0].Status -ne 0){throw 'Defense completion notice has another completed pair'}}
 foreach($id in @(94162502,94162503)){$p=@($Context.progress|Where-Object QuestId -eq $id);if($p.Count -ne 1 -or $p[0].Owner -ne $Owner -or $p[0].Phase -ne 0 -or $p[0].ClearCount -ne 0 -or $p[0].ChallengeCount -ne 0 -or $p[0].Status -ne 0){throw 'An extra defense changed before completion notice'}}
}
function Assert-FgoDefenseCompletionNoticeContextSame($Before,$After){
 Assert-FgoRequiredDefenseContextSame $Before.defense $After.defense
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone')){if($Before.inventory.$key -ne $After.inventory.$key){throw 'Defense completion protected inventory changed'}}
}
function Assert-FgoDefenseCompletionNoticeIntent($Saved){
 $o=$Saved.source;$b=$Saved.before;$c=$Saved.context
 if($Saved.kind -cne 'defense-completion-notice' -or $Saved.target.versionCode -ne 503 -or $b.QuestId -ne 94162501 -or -not $b.Owner -or $b.Phase -ne 0 -or $b.ClearCount -ne 0 -or $b.ChallengeCount -ne 0 -or $b.Status -ne 0 -or $o.Owner -ne $b.Owner -or $o.Message -cne (Get-FgoDefenseCompletionMessage) -or $o.Button.Text -cne '閉じる' -or -not $o.Button.FullyVisible -or -not $o.Button.GeometrySupportsInput){throw 'Invalid saved defense notice input'}
 foreach($key in @('Root','ListRoot','Map','Common','Dialog','Click','Continuation','Closure','Entity','Simple','Chain','Open','MasterScope','Master','TerminalScope','Owner')){if(-not $o.$key){throw 'Defense notice lacks a saved owner'}}
 Assert-FgoDefenseCompletionProgress $c.defense $b.Owner
 if($c.inventory.Owner -ne $b.Owner){throw 'Saved completion notice inventory owner changed'}

}
function Complete-FgoDefenseCompletionNotice($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90){
 Assert-FgoDefenseCompletionNoticeIntent $Saved;$o=$Saved.source
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Defense notice belongs to another session; no retry'}}
 $common=Resolve-FgoFlowCommonUiClass $Flow;$until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0
 do{
  & $CheckLimit;Assert-FgoDefenseCompletionNoticeContextSame $Saved.context (Read-FgoDefenseCompletionNoticeContext $Flow $Expected $Saved.before $CheckLimit)
  if($Flow.reader.DefenseCompletionNoticeClosed(9206,80632,$common,[ulong]$o.Root,[ulong]$o.ListRoot,[ulong]$o.Map,[ulong]$o.Dialog)){
   $map=Read-FgoTerminalGrantReturnMap $Flow $Expected $o $CheckLimit
   if($map.InputEnabled -or $map.ListInputEnabled){$stable++}else{$stable=0}
  }else{$stable=0}
  if($stable -ge 2){& $Record 'defense-completion-notice-confirmed' @{owner=$o.Owner;root=$o.Root;dialog=$o.Dialog;proof='same-owned-two-defense-completion-notice-closed-and-unchanged-resources-and-event-return-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Defense notice closure is unconfirmed; no retry'
}
function Invoke-FgoDefenseCompletionNotice($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Before.QuestId -ne 94162501){return $false}
 $noticeScreen=Read-FgoEventSnapshot $Flow $CheckLimit;if(Get-FgoCommonNotice $noticeScreen){return $false}
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;$common=Resolve-FgoFlowCommonUiClass $Flow;$o=$Flow.reader.ReadDefenseCompletionNotice(9206,80632,$common);if(-not $o){return $false}
 $c=Read-FgoDefenseCompletionNoticeContext $Flow $Expected $Before $CheckLimit;if($o.Owner -ne $Before.Owner){throw 'Defense notice belongs to another user'}
 $saved=@{kind='defense-completion-notice';source=$o;before=$Before;context=$c;target=@{}};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$saved.target[$key]=$Flow.target.$key};Assert-FgoDefenseCompletionNoticeIntent $saved
 $defenseFlow=$Flow;$defenseExpected=$Expected;$defenseBefore=$Before;$defenseSource=$o;$defenseContext=$c;$defenseSaved=$saved;$defenseLimit=$CheckLimit;$defenseRecord=$Record;$defenseCommon=$common
 $receipt=Invoke-FgoMemoryButton $Flow '閉じる' -OwnedAddress $o.Button.Address -OwnedPanel $o.Button.Panel -Preview:$Preview -SnapshotValidator {
  param($ui)& $defenseLimit
  Assert-FgoDefenseCompletionNoticeContextSame $defenseContext (Read-FgoDefenseCompletionNoticeContext $defenseFlow $defenseExpected $defenseBefore $defenseLimit -SingleRead)
  $freshDefense=$defenseFlow.reader.ReadDefenseCompletionNotice(9206,80632,$defenseCommon);Assert-FgoDefenseNoticeSame $defenseSource $freshDefense
  return $ui.Scene -ceq 'TerminalSceneComponent' -and $ui.SceneState -ceq 'Idle' -and -not $ui.SceneChanging -and $ui.SceneRoot -eq $defenseSource.Root
 } -BeforeSend {& $defenseLimit;Assert-FgoFlowInputTarget $defenseFlow;& $defenseLimit;& $defenseRecord 'defense-completion-notice-input-attempt' $defenseSaved}
 if($Preview){return @{inputSent=0;status='preview';saved=$saved;receipt=$receipt}}
 Complete-FgoDefenseCompletionNotice $Flow $Expected $saved $CheckLimit $Record;return $true
}

