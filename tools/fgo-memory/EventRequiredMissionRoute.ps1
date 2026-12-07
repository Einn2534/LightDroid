# Dispatch the verified enemy-count objectives. Their readers and
# route validation remain separate so one mission cannot satisfy the other.
function Test-FgoRequiredMissionRouteProfile($MissionId,$QuestId,$GateId){
 if($MissionId -eq 80632008){return $QuestId -eq 94162806 -and $GateId -eq 94162311}
 return ($QuestId -eq 94162803 -and (($MissionId -eq 80632004 -and $GateId -eq 94162305) -or ($MissionId -eq 80632005 -and $GateId -eq 94162402))) -or ($MissionId -eq 80632006 -and $QuestId -eq 94162804 -and $GateId -eq 94162307) -or ($MissionId -eq 80632007 -and $QuestId -eq 94162804 -and $GateId -eq 94162309)
}
function Get-FgoRequiredMissionRouteFamily($Route){
 if(-not (Test-FgoRequiredMissionRouteProfile $Route.objective.MissionId $Route.objective.QuestId $Route.gate.QuestId)){throw 'Unsupported required mission route profile'}
 if($Route.objective.MissionId -eq 80632008){return 'King'};if($Route.objective.MissionId -eq 80632004){return 'Female'};if($Route.objective.MissionId -eq 80632006){return 'Male'};if($Route.objective.MissionId -eq 80632007){return 'Humanoid'};return 'Machine'
}
function Assert-FgoRequiredMissionRouteContext($Context,$Expected,$Route,[scriptblock]$CheckLimit={}){
 $family=Get-FgoRequiredMissionRouteFamily $Route
 & "Assert-Fgo${family}MissionRouteContext" $Context $Expected $Route $CheckLimit
}
function Open-FgoRequiredMissionQuestList($Context,$Expected,$Route,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 $family=Get-FgoRequiredMissionRouteFamily $Route
 & "Open-Fgo${family}MissionQuestList" $Context $Expected $Route $CheckLimit $Record
}
function Complete-FgoRequiredMissionRoutePending($Context,$Expected,$Route,$Pending,[scriptblock]$CheckLimit={},[scriptblock]$Record){
 $family=Get-FgoRequiredMissionRouteFamily $Route
 & "Complete-Fgo${family}MissionRoutePending" $Context $Expected $Route $Pending $CheckLimit $Record
}
