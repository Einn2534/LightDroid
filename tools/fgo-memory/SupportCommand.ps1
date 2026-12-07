# Pure selection policy; no game input or device I/O.
function ConvertTo-FgoSupportName {
 param([AllowNull()][string]$Name)
 if ($null -eq $Name) { return '' }
 ($Name.Normalize([Text.NormalizationForm]::FormKC) -replace '\s+','').ToUpperInvariant()
}
function Resolve-FgoSupportEquipmentPool($Names,$Minimum=0){
 if($null -eq $Minimum){$Minimum=0}
 if(($Minimum -isnot [int] -and $Minimum -isnot [long]) -or $Minimum -lt 0 -or $Minimum -gt 3){throw 'Equipment minimum must be an integer from 0 to 3'}
 if($null -ne $Names -and $Names -isnot [array]){throw 'Equipment pool must be an array'}
 $namesList=@();$normalized=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
 foreach($name in $Names){
  if($name -isnot [string] -or [string]::IsNullOrWhiteSpace($name)){throw 'Equipment pool names must be non-empty strings'}
  if(-not $normalized.Add((ConvertTo-FgoSupportName $name))){throw 'Equipment pool names must be distinct'}
  $namesList+=$name.Trim()
 }
 if(($namesList.Count -gt 0 -and $Minimum -eq 0) -or $Minimum -gt $namesList.Count){throw 'Equipment pool requires a feasible positive minimum'}
 return @{names=@($namesList);normalized=$normalized;minimum=$Minimum}
}
function Get-FgoSupportMatches {
 param($Snapshot,$Criteria)
 if ($Snapshot.status -ne 'matched' -or $Snapshot.state -ne 'WaitShowFriend' -or $Snapshot.screen -ne 'support-selection') { throw 'サポート選択画面を読み取れません。' }
 $pool=Resolve-FgoSupportEquipmentPool $Criteria.EquipmentAnyOf $Criteria.MinEquipmentMatches
 $found=@(foreach($row in $Snapshot.candidates) {
  if (@($row.restrictions).Count -or $row.npc) { continue }
  if ($Criteria.ServantId -and $row.servantId -ne $Criteria.ServantId) { continue }
  if ($Criteria.Servant -and (ConvertTo-FgoSupportName $Criteria.Servant) -cne (ConvertTo-FgoSupportName $row.servantName)) { continue }
  if ($Criteria.MasterName -and (ConvertTo-FgoSupportName $Criteria.MasterName) -cne (ConvertTo-FgoSupportName $row.userName)) { continue }
  if ($row.level -lt $Criteria.MinLevel -or $row.treasureDeviceLevel -lt $Criteria.MinNpLevel) { continue }
  if ($Criteria.ExactLevel -and $row.level -ne $Criteria.ExactLevel) { continue }
  $ok=$true
  foreach($name in $Criteria.Equipment) {
   if (-not @($row.equipment | Where-Object { (ConvertTo-FgoSupportName $_.name) -ceq (ConvertTo-FgoSupportName $name) -and (-not $Criteria.Mlb -or $_.limitCount -eq 4) }).Count) { $ok=$false;break }
  }
  foreach($id in $Criteria.EquipmentId) {
   if (-not @($row.equipment | Where-Object { $_.id -eq $id -and (-not $Criteria.Mlb -or $_.limitCount -eq 4) }).Count) { $ok=$false;break }
  }
  if($ok -and $pool.minimum -gt 0){
   $matched=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
   foreach($item in $row.equipment){
    $normalizedName=ConvertTo-FgoSupportName $item.name
    if($pool.normalized.Contains($normalizedName) -and (-not $Criteria.Mlb -or $item.limitCount -eq 4)){$null=$matched.Add($normalizedName)}
   }
   if($matched.Count -lt $pool.minimum){$ok=$false}
  }
  if ($ok) { $row }
 })
 return ,@($found | Sort-Object row)
}
function Get-FgoSupportFingerprint {
 param($Row)
 # UI labels/positions may change while scrolling; source identity and values must not.
 [ordered]@{identity=$Row.identity;sourceIndex=$Row.sourceIndex;servantId=$Row.servantId;userName=$Row.userName;userLevel=$Row.userLevel;level=$Row.level;np=$Row.treasureDeviceLevel;hp=$Row.hp;atk=$Row.atk;source=$Row.source;grand=$Row.grandSupport;deck=$Row.supportDeckId;skills=@($Row.skills);equipment=@($Row.equipment);restrictions=@($Row.restrictions)} | ConvertTo-Json -Depth 6 -Compress
}
function Assert-FgoSupportContext {
 param($Before,$Current)
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')) {
  if ($null -eq $Before.$key -or [string]$Before.$key -cne [string]$Current.$key) { throw "FGO の実行環境が変わりました: $key" }
 }
 if ($Current.status -eq 'matched') {
  foreach($key in @('managerAddress','rootAddress','questId','questPhase')) { if ($Before.$key -ne $Current.$key) { throw "サポート画面が変わりました: $key" } }
  if (($Before.candidates.identity -join ',') -cne ($Current.candidates.identity -join ',')) { throw 'サポート一覧または並び順が変わりました。' }
 }
}
function Get-FgoSupportScroll {
 param($Snapshot,$Candidate)
 $visible=@($Snapshot.candidates | Where-Object { $_.layout -and $_.layout.fullyVisible })
 if (-not $visible.Count) { throw 'スクロール位置を確認できません。' }
 if ($Candidate.layout -and $Candidate.layout.fullyVisible) { return $null }
 if(-not $Candidate.layout){
  $down=$Candidate.row -gt $visible[0].row
  if($down){return @{kind='swipe';x=700;y=640;x2=700;y2=200;durationMs=800}}
  return @{kind='swipe';x=700;y=200;x2=700;y2=640;durationMs=800}
 }
 $p=$Candidate.layout
 foreach($value in @($p.top,$p.bottom,$p.clipTop,$p.clipBottom)){if(-not [double]::IsFinite([double]$value)){throw '候補の表示位置を確認できません。'}}
 if($p.bottom -gt $p.clipBottom-8){$down=$true;$needed=[Math]::Ceiling($p.bottom-($p.clipBottom-8))}
 elseif($p.top -lt $p.clipTop+8){$down=$false;$needed=[Math]::Ceiling(($p.clipTop+8)-$p.top)}
 else {throw '候補が見切れている理由を確認できません。'}
 # A full-height swipe overshoots one row; a short drag can be treated as a tap.
 $distance=[int][Math]::Min(220,[Math]::Max(200,$needed))
 if($down){return @{kind='swipe';x=700;y=640;x2=700;y2=(640-$distance);durationMs=800}}
 return @{kind='swipe';x=700;y=200;x2=700;y2=(200+$distance);durationMs=800}
}
function Get-FgoSupportTap {
 param($Row)
 $p=$Row.layout
 if (-not $Row.viewBound -or -not $p -or -not $p.fullyVisible -or @($Row.restrictions).Count -or $Row.npc -or -not $Row.identity) { throw '候補が画面内で選択可能なことを確認できません。' }
 if (-not [double]::IsFinite($p.x) -or -not [double]::IsFinite($p.y) -or $p.x -lt 350 -or $p.x -gt 800 -or $p.y -lt 275 -or $p.y -gt 610 -or $p.top -lt $p.clipTop+4 -or $p.bottom -gt $p.clipBottom-4) { throw '安全なタップ座標を確認できません。' }
 @{kind='tap';x=[int][Math]::Round($p.x);y=[int][Math]::Round($p.y)}
}
function Assert-FgoSupportReceipt {
 param($Before,$Row,$After)
 Assert-FgoSupportContext $Before $After
 $r=$After.receipt
 # Observed build 500 completion: owner state 3 -> 5 and callback detached.
 # The FSM may still be in StartBattleSetupMenu before the party scene opens.
 # A retained index while still waiting is never a success receipt.
 if ($After.status -ne 'receipt' -or $r.ManagerAddress -ne $Before.managerAddress -or $r.RootAddress -ne $Before.rootAddress -or
     $r.QuestId -ne $Before.questId -or $r.QuestPhase -ne $Before.questPhase -or $r.SelectedSourceIndex -ne $Row.sourceIndex -or
     $r.OwnerState -ne 5 -or -not $r.CallbackCleared -or
     (-not [string]::IsNullOrEmpty($r.State) -and $r.State -cne 'StartBattleSetupMenu')) {
  throw '選択後の状態が未確認です。記録した画面を確認してください。再タップはしません。'
 }
}
