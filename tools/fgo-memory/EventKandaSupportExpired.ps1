# Positive rejection reconciliation only; this module never sends game input.
function Assert-FgoKandaExpiredSupportState($State,[string]$ExpectedRun){
 if([IO.Path]::GetFullPath($State.evidence) -cne [IO.Path]::GetFullPath($ExpectedRun) -or $State.status -cne 'stopped' -or $State.reason -cne 'Event quest did not reach a recognized story, battle, or confirmed progress state' -or $State.pending -or $State.activeQuestKind -cne 'main' -or -not (Test-FgoKandaSupportEntryScope @{warId=9206;eventId=80632} $State.activeQuest)){throw 'Not the recorded Kanda expired-support stop'}
 foreach($key in $State.Keys){if($key -cmatch 'Pending$' -and $key -cne 'mapPartyStartPending' -and $State[$key]){throw 'Another pending action prevents support-expiry reconciliation'}}
 $p=$State.mapPartyStartPending
 if(-not $p -or $p.kind -cne 'map-party-start' -or $p.questId -ne 94163006 -or $p.phase -ne 1 -or $p.owner -ne 52161444 -or $p.root -ne 128343643998560 -or $p.setup -ne 128343716513792 -or $p.button.address -ne 128343986984640 -or $p.button.panel -ne 128344018799232 -or $p.button.text -cne 'buttontxt_queststart'){throw 'Different Kanda sortie intent'}
 foreach($b in @($State.before,$p.before)){
  if($b.QuestId -ne 94163006 -or $b.Owner -ne 52161444 -or $b.Phase -ne 0 -or $b.ClearCount -ne 0 -or $b.ChallengeCount -ne 0 -or $b.Status -ne 0 -or $b.Entity -ne 0){throw 'Different unstarted Kanda baseline'}
 }
 return $p
}
function Assert-FgoKandaExpiredSupportError($Ui){
 if($Ui.Status -cne 'matched' -or $Ui.Source -cne 'host-memory' -or $Ui.Scene -cne 'BattleScriptRootComponent' -or $Ui.SceneState -cne 'State 2' -or $Ui.SceneChanging -or $Ui.SceneRoot -ne 128343571405920){throw 'Missing native Kanda support rejection'}
 $panel=[ulong]128354026039040
 foreach($text in @('サポート選択エラー',"サポートキャラの選択有効期限が過ぎました。`r`n再度選択してください。",'終了')){
  if(@($Ui.Widgets|Where-Object {$_.Panel -eq $panel -and $_.PanelDepth -eq 203 -and $_.Type -ceq 'UILabel' -and $_.CenterVisible -and $_.Text -ceq $text}).Count -ne 1){throw 'Missing exact owned expired-support message'}
 }
}
function Assert-FgoKandaExpiredSupportFrame($Frame,$Before,$Inventory,$Session){
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$Frame.target.$key -cne [string]$Session.$key){throw 'Expired-support evidence belongs to another session'}}
 $u=$Frame.ui;$t=$Frame.terminal
 if($u.Status -cne 'matched' -or $u.SceneChanging -or $u.Scene -cne 'TerminalSceneComponent' -or $u.SceneState -cne 'Idle' -or -not $t.InputEnabled -or $t.SceneState -cne 'Idle' -or $u.SceneRoot -ne $t.Root -or -not $Frame.home){throw 'Kanda rejection has no ready owned terminal home'}
 if(@($u.Widgets|Where-Object {$_.CenterVisible -and $_.PanelDepth -ge 50}).Count){throw 'A login or error overlay still owns the terminal'}
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status','Entity')){if($Frame.progress.$key -ne $Before.$key){throw 'Kanda progressed; rejection cannot retire this intent'}}
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone','MaxAp','CarryAp','RecoverAt')){if($Frame.inventory.$key -ne $Inventory.$key){throw 'Resources or AP changed after rejected sortie'}}
 if($Frame.twelfth.QuestId -ne 94162313 -or $Frame.twelfth.Owner -ne $Before.Owner -or $Frame.twelfth.Phase -ne 1 -or $Frame.twelfth.ClearCount -ne 1){throw 'Previous story completion changed'}
 return "$($u.SceneManager)/$($u.SceneRoot)/$($t.ListRoot)/$($t.Manager)/$($Frame.progress.Owner)"
}
