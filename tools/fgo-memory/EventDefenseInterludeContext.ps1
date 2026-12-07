function Read-FgoCompletedDefenseInterludeContext($Flow,$Expected,$Before,[scriptblock]$CheckLimit={},[switch]$SingleRead){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget($Expected.warId,$Expected.eventId)) $Expected
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632 -or $Before.QuestId -ne 94162404 -or -not $Before.Owner -or $Before.Phase -ne 1 -or $Before.ClearCount -ne 0 -or $Before.ChallengeCount -ne 1 -or $Before.Status -ne 0){throw 'Completed defense interlude has no saved final interlude phase'}
 $profile=$Flow.reader.ReadFirstDefenseGroupProfile(9206,80632)
 $progress=if($SingleRead){$Flow.reader.ReadEventProgress(94162404)}else{Read-FgoEventProgress $Flow 94162404 $CheckLimit};$defenses=@()
 foreach($id in @(94162500,94162501)){$d=if($SingleRead){$Flow.reader.ReadEventProgress($id)}else{Read-FgoEventProgress $Flow $id $CheckLimit};$defenses+=,$d}
 $inventory=$Flow.reader.ReadSilverApInventory();$context=@{profile=$profile;progress=$progress;defenses=$defenses;inventory=$inventory};Assert-FgoCompletedDefenseInterludeProgress $context $Before.Owner;return $context
}
function Assert-FgoCompletedDefenseInterludeContextSame($Before,$After){
 Assert-FgoRequiredDefenseProfileSame $Before.profile $After.profile
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.progress.$key -ne $After.progress.$key){throw 'Completed defense interlude completion changed'}}
 for($i=0;$i -lt 2;$i++){foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.defenses[$i].$key -ne $After.defenses[$i].$key){throw 'Completed defense interlude prerequisite changed'}}}
 foreach($key in @('Owner','Silver','Gold','Bronze','BlueBronze','Stone')){if($Before.inventory.$key -ne $After.inventory.$key){throw 'Completed defense interlude protected inventory changed'}}
}
function Assert-FgoCompletedDefenseInterludeProgress($Context,$Owner){
 $p=$Context.progress
 if(-not $Owner -or $Context.profile.GroupId -ne 94162301 -or $Context.profile.Target -ne 2 -or $Context.profile.GateQuestId -ne 94162404 -or $Context.inventory.Owner -ne $Owner -or $p.Owner -ne $Owner -or $p.QuestId -ne 94162404 -or $p.Phase -ne 2 -or $p.ClearCount -ne 1 -or $p.ChallengeCount -ne 2 -or $p.Status -ne 0 -or -not $p.Entity -or @($Context.defenses).Count -ne 2){throw 'Completed defense interlude lacks its owned interlude completion'}
 foreach($id in @(94162500,94162501)){$ds=@($Context.defenses|Where-Object QuestId -eq $id);if($ds.Count -ne 1 -or $ds[0].Owner -ne $Owner -or $ds[0].Phase -ne 1 -or $ds[0].ClearCount -ne 1 -or $ds[0].ChallengeCount -ne 1 -or $ds[0].Status -ne 0 -or -not $ds[0].Entity){throw 'Completed defense interlude has another prerequisite defense pair'}}
}
