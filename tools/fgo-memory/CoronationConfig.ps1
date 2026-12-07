# Configuration only. Quest names/IDs are checked against the live game before battle.
. (Join-Path $PSScriptRoot 'FastRunConfig.ps1')
. (Join-Path $PSScriptRoot 'SupportCommand.ps1')
function Get-FgoCoronationQuest([string]$Name,[int]$QuestId){
 $quest=switch -CaseSensitive ($Name){
  '冠位研鑽戦〔セイバー〕 Ⅶ' {
   # The prepared battle screen and Grand Duel Saber data agree on the active ID.
   $verifiedId=if($QuestId -eq 94145437){94145437}else{94145407}
   @{name=$Name;id=$verifiedId;class='セイバー'}
  }
  # Build 504 owned Terminal list (war 8405), read without input 2026-11-08.
  '冠位研鑽戦〔アサシン〕 Ⅶ' {@{name=$Name;id=94150507;class='アサシン'}}
  # Current build 502 owned battle, verified 2026-10-18 without game input.
  '冠位研鑽戦〔エクストラⅠ〕 地Ⅶ' {@{name=$Name;id=94148917;class='エクストラⅠ'}}
  # Current build 502 terminal list (war 8403), verified 2026-10-15.
  '冠位研鑽戦〔エクストラⅡ〕 水Ⅶ' {@{name=$Name;id=94149017;class='エクストラⅡ'}}
  '冠位研鑽戦〔エクストラⅡ〕 水Ⅵ' {@{name=$Name;id=94149016;class='エクストラⅡ'}}
  '冠位研鑽戦〔バーサーカー〕 Ⅶ' {
   # Both IDs were verified in war 8398: 94146507 on 2026-12-03, 94146537 on 2026-11-18.
   $verifiedId=if($QuestId -eq 94146537){94146537}else{94146507}
   @{name=$Name;id=$verifiedId;class='バーサーカー'}
  }
  default {throw "Unsupported coronation quest: $Name"}
 }
 if($QuestId -and $quest.id -ne $QuestId){throw "Unsupported coronation quest ID $QuestId for $Name"}
 return $quest
}
function Resolve-FgoCoronationConfig([string]$Repo,[string]$Preset,[int]$QuestId){
 if($Preset -notmatch '^[a-zA-Z0-9_-]+$'){throw 'Coronation preset must be a preset name'}
 $file=Get-Item -LiteralPath (Join-Path $Repo "presets/fgo-coronation/$Preset.json")
 if($file.PSIsContainer -or $file.Length -gt 65536){throw 'Invalid coronation preset file'}
 $c=Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8|ConvertFrom-Json -AsHashtable
 $keys=@('schemaVersion','name','questName','supportServant','supportEquipment','battlePreset','skipPodCheck')
 if($c -isnot [Collections.IDictionary]){throw 'Coronation preset must be an object'}
 foreach($key in $keys){if($key -cnotin $c.Keys){throw "Missing coronation setting: $key"}}
 foreach($key in $c.Keys){if($key -cnotin ($keys+@('supportEquipmentAnyOf','supportEquipmentMinMatches','sendFriendRequests','battleReadyTimeoutSeconds'))){throw "Unknown coronation setting: $key"}}
 if(($c.schemaVersion -isnot [long] -and $c.schemaVersion -isnot [int]) -or $c.schemaVersion -ne 1){throw 'Unsupported coronation preset schema'}
 foreach($key in @('name','questName','supportServant','battlePreset')){if($c[$key] -isnot [string] -or [string]::IsNullOrWhiteSpace($c[$key])){throw "Invalid coronation setting: $key"}}
 if($c.supportEquipment -isnot [array] -or $c.skipPodCheck -isnot [bool] -or $c.battlePreset -notmatch '^[a-zA-Z0-9_-]+$'){throw 'Invalid coronation support, battle, or resource settings'}
 if(-not $c.ContainsKey('sendFriendRequests')){$c.sendFriendRequests=$false}
 if($c.sendFriendRequests -isnot [bool]){throw 'sendFriendRequests must be a boolean'}
 if(-not $c.ContainsKey('battleReadyTimeoutSeconds')){$c.battleReadyTimeoutSeconds=180}
 if(($c.battleReadyTimeoutSeconds -isnot [int] -and $c.battleReadyTimeoutSeconds -isnot [long]) -or
    $c.battleReadyTimeoutSeconds -notin 1..1800){throw 'battleReadyTimeoutSeconds must be an integer from 1 to 1800'}
 $c.supportEquipment=ConvertTo-FgoConfigTokens $c.supportEquipment 'supportEquipment'
 $pool=Resolve-FgoSupportEquipmentPool $c.supportEquipmentAnyOf $c.supportEquipmentMinMatches
 $c.supportEquipmentAnyOf=$pool.names;$c.supportEquipmentMinMatches=$pool.minimum
 $c.quest=Get-FgoCoronationQuest $c.questName $QuestId
 $c.battle=Resolve-FgoFastRunConfig -Repo $Repo -Preset $c.battlePreset
 $c.presetPath=$file.FullName
 return $c
}
function Get-FgoCoronationSupportArguments([string[]]$Equipment,[string]$Servant,[int]$QuestId,[string[]]$EquipmentAnyOf=@(),[int]$MinEquipmentMatches=0){
 $pool=Resolve-FgoSupportEquipmentPool $EquipmentAnyOf $MinEquipmentMatches
 $arguments=@('-MatchIndex','1','-ExpectedQuestId',[string]$QuestId,'-ExpectedQuestPhase','1','-AllowBattleTransitionReceipt')
 if($Equipment.Count){$arguments+=@('-Equipment',($Equipment -join ','))}
 if($pool.minimum){$arguments+=@('-EquipmentAnyOf',($pool.names -join ','),'-MinEquipmentMatches',[string]$pool.minimum)}
 if($Servant){$arguments+=@('-Servant',$Servant)}
 return ,([string[]]$arguments)
}
