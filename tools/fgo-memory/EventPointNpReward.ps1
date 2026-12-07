function Assert-FgoPointNpNoticeSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Point NP notice disappeared'}
 foreach($key in @('Root','ListRoot','Map','Action','Manager','Machine','State','End','EndTarget','CommonClass','Common','Dialog','Click','Owner','Title','Message')){if($Before.$key -cne $After.$key){throw "Point NP notice source changed: $key"}}
 foreach($key in @('Address','Panel','Text','Type','PanelDepth')){if($Before.Button.$key -cne $After.Button.$key){throw 'Point NP close button changed'}}
 foreach($key in @('X','Y')){if([Math]::Abs($Before.Button.$key-$After.Button.$key) -gt 0.5){throw 'Point NP close button moved'}}
}
function Assert-FgoPointNpNoticeIntent($Saved){
 if($Saved.kind -cne 'np-notice' -or $Saved.before.QuestId -ne 94164005 -or $Saved.before.Owner -ne $Saved.source.Owner -or -not $Saved.source.Owner -or $Saved.before.Phase -ne 2 -or $Saved.before.ClearCount -ne 1 -or $Saved.before.ChallengeCount -ne 2 -or $Saved.before.Status -ne 0 -or -not $Saved.source.CommonClass -or -not $Saved.source.Dialog -or -not $Saved.source.Action -or -not $Saved.source.Button.Address -or -not $Saved.source.Button.Panel){throw 'Saved point NP notice has no completed fifth-main owner'}
}
function Assert-FgoPointNpNoticeUnchanged($Flow,$Saved,[scriptblock]$CheckLimit={}){
 $p=Read-FgoEventProgress $Flow 94164005 $CheckLimit
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($p.$key -ne $Saved.before.$key){throw 'Point NP notice quest context changed'}}
 $now=$Flow.reader.ReadSilverApInventory()
 foreach($key in @('Owner','MaxAp','CarryAp','RecoverAt')){if($now.$key -ne $Saved.inventory.$key){throw 'Point NP notice AP or resource owner changed'}}
 foreach($key in @('Silver','Gold','Bronze','BlueBronze','Stone')){if($now.$key -lt $Saved.inventory.$key){throw 'Point NP notice protected resource decreased'}}
}
function Invoke-FgoPointNpNotice {
 param($Flow,$Settings,[scriptblock]$CheckLimit={},[scriptblock]$Record)
 & $CheckLimit;Assert-FgoPointMapRuntime $Flow $Settings
 $npInventory=$Flow.reader.ReadSilverApInventory();$npCommon=Resolve-FgoFlowCommonUiClass $Flow
 $npNotice=$Flow.reader.ReadPointNpNotice505([ulong]$npInventory.Owner,[ulong]$npCommon)
 if(-not $npNotice){return $false}
 $npSaved=@{kind='np-notice';warId=9208;eventId=80639;source=$npNotice;before=(Read-FgoEventProgress $Flow 94164005 $CheckLimit);inventory=$npInventory;processIdentity=(Get-FgoEventStoryProcessIdentity $Flow.target)}
 Assert-FgoPointNpNoticeIntent $npSaved;Assert-FgoPointNpNoticeUnchanged $Flow $npSaved $CheckLimit
 $npFlow=$Flow;$npSettings=$Settings;$npLimit=$CheckLimit;$npRecord=$Record
 $null=Invoke-FgoMemoryButton $Flow '閉じる' -RequiredText $npNotice.Title -OwnedAddress $npNotice.Button.Address -OwnedPanel $npNotice.Button.Panel -SnapshotValidator {
  param($npUi)& $npLimit;Assert-FgoPointMapRuntime $npFlow $npSettings
  $npFresh=$npFlow.reader.ReadPointNpNotice505([ulong]$npInventory.Owner,[ulong]$npCommon);Assert-FgoPointNpNoticeSame $npNotice $npFresh;Assert-FgoPointNpNoticeUnchanged $npFlow $npSaved $npLimit
  return -not $npUi.SceneChanging -and $npUi.Scene -ceq 'TerminalSceneComponent' -and $npUi.SceneState -ceq 'Idle' -and $npUi.SceneRoot -eq $npFresh.Root
 } -BeforeSend {& $npLimit;& $npRecord 'point-map-input-attempt' $npSaved}
 Complete-FgoPointMapPending $Flow $Settings $npSaved $CheckLimit $Record
 return $true
}
