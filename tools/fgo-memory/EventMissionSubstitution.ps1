# Revival No96's notification continues the already-selected mission claim.
# It is separate from the ordinary received-reward dialog.
function Assert-FgoMission96SubstitutionSame($Before,$After){
 if(-not $Before -or -not $After){throw 'Substitution notice disappeared'}
 foreach($k in @('Root','Manager','Common','Dialog','Click','Continuation','Closure','Row','Entity','Owner','UserEntity','MissionId','EventId','Message')){if(-not $Before.$k -or $Before.$k -cne $After.$k){throw "Substitution notice changed: $k"}}
 foreach($k in @('Address','Panel','Text','Type','X','Y','Left','Top','Right','Bottom')){if($Before.Button.$k -cne $After.Button.$k){throw 'Substitution notice surface changed'}}
}
function Assert-FgoMission96SubstitutionIntent($Saved,$Mission,[ulong]$Owner){
 $s=$Saved.source
 if($Saved.kind -cne 'mission96-substitution' -or $Saved.target.versionCode -ne 503 -or $Mission.Id -ne 80632096 -or $Mission.EventId -ne 80632 -or $Mission.Number -ne 96 -or $Mission.Status -ne 3 -or $Mission.Target -ne 30 -or $Mission.Progress -ne 30 -or -not $Owner -or $s.Owner -ne $Owner -or $s.MissionId -ne $Mission.Id -or $s.EventId -ne $Mission.EventId){throw 'Invalid saved substitution mission context'}
 foreach($k in @('Root','Manager','Row','Entity')){if(-not $Mission.$k -or $s.$k -ne $Mission.$k){throw 'Substitution does not belong to the saved mission row'}}
 Assert-FgoMission96SubstitutionSame $s $s
 $body="【復刻版:盈月剣風帖】は`n復刻イベントです。`n`n過去の【盈月剣風帖】で`n『コマンドコード「窮地のお供」』`nを入手している場合、本イベントでは`n『マナプリズム 100個』`nに置き換わります。"
 if($s.Message -cne $body -or $s.Button.Type -cne 'UILabel' -or $s.Button.Text -cne '閉じる' -or -not $s.Button.FullyVisible -or -not $s.Button.GeometrySupportsInput){throw 'Substitution notice is not the registered information display'}
}
function Complete-FgoMission96Substitution($Context,$Expected,$Mission,[ulong]$Owner,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 Assert-FgoEventMapRuntime $Context;Assert-FgoMission96SubstitutionIntent $Saved $Mission $Owner
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632){throw 'Saved substitution belongs to another event'}
 foreach($k in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Saved.target.$k -cne [string]$Context.target.$k){throw 'Substitution input belongs to another session; no retry'}}
 $s=$Saved.source;$class=Resolve-FgoFlowCommonUiClass $Context;$until=[DateTimeOffset]::UtcNow.AddSeconds(90);$stable=0
 do{
  & $CheckLimit;Assert-FgoEventTarget ($Context.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  try{$ended=$Context.reader.Mission96SubstitutionEnded($Expected.warId,$Expected.eventId,$class,[ulong]$s.Root,[ulong]$s.Manager,[ulong]$s.Dialog,[ulong]$s.Entity,[ulong]$Owner,[ulong]$s.UserEntity)}catch{
   if($_.Exception.GetBaseException().Message -notin @('Flow state changed during read','Flow changed before snapshot validation')){throw}
   $stable=0;Start-Sleep -Milliseconds 300;continue
  }
  if($ended){$stable++}else{$stable=0}
  if($stable -ge 2){& $Record 'mission-substitution-confirmed' @{kind='mission96-substitution';missionId=80632096;owner=$Owner;root=$s.Root;manager=$s.Manager;row=$s.Row;proof='owned-substitution-notice-closed-and-mission-received-twice';inputSent=0};return}
  Start-Sleep -Milliseconds 300
 }while([DateTimeOffset]::UtcNow -lt $until)
 throw 'Substitution notice closure/receipt is unconfirmed; no retry'
}
function Invoke-FgoMission96Substitution($Context,$Expected,$Mission,[ulong]$Owner,$Saved,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 if($Mission.Id -ne 80632096){return $false}
 Assert-FgoEventMapRuntime $Context
 if($Saved){if($Preview){throw 'Use the read-only completion path for a saved substitution'};Complete-FgoMission96Substitution $Context $Expected $Mission $Owner $Saved $CheckLimit $Record;return $true}
 & $CheckLimit;$class=Resolve-FgoFlowCommonUiClass $Context;$s=$Context.reader.ReadMission96SubstitutionNotice($Expected.warId,$Expected.eventId,$class);if(-not $s){return $false}
 $target=@{};foreach($k in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){$target[$k]=$Context.target.$k}
 $intent=@{kind='mission96-substitution';source=$s;target=$target};Assert-FgoMission96SubstitutionIntent $intent $Mission $Owner
 $receipt=Invoke-FgoMemoryButton $Context '閉じる' -OwnedAddress $s.Button.Address -OwnedPanel $s.Button.Panel -Preview:$Preview -SnapshotValidator {
  param($v)& $CheckLimit;Assert-FgoEventTarget ($Context.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
  $fresh=$Context.reader.ReadMission96SubstitutionNotice($Expected.warId,$Expected.eventId,$class);Assert-FgoMission96SubstitutionSame $s $fresh
  return $v.Scene -ceq 'EventRewardRootComponent' -and -not $v.SceneChanging -and $v.SceneState -ceq 'Wait_Action' -and $v.SceneRoot -eq $s.Root
 } -BeforeSend {& $CheckLimit;& $Record 'mission-substitution-input-attempt' $intent}
 if($Preview){return @{inputSent=0;intent=$intent;receipt=$receipt}}
 Complete-FgoMission96Substitution $Context $Expected $Mission $Owner $intent $CheckLimit $Record;return $true
}
