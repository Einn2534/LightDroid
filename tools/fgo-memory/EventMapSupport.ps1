. (Join-Path $PSScriptRoot 'SupportCommand.ps1')
. (Join-Path $PSScriptRoot 'EventKandaSupportScroll.ps1')
function Set-FgoEventMapSupportOrigin($Pending,[string]$Evidence){
 if($Pending.data.kind -ceq 'support' -and -not $Pending.data.originRun){$Pending.data.originRun=$Evidence}
}
function Test-FgoEventMapSupportZeroSelection($Result){
 return $Result.status -ceq 'not-selected' -and -not $Result.deliveryPending -and ($Result.selectionTapAttempts -is [int] -or $Result.selectionTapAttempts -is [long]) -and $Result.selectionTapAttempts -eq 0 -and
  ($Result.scrollAttempts -is [int] -or $Result.scrollAttempts -is [long]) -and $Result.scrollAttempts -ge 0 -and $Result.scrollAttempts -le 60 -and -not [string]::IsNullOrWhiteSpace($Result.evidence)
}
function Confirm-FgoEventMapSupportPending {
 param($Context,$Quest,$Before,$Pending,[string]$Evidence,[scriptblock]$CheckLimit,[scriptblock]$Record)
 Assert-FgoEventMapRuntime $Context
 if($Pending.data.kind -cne 'support' -or $Pending.data.questId -ne $Quest.QuestId -or -not $Before.Owner -or $Before.QuestId -ne $Quest.QuestId){throw 'Pending support does not match the saved quest'}
 if($Quest.RepeatProgress){Assert-FgoEventRepeatProgress $Quest $Before $Quest.RepeatProgress}
 elseif($Before.Phase -ne $Quest.Phase){throw 'Pending support does not match the saved quest phase'}
 $runRoot=[IO.Path]::GetFullPath((Join-Path $Context.repo 'artifacts/runtime/fgo-event-main/runs'))+[IO.Path]::DirectorySeparatorChar
 if(-not [IO.Path]::GetFullPath($Evidence).StartsWith($runRoot,[StringComparison]::OrdinalIgnoreCase)){throw 'Support child evidence is outside event runs'}
 $files=@(Get-ChildItem -LiteralPath $Evidence -Filter 'Select-FgoSupport.ps1.*.json'|Sort-Object LastWriteTime -Descending)
 if(-not $files.Count){throw 'Pending support has no completed child receipt; no retry'}
 $result=Get-Content -LiteralPath $files[0].FullName -Raw|ConvertFrom-Json -AsHashtable
 if(-not (Test-FgoEventMapSupportZeroSelection $result)){throw 'Previous support selection may have been sent; no retry'}
 $supportRoot=[IO.Path]::GetFullPath((Join-Path $Context.repo 'artifacts/runtime/fgo-support-actions'))+[IO.Path]::DirectorySeparatorChar
 if(-not [IO.Path]::GetFullPath($result.evidence).StartsWith($supportRoot,[StringComparison]::OrdinalIgnoreCase)){throw 'Support receipt evidence is outside support actions'}
 $initial=Get-Content -LiteralPath (Join-Path $result.evidence 'before.json') -Raw|ConvertFrom-Json -AsHashtable
 if($initial.questId -ne $Quest.QuestId -or $initial.questPhase -ne $Quest.Phase+1){throw 'Previous support receipt belongs to another quest phase'}
 for($i=0;$i -lt 2;$i++){
  & $CheckLimit
  $current=& (Join-Path $Context.repo 'scripts/Read-FgoSupport.ps1') -Layout -AsObject
  Assert-FgoSupportContext $initial $current
  if($current.status -cne 'matched' -or $current.state -cne 'WaitShowFriend'){throw 'Support screen no longer proves an unselected list'}
  $progress=$Context.reader.ReadEventProgress([int]$Quest.QuestId)
  foreach($key in @('QuestId','Owner','Phase','ClearCount','ChallengeCount','Status')){if($progress.$key -ne $Before.$key){throw 'Quest progressed after pending support input; no retry'}}
  Start-Sleep -Milliseconds 250
 }
 & $Record 'input-rejected' @{kind='support';questId=$Quest.QuestId;phase=$Quest.Phase;proof='recorded-zero-selection-taps-and-same-owned-unselected-support-screen';child=$files[0].FullName;scrolls=$result.scrollAttempts;inputSent=0}
}
function Get-FgoEventMapSupportScroll($Snapshot,$Candidate){
 if($Snapshot.status -cne 'matched' -or $Snapshot.state -cne 'WaitShowFriend' -or $Snapshot.versionCode -ne 503){throw 'Map support drag requires a verified build503 selection'}
 $visible=@($Snapshot.candidates|Where-Object {$_.viewBound -and $_.identity -and $_.layout -and $_.layout.fullyVisible}|Sort-Object row)
 if(-not $visible.Count){throw 'No owned visible row can start a support drag'}
 if($Candidate.layout -and $Candidate.layout.fullyVisible){return $null}
 if($Candidate.layout){
  $p=$Candidate.layout
  foreach($key in @('top','bottom','clipTop','clipBottom')){if(-not [double]::IsFinite([double]$p.$key)){throw 'Invalid map support clipping'}}
  if($p.bottom -gt $p.clipBottom-8){$down=$true;$needed=[Math]::Ceiling($p.bottom-($p.clipBottom-8))}
  elseif($p.top -lt $p.clipTop+8){$down=$false;$needed=[Math]::Ceiling(($p.clipTop+8)-$p.top)}else{throw 'Unsupported map support visibility'}
 }else{$down=$Candidate.row -gt $visible[0].row;$needed=200}
 $anchor=if($down){$visible[-1]}else{$visible[0]};$a=$anchor.layout
 foreach($key in @('x','y','top','bottom','clipTop','clipBottom')){if(-not [double]::IsFinite([double]$a.$key)){throw 'Invalid support drag surface'}}
 if($a.top -lt $a.clipTop+4 -or $a.bottom -gt $a.clipBottom-4 -or $a.x -lt 350 -or $a.x -gt 800){throw 'Support drag surface is clipped'}
 $distance=[int][Math]::Min(220,[Math]::Max(200,$needed));$start=[int][Math]::Round($a.y);$end=$start+$(if($down){-$distance}else{$distance});$x=[int][Math]::Round($a.x)
 if([Math]::Min($start,$end) -le $a.clipTop+12 -or [Math]::Max($start,$end) -ge $a.clipBottom-12){throw 'Support drag path leaves its owned viewport'}
 return ConvertTo-FgoKandaSupportScrollPlan $Snapshot @{action=@{kind='swipe';x=$x;y=$start;x2=$x;y2=$end;durationMs=800};anchor=$anchor}
}
function Assert-FgoEventMapSupportDrag($Flow,$Snapshot,$Plan){
 $a=$Plan.anchor;$parts=@($a.identity -split ':');if($parts.Count -ne 4){throw 'Support drag identity is malformed'}
 $widget=$Flow.reader.ReadEventSupportDragSurface([Convert]::ToUInt64($Snapshot.managerAddress.Substring(2),16),[Convert]::ToUInt64($Snapshot.rootAddress.Substring(2),16),[Convert]::ToUInt64($parts[0],16),[int]$a.sourceIndex,[int]($a.row-1),[int]$Snapshot.questId,[int]$Snapshot.questPhase)
 if([Math]::Abs($widget.X-$Plan.action.x) -gt 1 -or [Math]::Abs($widget.Y-$Plan.action.y) -gt 1){throw 'Support drag surface moved'}
 $ui=Read-FgoFlowSnapshot $Flow
 if($ui.SceneRoot -ne [Convert]::ToUInt64($Snapshot.rootAddress.Substring(2),16) -or $ui.Scene -cne 'FollowerRootComponent' -or $ui.SceneChanging){throw 'Support scene changed before drag'}
 $endY=if($Plan.action.kind -ceq 'tap'){$Plan.action.y}else{$Plan.action.y2}
 $top=[Math]::Min($Plan.action.y,$endY);$bottom=[Math]::Max($Plan.action.y,$endY)
 if(@($ui.Widgets|Where-Object {$_.PanelDepth -gt $widget.PanelDepth -and $_.Left -lt $Plan.action.x -and $_.Right -gt $Plan.action.x -and $_.Top -lt $bottom -and $_.Bottom -gt $top}).Count){throw 'An overlay covers the support drag path'}
}
