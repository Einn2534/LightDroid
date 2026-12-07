# The map's chapter captions are validated by its own native list reader.
# Legacy list navigation keeps its existing label and input rules.
function Get-FgoEventMapMainQuestSurface($Terminal,$Selection){
 $q=$Selection.quest
 if($Selection.kind -cne 'main' -or $q.WarId -ne 9206 -or $q.Type -ne 1 -or $q.AfterClear -notin @(1,5) -or $Terminal.WarId -ne 9206 -or $Terminal.EventId -ne 80632 -or -not $Terminal.Terminal.InputEnabled){throw 'Map main quest has no supported enabled list'}
 $rows=@($Terminal.Quests|Where-Object QuestId -eq $q.QuestId)
 if($rows.Count -ne 1 -or $rows[0].TouchType -ne 1 -or $rows[0].DisplayType -ne 1){throw 'Map main quest is unavailable or ambiguous'}
 Assert-FgoEventQuestSame $rows[0] $q -AllowViewRebuild
 $b=$rows[0].Row.Button;$v=$Terminal.Terminal.Viewport
 if(-not $b -or -not $b.FullyVisible -or -not $b.CenterVisible -or -not $b.GeometrySupportsInput -or -not $v -or $b.Panel -ne $v.Panel -or $b.X -le $v.Left+12 -or $b.X -ge $v.Right-12 -or $b.Y -le $v.Top+12 -or $b.Y -ge $v.Bottom-12){throw 'Map main quest row is outside its owned viewport'}
 return $rows[0]
}
function Open-FgoEventMapMainQuest($Flow,$Expected,$Selection,[scriptblock]$CheckLimit={},[scriptblock]$Record,[switch]$Preview){
 & $CheckLimit;Assert-FgoEventMapRuntime $Flow
 if($Expected.warId -ne 9206 -or $Expected.eventId -ne 80632){throw 'Unsupported map main quest event'}
 $previous=$null;$source=$null
 for($pass=0;$pass -lt 2;$pass++){
  & $CheckLimit;Assert-FgoEventTarget ($Flow.reader.ReadEventTarget(9206,80632)) $Expected
  # Every input frame is raw: do not retry a changed source, progress or UI.
  $t=$Flow.reader.ReadEventMapQuestList();$row=Get-FgoEventMapMainQuestSurface $t $Selection
  $next=Get-FgoEventNextQuest $t 9206 -MainTypeOnly
  if(-not $next -or $next.QuestId -ne $row.QuestId){throw 'Map main quest priority changed'}
  Assert-FgoEventUnclearedSelection $t $Selection {param($id)$Flow.reader.ReadEventProgress([int]$id)}
  $p=$Flow.reader.ReadEventProgress([int]$row.QuestId)
  foreach($key in @('QuestId','Owner','Entity','Phase','ClearCount','ChallengeCount','Status')){if($p.$key -ne $Selection.before.$key){throw 'Map main quest baseline changed'}}
  if(-not $p.Owner){throw 'Map main quest owner is missing'}
  $b=$row.Row.Button
  if($previous){
   foreach($key in @('Root','ListRoot','Manager')){if($source.Terminal.$key -ne $t.Terminal.$key){throw 'Map main quest list owner changed'}}
   Assert-FgoEventQuestSame $row $previous
   foreach($key in @('Address','Panel','Type','Text','X','Y','Left','Right','Top','Bottom')){if($previous.Row.Button.$key -cne $b.$key){throw 'Map main quest surface changed'}}
  }
  $ui=$Flow.reader.Read()
  if($ui.Status -cne 'matched' -or $ui.SceneChanging -or $ui.Scene -cne 'TerminalSceneComponent' -or $ui.SceneState -cne 'Idle' -or $ui.SceneRoot -ne $t.Terminal.Root){throw 'Map main quest scene changed'}
  $widgets=@($ui.Widgets|Where-Object {$_.Address -eq $b.Address -and $_.Panel -eq $b.Panel -and $_.Type -ceq $b.Type -and $_.Text -ceq $b.Text -and $_.FullyVisible -and $_.GeometrySupportsInput})
  if($widgets.Count -ne 1){throw 'Map main quest widget is not uniquely owned'}
  foreach($key in @('X','Y','Left','Right','Top','Bottom')){if([Math]::Abs($widgets[0].$key-$b.$key) -gt 0.5){throw 'Map main quest widget geometry changed'}}
  Assert-FgoWidgetUncovered $ui $b;Assert-FgoFlowInputTarget $Flow;$previous=$row;$source=$t
 }
 if($Preview){return @{status='preview';questId=$row.QuestId;phase=$row.Phase;address=$b.Address;panel=$b.Panel;x=$b.X;y=$b.Y;inputSent=0}}
 & $CheckLimit;& $Record 'input-attempt' @{kind='quest';questId=$row.QuestId;phase=$row.Phase;x=$b.X;y=$b.Y}
 Send-FgoFlowTap $Flow ([int][Math]::Round($b.X)) ([int][Math]::Round($b.Y))
}
