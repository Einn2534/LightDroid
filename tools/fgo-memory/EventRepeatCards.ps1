# Explicit opening skills followed by the same owned normal-card recipe each turn.
function Initialize-FgoEventRepeatCards($Settings){
 if(-not $Settings.Contains('repeatCards')){return}
 if($Settings.repeatCards -isnot [array] -or $Settings.repeatCards.Count -ne 3 -or $Settings.waves -or $Settings.autoChargeAndBuffSkills -or $Settings.expectedActors -isnot [Collections.IDictionary] -or $Settings.expectedActors.Count -lt 1){throw 'Repeated cards require three commands, expected actors and exclusive explicit skills'}
 foreach($position in $Settings.expectedActors.Keys){if($position -cnotin @('left','center','right') -or ($Settings.expectedActors[$position] -isnot [int] -and $Settings.expectedActors[$position] -isnot [long]) -or $Settings.expectedActors[$position] -le 0){throw 'Invalid repeated-card actor'}}
 $positions=@{L='left';C='center';R='right'}
 foreach($token in $Settings.repeatCards){if($token -isnot [string] -or $token -cnotmatch '^[LCR](Buster|Arts|Quick)$' -or -not $Settings.expectedActors.Contains($positions[$token.Substring(0,1)])){throw 'Repeated cards require exact owned normal-card commands'}}
 foreach($step in $Settings.skillSteps){if(-not $Settings.expectedActors.Contains($step.position) -or ($step.target -and -not $Settings.expectedActors.Contains($step.target))){throw 'Explicit opening skill has no expected actor'};$step.explicit=$true}
}
function Assert-FgoEventRepeatActors($Settings,$Battle){
 if(-not $Settings.repeatCards){return}
 foreach($position in $Settings.expectedActors.Keys){
  $actor=@($Battle.members|Where-Object position -ceq $position)
  if($actor.Count -ne 1 -or $actor[0].hp -le 0 -or $actor[0].servantId -ne $Settings.expectedActors[$position]){throw "Repeated-card actor changed: $position"}
 }
}
function Resolve-FgoEventRepeatCards($Settings,$Battle,[string[]]$Prefix=@()){
 Assert-FgoEventRepeatActors $Settings $Battle
 return ,(Resolve-FgoWaveCards $Battle @{wave=($Battle.wave+1);cards=$Settings.repeatCards} $Prefix)
}
