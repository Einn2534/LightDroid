# Validate new-family journal entries before Main persists them.
function Update-FgoLaterDefenseJournal($EventState,$Settings,[string]$Name,$Data){
 if($Settings.navigationType -cne 'map' -or $Settings.expectedEvent.warId -ne 9206 -or $Settings.expectedEvent.eventId -ne 80632){throw 'Later defense journal belongs to another event'}
 $allowedPending=$null
 switch -CaseSensitive ($Name){
  'later-defense-route-planned'{
   Assert-FgoLaterDefenseRouteIntent $Data
   if($EventState.activeQuest -or $EventState.pending -or $EventState.laterDefenseRoute -or $EventState.requiredDefenseRoute -or $EventState.missionRouteContext){throw 'Later defense route has no unique navigation context'}
  }
  'later-defense-route-input-attempt'{
   Assert-FgoLaterDefenseRouteInput $Data $EventState.laterDefenseRoute
   if($EventState.activeQuest -or $EventState.pending){throw 'Later defense movement conflicts with a quest'}
  }
  'later-defense-route-confirmed'{
   $allowedPending='laterDefenseRoutePending';$held=$EventState.laterDefenseRoutePending
   Assert-FgoLaterDefenseRouteInput $held $EventState.laterDefenseRoute
   $proof=if($held.kind -ceq 'later-defense-map-camera'){'same-owned-later-defense-camera-direction-and-projection-twice'}else{'same-owned-later-defense-move-destination-twice'}
   if($EventState.activeQuest -or $EventState.pending -or $Data.kind -cne $held.kind -or $Data.groupId -ne $held.groupId -or $Data.questId -ne $held.questId -or $Data.proof -cne $proof -or $Data.inputSent -ne 0){throw 'Later defense movement confirmation has no matching input'}
  }
  'later-defense-quest-planned'{
   $route=$EventState.laterDefenseRoute;Assert-FgoLaterDefenseRouteIntent $route;Assert-FgoLaterDefenseSavedSortie $Data
   if($EventState.pending -or $EventState.activeQuestKind -cne 'later-defense' -or $EventState.activeQuest.QuestId -ne $route.member.QuestId -or $Data.member.QuestId -ne $route.member.QuestId){throw 'Later defense sortie has no unique route'}
   Assert-FgoLaterDefenseContextSame $route.context $Data.context
   $selected=Get-FgoLaterDefenseQuestSelection @{WarId=9206;EventId=80632;Terminal=@{InputEnabled=$true};Quests=@($EventState.activeQuest)} $Settings.expectedEvent $Data.context $Data.member
   foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Data.before.$key -ne $EventState.before.$key -or $Data.before.$key -ne $selected.before.$key){throw 'Later defense baseline changed before planning'}}
   Assert-FgoLaterDefenseSession @{target=$route.target} $Data
  }
  'later-defense-progress-confirmed'{
   $allowedPending='laterDefensePending';$held=$EventState.laterDefensePending;Assert-FgoLaterDefenseSavedSortie $held
   if($EventState.activeQuest -or $EventState.pending -or $Data.groupId -ne $held.member.GroupId -or $Data.questId -ne $held.member.QuestId -or $Data.owner -ne $held.context.owner -or $Data.count -ne $held.context.count+1 -or $Data.proof -cne 'same-owned-later-defense-single-needed-group-first-clear-twice' -or $Data.inputSent -ne 0){throw 'Later defense progress has no matching sortie'}
   Assert-FgoLaterDefenseContextSame $held.context $Data.context -ChangingQuestId $Data.questId
   $group=$Data.groupId-94162302;$v=@($Data.context.progress|Where-Object QuestId -eq $Data.questId)[0]
   if(($Data.counts -join '/') -cne ($Data.context.counts -join '/') -or $Data.context.count -ne $Data.count -or $held.context.counts[$group] -ne 0 -or $Data.counts[$group] -ne 1 -or $Data.counts[1-$group] -ne $held.context.counts[1-$group] -or $v.Phase -ne 1 -or $v.ClearCount -ne 1 -or $v.ChallengeCount -ne 1 -or $v.Status -ne 0){throw 'Later defense progress lacks its needed-group first clear'}
  }
  default{throw 'Unknown later defense journal entry'}
 }
 foreach($key in $EventState.Keys){if($key -cmatch 'Pending$' -and $key -cne $allowedPending -and $null -ne $EventState[$key]){throw 'Another pending action prevents later defense journal update'}}
 switch -CaseSensitive ($Name){
  'later-defense-route-planned'{$EventState.laterDefenseRoute=$Data}
  'later-defense-route-input-attempt'{$EventState.laterDefenseRoutePending=$Data}
  'later-defense-route-confirmed'{$EventState.laterDefenseRoutePending=$null}
  'later-defense-quest-planned'{$EventState.laterDefensePending=$Data;$EventState.laterDefenseRoute=$null}
  'later-defense-progress-confirmed'{$EventState.laterDefensePending=$null}
 }
}
