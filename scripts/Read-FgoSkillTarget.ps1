#requires -Version 7
param([Parameter(Mandatory)][string]$Environment)
$ErrorActionPreference='Stop';$repo=Split-Path $PSScriptRoot -Parent;$lib=Join-Path $repo 'tools/fgo-memory'
try{
 . (Join-Path $lib 'Get-FgoMemoryTarget.ps1');$t=Get-FgoMemoryTarget
 $cache=Get-Content (Join-Path $repo 'artifacts/runtime/fgo-memory/reader-cache.json') -Raw|ConvertFrom-Json
 if($t.versionCode -ne 498 -or $cache.hostPid -ne $t.hostPid -or ([DateTimeOffset]$cache.hostStartedAt).UtcDateTime -ne ([DateTimeOffset]$t.hostStartedAt).UtcDateTime -or $cache.guestPid -ne $t.guestPid -or $cache.guestStartTicks -ne $t.guestStartTicks){throw 'Expired target reader context'}
 Add-Type -Path @((Join-Path $lib 'GuestMemory.cs'),(Join-Path $lib 'BattleReader.cs'),(Join-Path $lib 'SkillTargetReader.cs'))
 $root=[FgoGuestMemory+PagingRoot]::new();foreach($p in $cache.root.PSObject.Properties){$root.($p.Name)=$p.Value}
 $schemaFile=Get-Content (Join-Path $lib 'runtime-schema-498.json') -Raw|ConvertFrom-Json
 $schema=[FgoGuestMemory+ClassSpec[]]@($schemaFile.classes|ForEach-Object {$cl=[FgoGuestMemory+ClassSpec]::new();$cl.Name=$_.Name;$cl.Namespace=$_.Namespace;$cl.InstanceSize=$_.InstanceSize;foreach($field in $_.Fields){$f=[FgoGuestMemory+FieldSpec]::new();if($null -ne $field.Name){$f.Name=$field.Name};$f.Offset=$field.Offset;$cl.Fields.Add($f)};$cl})
 $state=([FgoBattleReader]::CreateSkillTargetReader($t.hostPid,$root,$schema)).ReadSkillTarget([Convert]::ToUInt64(($Environment -replace '^0x',''),16))
 $end=Get-FgoMemoryTarget
 if($end.hostPid -ne $t.hostPid -or $end.hostStartedAt -ne $t.hostStartedAt -or $end.guestPid -ne $t.guestPid -or $end.guestStartTicks -ne $t.guestStartTicks){throw 'Process changed during target read'}
 @{status=$state.Status;environment=$state.Environment;dataAddress=$state.DataAddress;windowAddress=$state.WindowAddress;useObjectAddress=$state.UseObjectAddress;guestPid=$t.guestPid;turn=$state.Turn;wave=$state.Wave;battlePhase=$state.BattlePhase;playerPhase=$state.PlayerPhase;windowState=$state.WindowState;isSelected=$state.IsSelected;title=$state.Title;
  sourcePosition=$state.SourcePosition;sourceUniqueId=$state.SourceUniqueId;sourceServantId=$state.SourceServantId;skillNumber=$state.SkillNumber;skillId=$state.SkillId;cooldown=$state.Cooldown;selectedTargetIds=@($state.SelectedTargetIds);
  executionObjectAddress=$state.ExecutionObjectAddress;executionMatchesPending=$state.ExecutionMatchesPending;executedTargetIds=@($state.ExecutedTargetIds);
  targets=@($state.Targets|ForEach-Object {@{dialogIndex=$_.DialogIndex;position=$_.Position;uniqueId=$_.UniqueId;servantId=$_.ServantId;hp=$_.Hp}})}|ConvertTo-Json -Depth 5
}catch{@{status='unavailable';reason=$_.Exception.Message;targets=@();selectedTargetIds=@()}|ConvertTo-Json -Depth 3;exit 2}
