# The second-stage map can load beyond the ordinary 30-second deadline.
# Only an owned, unstarted Kanda loading header receives extra read-only time.
function Get-FgoSecondStageLoadWait($Context,$Map){
 if($Context.target.versionCode -ne 503 -or $Map.WarId -ne 9206 -or $Map.EventId -ne 80632 -or $Map.MapId -ne 9207 -or $Map.State -cnotin @('Wait for TexLoad','Map2D Mark Create') -or $Map.InputEnabled -or $Map.ListInputEnabled){return $null}
 foreach($key in @('Root','ListRoot','Map','Fsm')){if([ulong]$Map.$key -lt 4096 -or [ulong]$Map.$key -ge 0x800000000000){throw 'Invalid second-stage loading owner'}}
 $p=$Context.reader.ReadEventProgress(94163006)
 if($p.QuestId -ne 94163006 -or -not $p.Owner -or $p.Phase -ne 0 -or $p.ClearCount -ne 0 -or $p.ChallengeCount -ne 0 -or $p.Status -ne 0 -or $p.Entity -ne 0){return $null}
 return @{seconds=300;Root=$Map.Root;ListRoot=$Map.ListRoot;Map=$Map.Map;Fsm=$Map.Fsm;WarId=9206;EventId=80632;MapId=9207;progress=$p}
}
function Assert-FgoSecondStageLoadWaitSame($Context,$Map,$Wait){
 foreach($key in @('Root','ListRoot','Map','Fsm','WarId','EventId','MapId')){if($Map.$key -ne $Wait.$key){throw 'Second-stage loading returned to another map owner'}}
 $p=$Context.reader.ReadEventProgress(94163006)
 foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status','Entity')){if($p.$key -ne $Wait.progress.$key){throw 'Kanda progress changed while waiting for map load'}}
}
