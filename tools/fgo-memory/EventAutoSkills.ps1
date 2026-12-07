function Get-FgoEventSkillEffects {
 param([string]$Repo,[int[]]$SkillIds,[hashtable]$Cache,[scriptblock]$CheckLimit)
 if(-not $Cache.ContainsKey('loaded')){
  $bundled=Get-Content -LiteralPath (Join-Path $Repo 'tools/fgo-memory/event-skill-effects.json') -Raw|ConvertFrom-Json
  foreach($effect in $bundled.skills){$Cache[[int]$effect.id]=$effect};$Cache.loaded=$true
 }
 foreach($id in @($SkillIds|Sort-Object -Unique)){
  & $CheckLimit;if($id -le 0 -or $Cache.ContainsKey($id)){continue}
  $Cache[$id]=$null;$path=Join-Path $Repo "artifacts/runtime/fgo-memory/skill-effects/$id.json"
  try{
   if(Test-Path -LiteralPath $path){$effect=Get-Content -LiteralPath $path -Raw|ConvertFrom-Json}else{
    $raw=Invoke-RestMethod -Uri "https://api.atlasacademy.io/nice/JP/skill/$id" -TimeoutSec 3
    if($raw.id -ne $id -or @($raw.functions).Count -gt 64){throw 'Skill effect identity is unavailable'}
    $effect=@{id=$id;name=[string]$raw.name;functions=@($raw.functions|ForEach-Object {@{funcType=[string]$_.funcType;target=[string]$_.funcTargetType;buffs=@($_.buffs|ForEach-Object {@{type=[string]$_.type;name=[string]$_.name}})}})}
    New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force|Out-Null
    $temp=$path+'.'+[guid]::NewGuid().ToString('N')+'.tmp';$effect|ConvertTo-Json -Depth 6|Set-Content -LiteralPath $temp -Encoding utf8;[IO.File]::Move($temp,$path,$true)
   }
   if($effect.id -eq $id -and @($effect.functions).Count -le 64){$Cache[$id]=$effect}
  }catch{# Unknown effects remain unclassified for this run; never guess a skill target.
  }
 }
 return $Cache
}
function Get-FgoEventSkillUseKey($Battle,$Actor,$Skill){return "$($Battle.turn)/$($Battle.wave)/$($Actor.uniqueId)/$($Skill.number)"}
function Test-FgoEventNpChargeAllowed {
 param($Battle,$Actor,$Effect,[string]$Target='')
 if(-not $Effect -or -not @($Effect.functions).Count){return $false}
 foreach($function in @($Effect.functions|Where-Object funcType -CEQ 'gainNp')){
  $recipients=switch -CaseSensitive ($function.target){
   'self' {@($Actor)}
   'ptOne' {@($Battle.members|Where-Object {$_.hp -gt 0 -and $_.position -ceq $Target -and $_.position -cin @('left','center','right')})}
   'ptAll' {@($Battle.members|Where-Object {$_.hp -gt 0 -and $_.position -cin @('left','center','right')})}
   default {return $false}
  }
  if(-not @($recipients).Count -or ($function.target -ceq 'ptOne' -and @($recipients).Count -ne 1)){return $false}
  foreach($recipient in @($recipients)){
   $value=$recipient.npPercent
   if($value -isnot [int] -and $value -isnot [long] -and $value -isnot [float] -and $value -isnot [double] -and $value -isnot [decimal]){return $false}
   $np=[double]$value
   if(-not [double]::IsFinite($np) -or $np -lt 0 -or $np -gt 100){return $false}
  }
 }
 return $true
}
function Get-FgoEventAutomaticSkillPlan {
 param($Battle,[Collections.Generic.HashSet[string]]$Used,[hashtable]$Effects,[ValidateSet('charge-and-buffs','many')][string]$Usage='charge-and-buffs')
 if($Battle.battlePhase -cne 'Faze_Tactical'){return $null}
 $attackBuffs=@('upAtk','upCommandall','upNpdamage','upCriticaldamage')
 $safeBuffs=$attackBuffs+@('upCriticalrate','upStarweight','upDropnp','upChagetd','regainNp','regainStar','invincible','avoidance','guts','pierceInvincible','avoidState','upDef','upGainHp','upGrantstate')
 $plans=@(foreach($actor in $Battle.members){
  if($actor.hp -le 0 -or $actor.position -cnotin @('left','center','right')){continue}
  foreach($skill in $actor.skills){
   $key=Get-FgoEventSkillUseKey $Battle $actor $skill
   if(-not $skill.canExecute -or $skill.cooldown -ne 0 -or $skill.sealedTurns -ne 0 -or $Used.Contains($key)){continue}
   $effect=$Effects[[int]$skill.skillId];if(-not $effect -or $effect.id -ne $skill.skillId -or -not @($effect.functions).Count){continue}
   $charge=$false;$attack=$false;$single=$false;$safe=$true;$utility=$false
   foreach($function in $effect.functions){
    if($function.target -cnotin @('self','ptAll','ptOne')){$safe=$false;break}
    if($function.target -ceq 'ptOne'){$single=$true}
    switch -CaseSensitive ($function.funcType){
     'gainNp' {$charge=$true}
     {$_ -cin @('shortenSkill','hastenNpturn','gainStar','gainHp')} {$utility=$true}
     'lossHpSafe' {}
     {$_ -cin @('addState','addStateShort')} {
      if(-not @($function.buffs).Count){$safe=$false;break}
      foreach($buff in $function.buffs){
       if($buff.type -cin $attackBuffs){$attack=$true}
       if($buff.type -cin $safeBuffs){$utility=$true}
       if($buff.type -cnotin $safeBuffs -and -not ($effect.id -eq 2703450 -and $buff.type -ceq 'attackAfterFunctionMainOnly')){$safe=$false;break}
      }
     }
     default {$safe=$false}
    }
    if(-not $safe){break}
   }
   if(-not $safe -or (-not $charge -and -not $attack -and -not ($Usage -ceq 'many' -and $utility))){continue}
   $target=''
   if($single){
    $allies=@($Battle.members|Where-Object {$_.hp -gt 0 -and $_.position -cin @('left','center','right')})
    if($charge){
     $eligible=@($allies|Where-Object {Test-FgoEventNpChargeAllowed $Battle $actor $effect $_.position}|Sort-Object @{Expression={$_.npPercent -lt 100};Descending=$true},@{Expression='npPercent';Descending=$true},@{Expression='slot';Descending=$true})
     if(-not $eligible.Count){continue};$target=$eligible[0].position
    }elseif($attack -or ($Usage -ceq 'many' -and $utility)){$target=$actor.position}else{continue}
   }
   if($charge -and -not (Test-FgoEventNpChargeAllowed $Battle $actor $effect $target)){continue}
   $letter=@{left='L';center='C';right='R'};$token=$letter[$actor.position]+'S'+$skill.number;if($target){$token+='-'+$letter[$target]}
   @{position=$actor.position;number=$skill.number;target=$target;token=$token;skillId=$skill.skillId;uniqueId=$actor.uniqueId;useKey=$key;charge=$charge;attack=$attack;priority=$(if($charge){0}else{1})}
  }
 })
 return $plans|Sort-Object priority,position,number|Select-Object -First 1
}
