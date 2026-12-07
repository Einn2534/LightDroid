function Get-FgoTerritoryReleaseMessage {return "「赤坂」「日本橋」「水道橋」「等々力」「寛永寺」に`n霊地争奪戦クエストが開放されました。`nさらに「小石川」に`n新たな異傳クエストが開放されました。`n`n全ての霊地争奪戦クエストと異傳クエストを`nクリアすることで新たなメインクエストが開放されます。"}
function Read-FgoTerritoryReleaseContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[switch]$SingleRead){
 return Read-FgoTerminalNinthStoneContext $Flow $Expected $Before $CheckLimit -SingleRead:$SingleRead
}
function Assert-FgoTerritoryReleaseContextSame($Before,$After){Assert-FgoTerminalNinthStoneContextSame $Before $After}
function Assert-FgoTerritoryReleaseIntent($Saved){
 $o=$Saved.source;$b=$Saved.before;$c=$Saved.context
 if($Saved.kind -cne 'territory-release-notice' -or $Saved.target.versionCode -ne 503 -or $b.QuestId -ne 94162309 -or -not $b.Owner -or -not $b.Entity -or $b.Phase -ne 2 -or $b.ClearCount -ne 0 -or $b.ChallengeCount -ne 2 -or $b.Status -ne 0 -or $o.Owner -ne $b.Owner -or $o.Message -cne (Get-FgoTerritoryReleaseMessage) -or $o.Button.Text -cne '閉じる' -or -not $o.Button.Address -or -not $o.Button.Panel -or -not $o.Button.FullyVisible -or -not $o.Button.GeometrySupportsInput){throw 'Invalid saved territory release notice'}
 foreach($key in @('Root','ListRoot','Map','Common','Dialog','Click','Continuation','Closure','Entity','Simple','Chain','Open','MasterScope','Master','TerminalScope','Owner')){if(-not $o.$key){throw 'Territory notice lacks a saved owner'}}
 if($c.progress.Owner -ne $b.Owner -or $c.progress.QuestId -ne 94162309 -or -not $c.progress.Entity -or $c.progress.Phase -ne 3 -or $c.progress.ClearCount -ne 1 -or $c.progress.ChallengeCount -ne 3 -or $c.progress.Status -ne 0 -or $c.inventory.Owner -ne $b.Owner){throw 'Territory notice has no completed ninth act'}
 if($c.mission.Owner -ne $b.Owner -or $c.mission.EventId -ne 80632 -or $c.mission.Id -ne 80632007 -or $c.mission.Status -ne 5 -or -not $c.mission.Entity){throw 'Territory notice has no received No7 mission'}
 Assert-FgoDefenseNoticeSame $o $o
}
function Complete-FgoTerritoryReleaseNotice($Flow,$Expected,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[ValidateRange(1,90)][int]$Seconds=90){
 Assert-FgoTerritoryReleaseIntent $Saved;$o=$Saved.source
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$key -cne [string]$Flow.target.$key){throw 'Territory notice belongs to another session; no retry'}}
 $common=Resolve-FgoFlowCommonUiClass $Flow;$until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds);$stable=0
 do{
  & $CheckLimit;Assert-FgoTerritoryReleaseContextSame $Saved.context (Read-FgoTerritoryReleaseContext $Flow $Expected $Saved.before $CheckLimit)
  if($Flow.reader.TerritoryReleaseNoticeClosed(9206,80632,$common,[ulong]$o.Root,[ulong]$o.ListRoot,[ulong]$o.Map,[ulong]$o.Dialog)){
   $map=Read-FgoTerminalGrantReturnMap $Flow $Expected $o $CheckLimit
   if($map.InputEnabled -or $map.ListInputEnabled){$stable++}else{$stable=0}
  }else{$stable=0}
  if($stable -ge 2){& $Record 'territory-release-notice-confirmed' @{owner=$o.Owner;root=$o.Root;dialog=$o.Dialog;proof='owned-territory-release-notice-closed-completed-ninth-act-unchanged-inventory-and-event-return-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 250
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Territory release notice closure is unconfirmed; no retry'
}
function Invoke-FgoTerritoryReleaseNotice($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Before.QuestId -ne 94162309){return $false}
 $screen=Read-FgoEventSnapshot $Flow $CheckLimit;if(Get-FgoCommonNotice $screen){return $false}
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;$common=Resolve-FgoFlowCommonUiClass $Flow;$o=$Flow.reader.ReadTerritoryReleaseNotice(9206,80632,$common);if(-not $o){return $false}
 $c=Read-FgoTerritoryReleaseContext $Flow $Expected $Before $CheckLimit;if($o.Owner -ne $Before.Owner){throw 'Territory notice belongs to another user'}
 $saved=@{kind='territory-release-notice';source=$o;before=$Before;context=$c;target=@{}};foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$saved.target[$key]=$Flow.target.$key};Assert-FgoTerritoryReleaseIntent $saved
 $territoryFlow=$Flow;$territoryExpected=$Expected;$territoryBefore=$Before;$territorySource=$o;$territoryContext=$c;$territorySaved=$saved;$territoryLimit=$CheckLimit;$territoryRecord=$Record;$territoryCommon=$common
 $receipt=Invoke-FgoMemoryButton $Flow '閉じる' -OwnedAddress $o.Button.Address -OwnedPanel $o.Button.Panel -Preview:$Preview -SnapshotValidator {
  param($ui)& $territoryLimit
  Assert-FgoTerritoryReleaseContextSame $territoryContext (Read-FgoTerritoryReleaseContext $territoryFlow $territoryExpected $territoryBefore $territoryLimit -SingleRead)
  $freshTerritory=$territoryFlow.reader.ReadTerritoryReleaseNotice(9206,80632,$territoryCommon);Assert-FgoDefenseNoticeSame $territorySource $freshTerritory
  return $ui.Scene -ceq 'TerminalSceneComponent' -and $ui.SceneState -ceq 'Idle' -and -not $ui.SceneChanging -and $ui.SceneRoot -eq $territorySource.Root
 } -BeforeSend {& $territoryLimit;Assert-FgoFlowInputTarget $territoryFlow;& $territoryLimit;& $territoryRecord 'territory-release-notice-input-attempt' $territorySaved}
 if($Preview){return @{inputSent=0;status='preview';saved=$saved;receipt=$receipt}}
 Complete-FgoTerritoryReleaseNotice $Flow $Expected $saved $CheckLimit $Record;return $true
}
