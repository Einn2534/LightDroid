#requires -Version 7
$ErrorActionPreference='Stop'
$lib=Split-Path $PSScriptRoot -Parent
$sources=@(@('GuestMemory.cs','HostMemory.cs','RuntimeDiscovery.cs','SupportReader.cs','SupportMetadata.cs')|ForEach-Object {Join-Path $lib $_})
Add-Type -Path ($sources+@(Join-Path $PSScriptRoot 'NpcSupportRowFixture.cs'))
$checks=0
foreach($case in @('berserker-tab','all-tab','normal')){
 $row=[NpcSupportRowFixture]::Read($case)
 if($row.ServantId -ne 105900 -or $row.Hp -ne 13537 -or $row.Level -ne 90){throw "Wrong decoded source: $case"}
 if($case -eq 'normal'){if($row.Npc -or -not $row.EquipmentSourceVerified){throw 'Normal support changed'}}
 else{if(-not $row.Npc -or $row.EquipmentSourceVerified -or $row.Source -cne 'eventUserSvtLeaderHash'){throw "NPC source markers lost: $case"}}
 $checks++
}
foreach($case in @('tenth-first','tenth-second','tenth-third')){
 $row=[NpcSupportRowFixture]::Read($case)
 if(-not $row.Npc -or $row.EquipmentSourceVerified -or $row.Source -cne 'eventUserSvtLeaderHash'){throw "NPC source markers lost: $case"}
 $checks++
}
foreach($case in @('tenth-wrong-build','tenth-wrong-quest','tenth-wrong-phase','tenth-wrong-master','tenth-wrong-class','unknown-tab','zero-tab','negative-tab','npc-grand','npc-deck','zero-master','negative-master','init-index','bad-index','recommended','foreign-option','wrong-sort','leader-user','leader-servant','leader-not-npc','leader-class','leader-deck','leader-entity','hp-mismatch','atk-mismatch','invalid-level','invalid-np','invalid-skill','missing-leader','ambiguous-leader')){
 $rejected=$false;try{$null=[NpcSupportRowFixture]::Read($case)}catch{$rejected=$true}
 if(-not $rejected){throw "Unsafe source accepted: $case"};$checks++
}
. (Join-Path $lib 'SupportCommand.ps1')
$options=[Text.Json.JsonSerializerOptions]::new();$options.IncludeFields=$true;$options.PropertyNamingPolicy=[Text.Json.JsonNamingPolicy]::CamelCase
$rows=@(@('berserker-tab','tenth-first','tenth-second','tenth-third','normal')|ForEach-Object {[Text.Json.JsonSerializer]::Serialize([NpcSupportRowFixture]::Read($_),$options)|ConvertFrom-Json})
$snapshot=@{status='matched';state='WaitShowFriend';screen='support-selection';candidates=$rows}
$matches=Get-FgoSupportMatches $snapshot @{}
if($matches.Count -ne 1 -or $matches[0].npc){throw 'Mixed NPC rows changed normal selection policy'};$checks++
@{status='passed';checks=$checks;gameInputs=0}|ConvertTo-Json
