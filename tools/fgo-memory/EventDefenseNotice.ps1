function Get-FgoDefenseReleaseMessage {return "「御徒町」「鳥越神社」「日本橋」「増上寺」に`n迎撃戦クエストが開放されました。`n`nいずれかの迎撃戦クエストを2つクリアすることで`n新たなメインクエストが開放されます。"}
function Read-FgoDefenseNoticeContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[switch]$SingleRead){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Before.QuestId -ne 94162307 -or -not $Before.Owner -or $Before.Phase -ne 1 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 1 -or $Before.Status -ne 0){throw 'Defense notice has no supported seventh-act context'}
 if($SingleRead){$p=$Flow.reader.ReadEventProgress(94162307);$m=$Flow.reader.ReadEventMissionProgress(80632,80632006)}
 else{$p=Read-FgoEventProgress $Flow 94162307 $CheckLimit;$m=Read-FgoEventMissionProgressReady $Flow $Expected 80632006 $CheckLimit}
 $i=$Flow.reader.ReadSilverApInventory()
 if($p.Owner -ne $Before.Owner -or $p.QuestId -ne 94162307 -or $p.Phase -ne 2 -or $p.ClearCount -ne 1 -or $p.ChallengeCount -ne 2 -or $p.Status -ne 0 -or $i.Owner -ne $Before.Owner){throw 'Defense notice completion or user changed'}
 Assert-FgoMissionReceived $m $Expected 80632006 $Before.Owner
 return @{progress=$p;mission=$m;inventory=$i}
}
function Assert-FgoDefenseNoticeContextSame($Before,$After){
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status','Entity')){if($Before.progress.$key -ne $After.progress.$key){throw 'Defense notice quest context changed'}}
 foreach($key in @('Id','EventId','Owner','Status','Entity')){if($Before.mission.$key -ne $After.mission.$key){throw 'Defense notice mission context changed'}}
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone')){if($Before.inventory.$key -ne $After.inventory.$key){throw 'Defense notice protected inventory changed'}}
}
function Assert-FgoDefenseNoticeSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Defense notice disappeared before input'}
 foreach($key in @('Root','ListRoot','Map','Common','Dialog','Click','Continuation','Closure','Entity','Simple','Chain','Open','MasterScope','Master','TerminalScope','Owner','Message')){if($Before.$key -cne $After.$key){throw "Defense notice changed: $key"}}
 foreach($key in @('Address','Panel','Text','X','Y','Left','Top','Right','Bottom')){if($Before.Button.$key -cne $After.Button.$key){throw 'Defense notice close control changed'}}
}
function Assert-FgoDefenseNoticeIntent($Saved){
 $o=$Saved.source;$b=$Saved.before;$c=$Saved.context
 if($Saved.kind -cne 'defense-release-notice' -or $Saved.target.versionCode -ne 503 -or $b.QuestId -ne 94162307 -or -not $b.Owner -or $b.Phase -ne 1 -or $b.ClearCount -ne 0 -or $b.ChallengeCount -ne 1 -or $b.Status -ne 0 -or $o.Owner -ne $b.Owner -or $o.Message -cne (Get-FgoDefenseReleaseMessage) -or $o.Button.Text -cne '閉じる' -or -not $o.Button.FullyVisible -or -not $o.Button.GeometrySupportsInput){throw 'Invalid saved defense notice input'}
 foreach($key in @('Root','ListRoot','Map','Common','Dialog','Click','Continuation','Closure','Entity','Simple','Chain','Open','MasterScope','Master','TerminalScope','Owner')){if(-not $o.$key){throw 'Defense notice lacks a saved owner'}}
 if($c.progress.Owner -ne $b.Owner -or $c.progress.QuestId -ne 94162307 -or $c.progress.Phase -ne 2 -or $c.progress.ClearCount -ne 1 -or $c.progress.ChallengeCount -ne 2 -or $c.progress.Status -ne 0 -or $c.inventory.Owner -ne $b.Owner){throw 'Saved defense notice completion changed'}
 Assert-FgoMissionReceived $c.mission @{eventId=80632} 80632006 $b.Owner
}
function Complete-FgoDefenseNotice($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90){
 Assert-FgoDefenseNoticeIntent $Saved;$o=$Saved.source
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Defense notice belongs to another session; no retry'}}
 $common=Resolve-FgoFlowCommonUiClass $Flow;$until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0
 do{
  & $CheckLimit;Assert-FgoDefenseNoticeContextSame $Saved.context (Read-FgoDefenseNoticeContext $Flow $Expected $Saved.before $CheckLimit)
  if($Flow.reader.DefenseReleaseNoticeClosed(9206,80632,$common,[ulong]$o.Root,[ulong]$o.ListRoot,[ulong]$o.Map,[ulong]$o.Dialog)){
   $map=Read-FgoTerminalGrantReturnMap $Flow $Expected $o $CheckLimit
   if($map.InputEnabled -or $map.ListInputEnabled){$stable++}else{$stable=0}
  }else{$stable=0}
  if($stable -ge 2){& $Record 'defense-notice-confirmed' @{owner=$o.Owner;root=$o.Root;dialog=$o.Dialog;proof='same-owned-defense-notice-closed-and-unchanged-resources-and-event-return-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Defense notice closure is unconfirmed; no retry'
}
function Invoke-FgoDefenseNotice($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Before.QuestId -ne 94162307){return $false}
 $noticeScreen=Read-FgoEventSnapshot $Flow $CheckLimit;if(Get-FgoCommonNotice $noticeScreen){return $false}
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;$common=Resolve-FgoFlowCommonUiClass $Flow;$o=$Flow.reader.ReadDefenseReleaseNotice(9206,80632,$common);if(-not $o){return $false}
 $c=Read-FgoDefenseNoticeContext $Flow $Expected $Before $CheckLimit;if($o.Owner -ne $Before.Owner){throw 'Defense notice belongs to another user'}
 $saved=@{kind='defense-release-notice';source=$o;before=$Before;context=$c;target=@{}};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$saved.target[$key]=$Flow.target.$key};Assert-FgoDefenseNoticeIntent $saved
 $defenseFlow=$Flow;$defenseExpected=$Expected;$defenseBefore=$Before;$defenseSource=$o;$defenseContext=$c;$defenseSaved=$saved;$defenseLimit=$CheckLimit;$defenseRecord=$Record;$defenseCommon=$common
 $receipt=Invoke-FgoMemoryButton $Flow '閉じる' -OwnedAddress $o.Button.Address -OwnedPanel $o.Button.Panel -Preview:$Preview -SnapshotValidator {
  param($ui)& $defenseLimit
  Assert-FgoDefenseNoticeContextSame $defenseContext (Read-FgoDefenseNoticeContext $defenseFlow $defenseExpected $defenseBefore $defenseLimit -SingleRead)
  $freshDefense=$defenseFlow.reader.ReadDefenseReleaseNotice(9206,80632,$defenseCommon);Assert-FgoDefenseNoticeSame $defenseSource $freshDefense
  return $ui.Scene -ceq 'TerminalSceneComponent' -and $ui.SceneState -ceq 'Idle' -and -not $ui.SceneChanging -and $ui.SceneRoot -eq $defenseSource.Root
 } -BeforeSend {& $defenseLimit;Assert-FgoFlowInputTarget $defenseFlow;& $defenseLimit;& $defenseRecord 'defense-notice-input-attempt' $defenseSaved}
 if($Preview){return @{inputSent=0;status='preview';saved=$saved;receipt=$receipt}}
 Complete-FgoDefenseNotice $Flow $Expected $saved $CheckLimit $Record;return $true
}
function Get-FgoDefenseLoginAttemptProof($Pending,$Entries,$Target){
 if($Pending.kind -cne 'common-notice' -or $Pending.noticeKind -cne 'image'){throw 'Saved notice is not the supported login image'}
 $parts=@($Pending.identity|ConvertFrom-Json);$layout=@($parts[4]|ConvertFrom-Json)
 if($parts.Count -ne 8 -or $layout.Count -ne 5 -or $parts[1] -ne $Pending.panel -or $parts[2] -ne $Pending.address -or $parts[3] -cne 'image' -or $parts[6] -cne '復刻版:盈月剣風帖開幕記念 ログインボーナス' -or $parts[7] -cne '閉じる' -or $layout[0] -ne $parts[0] -or $layout[1] -ne $parts[1] -or -not $layout[2] -or $layout[3] -cne $parts[5] -or $layout[4] -cne $parts[6]){throw 'Saved login notice identity changed'}
 $attempts=@();$grants=@();$confirmed=@()
 for($n=0;$n -lt $Entries.Count;$n++){
  $e=$Entries[$n]
  if($e.action -ceq 'common-notice-input-attempt' -and $e.data.identity -ceq $Pending.identity){$attempts+=@{index=$n;entry=$e}}
  if($e.action -ceq 'common-notice-input-confirmed' -and $e.data.identity -ceq $Pending.identity){throw 'Login notice is already confirmed in its source journal'}
  if($e.action -ceq 'terminal-seventh-stone-input-attempt'){$grants+=@{index=$n;entry=$e}}
  if($e.action -ceq 'terminal-seventh-stone-confirmed'){$confirmed+=@{index=$n;entry=$e}}
 }
 if($attempts.Count -ne 1 -or $grants.Count -ne 1 -or $confirmed.Count -ne 1 -or $grants[0].index -ge $confirmed[0].index -or $confirmed[0].index -ge $attempts[0].index){throw 'Login input has no unique ordered same-run evidence'}
 $a=$attempts[0].entry.data;$g=$grants[0].entry.data;$done=$confirmed[0].entry.data
 if($a.kind -cne $Pending.kind -or $a.noticeKind -cne $Pending.noticeKind -or $a.address -ne $Pending.address -or $a.panel -ne $Pending.panel){throw 'Saved login input differs from its journal'}
 Assert-FgoTerminalSeventhStoneIntent $g
 if($g.owner.Root -ne $parts[0] -or $done.objectId -ne 2 -or $done.count -ne 1 -or $done.owner -ne $g.owner.Owner -or $done.inputSent -ne 0 -or $done.proof -cne 'owned-stone-display-closed-unchanged-inventory-and-completed-seventh-act-return-twice'){throw 'Login input has no confirmed owned terminal context'}
 foreach($key in @('deviceId','hostPid','guestPid','guestStartTicks','versionCode')){if([string]$g.target.$key -cne [string]$Target.$key){throw 'Login input belongs to another session'}}
 if((ConvertTo-FgoTerminalRewardTimestamp $g.target.hostStartedAt) -ne (ConvertTo-FgoTerminalRewardTimestamp $Target.hostStartedAt)){throw 'Login input belongs to another emulator start'}
 return @{root=$parts[0];panel=$parts[1];address=$parts[2];image=$layout[2];owner=$g.owner.Owner}
}
function Confirm-FgoDefenseLoginSuccessor($Flow,$Expected,$Before,$Pending,[string]$Evidence,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 $runs=[IO.Path]::GetFullPath((Join-Path $Flow.repo 'artifacts/runtime/fgo-event-main/runs'))+[IO.Path]::DirectorySeparatorChar
 $path=[IO.Path]::GetFullPath($Evidence)
 if(-not $path.StartsWith($runs,[StringComparison]::OrdinalIgnoreCase)){throw 'Login evidence is outside event runs'}
 $entries=@(Get-Content -LiteralPath (Join-Path $path events.jsonl)|ForEach-Object {$_|ConvertFrom-Json -AsHashtable})
 $prior=Get-FgoDefenseLoginAttemptProof $Pending $entries $Flow.target;$last=$null;$lastContext=$null;$common=Resolve-FgoFlowCommonUiClass $Flow
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;$c=Read-FgoDefenseNoticeContext $Flow $Expected $Before $CheckLimit;$o=$Flow.reader.ReadDefenseReleaseNotice(9206,80632,$common)
  if(-not $o -or $o.Root -ne $prior.root -or $o.Owner -ne $prior.owner -or $o.Owner -ne $Before.Owner -or $o.Message -cne (Get-FgoDefenseReleaseMessage)){throw 'Login input has no exact owned defense notice successor'}
  $ui=Read-FgoEventSnapshot $Flow $CheckLimit
  if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $o.Root -or (Get-FgoCommonNotice $ui) -or @($ui.Widgets|Where-Object {$_.Address -eq $prior.image -and $_.CenterVisible}).Count){throw 'Original login image remains or successor is not stable'}
  Assert-FgoWidgetUncovered $ui $o.Button
  if($last){Assert-FgoDefenseNoticeSame $last $o;Assert-FgoDefenseNoticeContextSame $lastContext $c}
  $last=$o;$lastContext=$c;Start-Sleep -Milliseconds 250
 }
 & $Record 'common-notice-successor-confirmed' @{identity=$Pending.identity;owner=$o.Owner;root=$o.Root;source=$o;proof='same-session-logged-login-close-and-owned-defense-tutorial-successor-twice';inputSent=0}
}
