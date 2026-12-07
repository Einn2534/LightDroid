# Configuration only: no game access, expressions or script execution.
function ConvertTo-FgoConfigTokens {
 param($Value,[string]$Field,[switch]$AllowCsv)
 $tokens=[Collections.Generic.List[string]]::new()
 foreach($entry in @($Value)){
  if($entry -isnot [string]){throw "$Field must contain strings"}
  $parts=if($AllowCsv){$entry.Split(',')}else{@($entry)}
  foreach($part in $parts){if([string]::IsNullOrWhiteSpace($part)){throw "$Field contains an empty command"};$tokens.Add($part.Trim())}
 }
 return ,$tokens.ToArray()
}
function Resolve-FgoFastRunConfig {
 param([Parameter(Mandatory)][string]$Repo,[string]$Preset='default',
  [System.Collections.IDictionary]$Overrides=@{})
 if([string]::IsNullOrWhiteSpace($Preset)){throw 'Preset must be a name or a JSON file path'}
 # A bare name always refers to the repo's preset directory; paths resolve from the caller's directory.
 if($Preset -notin @('.','..') -and $Preset.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -lt 0 -and [IO.Path]::GetExtension($Preset) -eq ''){$path=Join-Path $Repo ('presets/fgo/'+$Preset+'.json')}
 else{$path=$Preset}
 $file=Get-Item -LiteralPath $path -ErrorAction Stop
 if($file.PSProvider.Name -ne 'FileSystem' -or $file.PSIsContainer -or $file.Extension -ine '.json'){throw 'Preset must be a JSON file'}
 if($file.Length -gt 65536){throw 'Preset exceeds 64 KiB'}
 $config=Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8|ConvertFrom-Json -AsHashtable -ErrorAction Stop
 if($config -isnot [System.Collections.IDictionary]){throw 'Preset root must be an object'}
 foreach($key in $config.Keys){if($key -cnotin @('schemaVersion','name','skills','attackSelection','fallbackAttackSelection','maxSeconds','expectedActors','expectedTurn','cleanupServantPriority','busterCleanupStartTurn','busterCleanupAfterMainHand','attackPriorityRules','turnPlans','handBranch','skipSkillAnimations')){throw "Unknown preset field: $key"}}
 foreach($key in @('schemaVersion','skills','attackSelection')){if(-not $config.Contains($key)){throw "Missing preset field: $key"}}
 if(($config.schemaVersion -isnot [long] -and $config.schemaVersion -isnot [int]) -or $config.schemaVersion -ne 1){throw 'Only schemaVersion 1 is supported'}
 if($config.skills -isnot [array] -or $config.attackSelection -isnot [array]){throw 'skills and attackSelection must be JSON arrays'}
 if($config.Contains('name') -and ($config.name -isnot [string] -or [string]::IsNullOrWhiteSpace($config.name) -or $config.name.Length -gt 120)){throw 'name must be a non-empty string up to 120 characters'}
 if($config.Contains('maxSeconds') -and ($config.maxSeconds -isnot [long] -and $config.maxSeconds -isnot [int])){throw 'maxSeconds must be an integer'}
 if($config.Contains('skipSkillAnimations') -and $config.skipSkillAnimations -isnot [bool]){throw 'skipSkillAnimations must be a boolean'}
 if($config.Contains('expectedActors')){
  if($config.expectedActors -isnot [Collections.IDictionary] -or $config.expectedActors.Count -ne 3){throw 'expectedActors must identify all three frontline positions'}
  foreach($position in @('left','center','right')){
   $id=$config.expectedActors[$position]
   $anyRight=$position -ceq 'right' -and $id -is [string] -and $id -ceq 'any'
   if($position -cnotin $config.expectedActors.Keys -or (-not $anyRight -and (($id -isnot [long] -and $id -isnot [int]) -or $id -le 0))){throw 'Invalid expected actor'}
  }
 }
 if($config.Contains('expectedTurn') -and (($config.expectedTurn -isnot [long] -and $config.expectedTurn -isnot [int]) -or $config.expectedTurn -lt 1)){throw 'expectedTurn must be a positive integer'}
 if($config.Contains('cleanupServantPriority')){
  $priority=$config.cleanupServantPriority
  if($priority -isnot [array] -or $priority.Count -notin 1..6 -or -not $config.Contains('expectedActors') -or $config.expectedTurn -ne 1){throw 'Cleanup requires a servant priority array, expectedActors and expectedTurn 1'}
  foreach($id in $priority){if(($id -isnot [long] -and $id -isnot [int]) -or $id -le 0 -or $id -gt [int]::MaxValue){throw 'Cleanup servant IDs must be positive integers'}}
  if(@($priority|Sort-Object -Unique).Count -ne $priority.Count){throw 'Cleanup servant priority contains duplicate IDs'}
 }
 if($config.Contains('busterCleanupStartTurn') -and (
    ($config.busterCleanupStartTurn -isnot [long] -and $config.busterCleanupStartTurn -isnot [int]) -or
    $config.busterCleanupStartTurn -le $config.expectedTurn -or -not $config.cleanupServantPriority)){
  throw 'Buster cleanup requires a start turn after the opening turn and a cleanup servant list'
 }
 if($config.Contains('busterCleanupAfterMainHand') -and (
    $config.busterCleanupAfterMainHand -isnot [bool] -or ($config.busterCleanupAfterMainHand -and
    (-not $config.handBranch -or -not $config.cleanupServantPriority -or $config.Contains('busterCleanupStartTurn'))))){
  throw 'Buster cleanup after the main hand requires a hand branch and a cleanup servant list'
 }
 $busterCleanup=$config.busterCleanupStartTurn -or $config.busterCleanupAfterMainHand
 # Validate the file itself even when an explicit override would replace a bad value.
 $fileSettings=ConvertTo-FgoFastRunSettings $config.skills $config.attackSelection $(if($config.Contains('maxSeconds')){$config.maxSeconds}else{120}) -AllowSkillReuse:$config.Contains('handBranch')
 if('PriorityNormal' -cin $fileSettings.attackSelection -or $config.Contains('attackPriorityRules')){
  if($config.attackPriorityRules -isnot [array] -or ($fileSettings.attackSelection -join ',') -cne 'LNP,PriorityNormal,PriorityNormal' -or
   ($config.attackPriorityRules -join ',') -cne 'Brave,OwnerBusterChain,BusterChain,OwnerBuster,Mighty' -or
   -not $config.Contains('expectedActors') -or $config.Contains('fallbackAttackSelection')){throw 'Priority attacks require LNP, two PriorityNormal slots, the five ordered chain rules, expectedActors and no fallback'}
 }
 if($config.Contains('turnPlans')){
  if($config.turnPlans -isnot [array] -or $config.turnPlans.Count -notin 1..8 -or $config.expectedTurn -ne 1 -or -not $config.Contains('expectedActors') -or $config.Contains('cleanupServantPriority')){throw 'Turn plans require expectedActors, expectedTurn 1 and no cleanup priority'}
  $nextTurn=2
  foreach($turn in $config.turnPlans){
   if($turn -isnot [Collections.IDictionary] -or $turn.Count -ne 2 -or 'turn' -cnotin $turn.Keys -or 'skills' -cnotin $turn.Keys -or
    ($turn.turn -isnot [int] -and $turn.turn -isnot [long]) -or $turn.turn -ne $nextTurn -or $turn.skills -isnot [array]){throw 'Turn plans must be consecutive turns starting at 2 with explicit skills'}
   $validated=ConvertTo-FgoFastRunSettings $turn.skills $config.attackSelection $fileSettings.maxSeconds
   $turn.skills=$validated.skills;$turn.steps=$validated.steps;$nextTurn++
  }
 }
 $handBranch=$null
 if($config.Contains('handBranch')){
  $branch=$config.handBranch
  $fields=@('position','minimum','skills','attackSelection','masterSkillIds')
  if($branch -isnot [Collections.IDictionary] -or @($fields|Where-Object {$_ -cnotin $branch.Keys}).Count -or
     @($branch.Keys|Where-Object {$_ -cnotin ($fields+@('busterOnUnavailableMasterSkill'))}).Count -or $branch.position -cnotin @('left','center','right') -or
     $branch.minimum -isnot [long] -or $branch.minimum -notin 1..5 -or
     $branch.skills -isnot [array] -or $branch.attackSelection -isnot [array] -or $branch.masterSkillIds -isnot [array] -or
     $branch.masterSkillIds.Count -ne 2 -or @($branch.masterSkillIds|Where-Object {$_ -isnot [long] -or $_ -le 0}).Count -or
     $config.expectedTurn -ne 1 -or -not $config.expectedActors -or $config.expectedActors[$branch.position] -ceq 'any' -or
     $config.Contains('turnPlans') -or ($config.Contains('cleanupServantPriority') -and -not $busterCleanup) -or $config.Contains('attackPriorityRules') -or
     $config.Contains('fallbackAttackSelection')){throw 'Invalid hand branch or incompatible battle settings'}
  $handBranch=ConvertTo-FgoFastRunSettings $branch.skills $branch.attackSelection $fileSettings.maxSeconds
  if($branch.Contains('busterOnUnavailableMasterSkill')){
   if($branch.busterOnUnavailableMasterSkill -isnot [bool] -or ($branch.busterOnUnavailableMasterSkill -and
      (($handBranch.skills -join ',') -cne 'MS2' -or -not $busterCleanup))){
    throw 'Buster fallback requires a low-hand MS2 plan and a Buster cleanup configuration'
   }
   $handBranch.busterOnUnavailableMasterSkill=$branch.busterOnUnavailableMasterSkill
  }
  $handBranch.position=$branch.position;$handBranch.minimum=$branch.minimum
  $handBranch.masterSkillIds=$branch.masterSkillIds
 }
 $fallback=$null
 if($config.Contains('fallbackAttackSelection')){
  if($config.fallbackAttackSelection -isnot [array]){throw 'fallbackAttackSelection must be a JSON array'}
  $fallback=(ConvertTo-FgoFastRunSettings @() $config.fallbackAttackSelection $fileSettings.maxSeconds).attackSelection
 }
 foreach($key in $Overrides.Keys){if($key -notin @('Skills','AttackSelection','MaxSeconds')){throw "Unknown override: $key"}}
 if(($config.Contains('turnPlans') -or $handBranch) -and ($Overrides.Contains('Skills') -or $Overrides.Contains('AttackSelection'))){throw 'Turn plans and hand branches cannot be combined with skill or attack overrides'}
 $skills=$fileSettings.skills;$cards=$fileSettings.attackSelection;$seconds=$fileSettings.maxSeconds
 if($Overrides.Contains('Skills')){$skills=ConvertTo-FgoConfigTokens $Overrides['Skills'] 'Skills' -AllowCsv}
 if($Overrides.Contains('AttackSelection')){$cards=ConvertTo-FgoConfigTokens $Overrides['AttackSelection'] 'AttackSelection' -AllowCsv}
 if($Overrides.Contains('MaxSeconds')){$seconds=$Overrides['MaxSeconds']}
 $settings=ConvertTo-FgoFastRunSettings $skills $cards $seconds -AllowSkillReuse:([bool]$handBranch)
 if('PriorityNormal' -cin $settings.attackSelection -and -not $config.Contains('attackPriorityRules')){throw 'PriorityNormal requires attackPriorityRules'}
 $settings.schemaVersion=1;$settings.name=if($config.Contains('name')){$config.name}else{$file.BaseName}
 $settings.presetPath=$file.FullName;$settings.overrides=@($Overrides.Keys|Sort-Object)
 foreach($key in @('expectedActors','expectedTurn','cleanupServantPriority','busterCleanupStartTurn','busterCleanupAfterMainHand','skipSkillAnimations')){if($config.Contains($key)){$settings[$key]=$config[$key]}}
 foreach($key in @('attackPriorityRules','turnPlans')){if($config.Contains($key) -and -not $Overrides.Contains('AttackSelection')){$settings[$key]=$config[$key]}}
 # An explicit attack override must not silently use the preset's fallback.
 if($fallback -and -not $Overrides.Contains('AttackSelection')){$settings.fallbackAttackSelection=$fallback}
 if($handBranch){$settings.handBranch=$handBranch}
 return $settings
}
function ConvertTo-FgoFastRunSettings {
 param($Skills,$Cards,$Seconds,[switch]$AllowSkillReuse)
 $skills=ConvertTo-FgoConfigTokens $Skills 'skills';$cards=ConvertTo-FgoConfigTokens $Cards 'attackSelection'
 if($skills.Count -gt 12){throw 'At most 12 skill commands are supported'}
 if(($Seconds -isnot [long] -and $Seconds -isnot [int]) -or $Seconds -lt 30 -or $Seconds -gt 300){throw 'maxSeconds must be an integer between 30 and 300'}
 $positions=@{L='left';C='center';R='right';M='master'};$slots=[Collections.Generic.HashSet[string]]::new();$steps=@();$normalizedSkills=@()
 foreach($raw in $skills){
  $token=$raw.ToUpperInvariant()
  if($token -notmatch '^([LCRM])S([1-3])(?:-([LCR]))?$'){throw "Invalid skill command: $raw"}
  $source=$Matches[1];$number=[int]$Matches[2];$target=if($Matches.ContainsKey(3)){$positions[$Matches[3]]}else{''}
  if(-not $slots.Add("$source$number") -and -not $AllowSkillReuse){throw "Skill slot occurs more than once: $source S$number"}
  $steps+=@{token=$token;position=$positions[$source];number=$number;target=$target};$normalizedSkills+=$token
 }
 if($cards.Count -ne 3){throw 'Exactly three attack selections are required'}
 $normalizedCards=@();$npOwners=[Collections.Generic.HashSet[string]]::new()
 $types=@{NP='NP';'ほうぐ'='NP';'宝具'='NP';Buster='Buster';Arts='Arts';Quick='Quick'}
 foreach($raw in $cards){
  if($raw -ceq 'PriorityNormal'){$normalizedCards+='PriorityNormal';continue}
  if($raw -ieq 'AnyBuster'){$normalizedCards+='AnyBuster';continue}
  if($raw -ieq 'AnyNormal'){$normalizedCards+='AnyNormal';continue}
  if($raw -ieq 'LBusterOrAnyBuster'){$normalizedCards+='LBusterOrAnyBuster';continue}
  if($raw -ieq 'LBusterOrCBusterOrAnyBusterOrCNP'){$normalizedCards+='LBusterOrCBusterOrAnyBusterOrCNP';continue}
  if($raw -match '^LBusterOrAnyBusterOr([CR])NP$'){
   $normalizedCards+=('LBusterOrAnyBusterOr'+$Matches[1].ToUpperInvariant()+'NP')
   continue
  }
  if($raw -ieq 'LNormalOrAnyNormal'){$normalizedCards+='LNormalOrAnyNormal';continue}
  if($raw -notmatch '^(L|C|R)(ほうぐ|宝具|NP|Buster|Arts|Quick)$'){throw "Invalid attack selection: $raw"}
  $owner=$Matches[1].ToUpperInvariant();$kind=$types[$Matches[2]]
  if($kind -eq 'NP' -and -not $npOwners.Add($owner)){throw "Same NP selected twice: $owner"}
  $normalizedCards+="$owner$kind"
 }
 return @{skills=@($normalizedSkills);steps=@($steps);attackSelection=@($normalizedCards);maxSeconds=[int]$Seconds}
}
function Assert-FgoFastRunParty($Settings,$Battle,[int]$PlannedTurn=0){
 $expected=$Settings.expectedTurn
 if($PlannedTurn){
  $knownTurn=if($Settings.handBranch){$PlannedTurn -ge $Settings.expectedTurn}else{$Settings.turnPlans -and $PlannedTurn -in (@([int]$Settings.expectedTurn)+@($Settings.turnPlans.turn))}
  if(-not $knownTurn){throw 'The live turn has no configured plan'}
  $expected=$PlannedTurn
 }
 if($expected -and $Battle.turn -ne $expected){throw 'The live turn differs from the preset'}
 if($Settings.expectedActors){
  foreach($position in @('left','center','right')){
   $actors=@($Battle.members|Where-Object position -CEQ $position)
   $anyRight=$position -ceq 'right' -and $Settings.expectedActors.right -ceq 'any'
   if($actors.Count -ne 1 -or $actors[0].hp -le 0 -or $actors[0].servantId -le 0 -or
      ($anyRight -and $actors[0].uniqueId -le 0) -or (-not $anyRight -and $actors[0].servantId -ne $Settings.expectedActors[$position])){
    throw "The preset actor at $position is missing or changed"
   }
  }
 }
}
