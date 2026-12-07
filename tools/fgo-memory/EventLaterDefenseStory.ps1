# A newly created map story can briefly retain the previous script identity.
# Wait by reading only; the unchanged generic proof still decides acceptance.
function Confirm-FgoLaterDefenseStoryPending {
 param($Flow,$Expected,$Quest,$Before,$Defense,$Pending,[ulong]$ScriptClass,[scriptblock]$CheckLimit={},[ValidateRange(1,60)][int]$Seconds=30)
 if($Pending.action -cne 'input-attempt' -or $Pending.data.kind -cne 'quest' -or $Pending.data.laterDefenseGroup -ne $Defense.member.GroupId -or $Pending.data.questId -ne $Quest.QuestId -or $Pending.data.phase -ne 0 -or $Quest.Phase -ne 0 -or $Defense.member.QuestId -ne $Quest.QuestId){throw 'Required defense story has no matching saved quest input'}
 foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($Before.$key -ne $Defense.before.$key){throw 'Required defense story baseline changed'}}
 $null=Get-FgoLaterDefenseQuestSelection @{WarId=9206;EventId=80632;Terminal=@{InputEnabled=$true};Quests=@($Quest)} $Expected $Defense.context $Defense.member
 $until=[DateTimeOffset]::UtcNow.AddSeconds($Seconds)
 do{
  & $CheckLimit;Assert-FgoLaterDefenseSortieNeeded $Flow $Expected $Defense $CheckLimit
  try{return Confirm-FgoEventMapQuestStoryPending $Flow $Expected $Quest $Before $Pending $ScriptClass $CheckLimit}
  catch{
   if($_.Exception.GetBaseException().Message -cne 'Map quest story belongs to another entry' -or [DateTimeOffset]::UtcNow -ge $until){throw}
   & $CheckLimit;Start-Sleep -Milliseconds 250
  }
 }while($true)
}
