#requires -Version 7
[CmdletBinding()]
param([Parameter(Mandatory)][string]$SelectionDirectory)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;$ctx=$null
. (Join-Path $repo 'tools/fgo-memory/FlowRuntime.ps1')
. (Join-Path $repo 'tools/fgo-memory/SupportCommand.ps1')
try{
 $before=Get-Content (Join-Path $SelectionDirectory 'before.json') -Raw|ConvertFrom-Json
 $plan=Get-Content (Join-Path $SelectionDirectory 'plan.json') -Raw|ConvertFrom-Json
 $request=Get-Content (Join-Path $SelectionDirectory 'select-request.json') -Raw|ConvertFrom-Json
 $delivery=@(Get-Content (Join-Path $SelectionDirectory 'select-result.json') -Raw|ConvertFrom-Json)
 if($request.kind -ne 'tap' -or $delivery.Count -ne 1 -or $delivery[0].outcome -ne 'success'){throw 'No confirmed selection input'}
 # Battle data does not retain the selected master's name or equipment limit count.
 # Keep those stricter selection modes on their existing exact-owner receipt path.
 if($plan.criteria.MasterName -or $plan.criteria.Mlb -or $plan.criteria.MinLevel -gt 1 -or $plan.criteria.ExactLevel -or $plan.criteria.MinNpLevel -gt 1){throw 'These criteria require the original selection receipt'}
 if($before.status -ne 'matched' -or $before.state -ne 'WaitShowFriend' -or $before.questPhase -ne 1){throw 'Invalid pre-selection state'}
 $chosen=@($before.candidates|Where-Object identity -ceq $plan.selected.identity)
 if($chosen.Count -ne 1 -or (Get-FgoSupportFingerprint $chosen[0]) -cne (Get-FgoSupportFingerprint $plan.selected)){throw 'Selected candidate does not match the saved verified list'}
 if(-not @((Get-FgoSupportMatches $before $plan.criteria)|Where-Object identity -ceq $plan.selected.identity).Count){throw 'Selected candidate does not satisfy the original criteria'}
 # Read-only discovery refreshes current battle locators after the scene transition.
 $raw=& (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $PSScriptRoot 'Read-FgoBattle500.ps1')
 if($LASTEXITCODE -ne 0){throw 'Current battle discovery is unavailable'}
 $ctx=New-FgoFlowContext -Repo $repo
 foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){if([string]$ctx.target.$key -cne [string]$before.$key){throw "Selection process changed: $key"}}
 $saved=Get-Content (Join-Path $repo "artifacts/runtime/fgo-memory/battle-runtime-$($ctx.target.versionCode).json") -Raw|ConvertFrom-Json
 . (Join-Path $repo 'tools/fgo-memory/BattleSchema.ps1')
 if(-not (Test-FgoRuntimeCache $saved $ctx.target $ctx.schemaHash)){throw 'Expired battle locator'}
 $battle=$ctx.reader.ReadBattleSupport([ulong[]]@($saved.owners))
 if($battle.Quest.QuestId -ne $before.questId -or $battle.ServantId -ne $plan.selected.servantId){throw 'Current battle does not match the selected quest/support'}
 if($battle.Equipment.Count -ne $plan.selected.equipment.Count){throw 'Support equipment count differs'}
 foreach($item in $plan.selected.equipment){if(@($battle.Equipment|Where-Object {$_.Slot -eq $item.slot -and $_.Id -eq $item.id -and $_.Level -eq $item.level}).Count -ne 1){throw 'Current support equipment differs from the selection'}}
 . (Join-Path $repo 'tools/fgo-memory/Start-FgoAutomationSession.ps1');Assert-FgoAutomationProcess $ctx
 Save-FgoFlowContext $ctx
 @{status='battle-receipt';source='host-memory';QuestId=$battle.Quest.QuestId;QuestPhase=1;verification='current-owned-battle-support-and-equipment';battle=$battle;gameInputSent=$false}|ConvertTo-Json -Depth 6
}catch{@{status='unavailable';source='host-memory';reason=$_.Exception.GetBaseException().Message;gameInputSent=$false}|ConvertTo-Json -Depth 3;exit 2}
finally{Close-FgoFlowContext $ctx}
