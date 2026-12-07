#requires -Version 7
param([switch]$NoCache)
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent;$lib=Join-Path $repo 'tools/fgo-memory'
try {
 . (Join-Path $lib 'Get-FgoMemoryTarget.ps1');$target=Get-FgoMemoryTarget
 if($target.versionCode -ne 498){throw 'Unsupported FGO version'}
 $resultCachePath=Join-Path $repo 'artifacts/runtime/fgo-memory/result-cache.json'
 $cachedWindow=$null;$cache=$null
 if(-not $NoCache -and (Test-Path -LiteralPath $resultCachePath)){
  $saved=Get-Content $resultCachePath -Raw|ConvertFrom-Json
  if($saved.hostPid -eq $target.hostPid -and ([DateTimeOffset]$saved.hostStartedAt).UtcDateTime -eq ([DateTimeOffset]$target.hostStartedAt).UtcDateTime -and $saved.guestPid -eq $target.guestPid -and $saved.guestStartTicks -eq $target.guestStartTicks){$cache=$saved;$cachedWindow=$saved.resultWindow}
 }
 if(-not $cachedWindow){
  $argsForBattle=@('-NoProfile','-File',(Join-Path $PSScriptRoot 'Read-FgoBattle.ps1'));if($NoCache){$argsForBattle+='-NoCache'}
  $raw=& (Join-Path $PSHOME 'pwsh.exe') @argsForBattle
  if($LASTEXITCODE -ne 0){throw 'Could not discover a result window; no valid result cache and battle memory is unavailable'}
  $battle=$raw|ConvertFrom-Json
  if($battle.battlePhase -ne 'ShowResult'){throw 'The current screen is not a battle result'}
  $cache=Get-Content (Join-Path $repo 'artifacts/runtime/fgo-memory/reader-cache.json') -Raw|ConvertFrom-Json
 }
 if($cache.hostPid -ne $target.hostPid -or ([DateTimeOffset]$cache.hostStartedAt).UtcDateTime -ne ([DateTimeOffset]$target.hostStartedAt).UtcDateTime -or $cache.guestPid -ne $target.guestPid -or $cache.guestStartTicks -ne $target.guestStartTicks){throw 'Expired result context'}
 Add-Type -Path @((Join-Path $lib 'GuestMemory.cs'),(Join-Path $lib 'BattleReader.cs'),(Join-Path $lib 'ResultReader.cs'))
 $root=[FgoGuestMemory+PagingRoot]::new();foreach($p in $cache.root.PSObject.Properties){$root.($p.Name)=$p.Value}
 $schemaFile=Get-Content (Join-Path $lib 'runtime-schema-498.json') -Raw|ConvertFrom-Json
 $schema=[FgoGuestMemory+ClassSpec[]]@($schemaFile.classes|ForEach-Object {
  $c=[FgoGuestMemory+ClassSpec]::new();$c.Name=$_.Name;$c.Namespace=$_.Namespace;$c.InstanceSize=$_.InstanceSize
  foreach($field in $_.Fields){$f=[FgoGuestMemory+FieldSpec]::new();if($null -ne $field.Name){$f.Name=$field.Name};$f.Offset=$field.Offset;$c.Fields.Add($f)};$c
 })
 $sessionClasses=[Collections.Generic.List[FgoGuestMemory+ClassSpec]]::new()
 foreach($savedClass in @($cache.classes)){
  if($null -eq $savedClass){continue};$c=[FgoGuestMemory+ClassSpec]::new()
  foreach($key in @('Name','Namespace','Address','Parent','StaticFields','InstanceSize')){$c.$key=$savedClass.$key}
  foreach($field in $savedClass.Fields){$f=[FgoGuestMemory+FieldSpec]::new();foreach($key in @('Name','NameError','Offset','Type','NamePointer')){if($null -ne $field.$key){$f.$key=$field.$key}};$c.Fields.Add($f)};$sessionClasses.Add($c)
 }
 $reader=[FgoBattleReader]::CreateResultReader($target.hostPid,$root,$schema,$sessionClasses)
 if($cachedWindow){$result=$reader.ReadClearResultWindow([Convert]::ToUInt64($cachedWindow.Substring(2),16))}
 else{
  $result=$reader.ReadClearResult([Convert]::ToUInt64($battle.environment.Substring(2),16))
  $context=@($battle.environments|Where-Object {$_.Address -eq $battle.environment -and $_.Status -eq 'live'})
  if($context.Count -ne 1 -or $result.DataAddress -ne $context[0].DataAddress){throw 'Battle owner changed after discovery'}
 }
 $end=Get-FgoMemoryTarget
 if($end.hostPid -ne $target.hostPid -or $end.hostStartedAt -ne $target.hostStartedAt -or $end.guestPid -ne $target.guestPid -or $end.guestStartTicks -ne $target.guestStartTicks){throw 'Process changed during result read'}
 $cacheTemp=$resultCachePath+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
 @{hostPid=$target.hostPid;hostStartedAt=$target.hostStartedAt;guestPid=$target.guestPid;guestStartTicks=$target.guestStartTicks;root=$root;resultWindow=$result.ResultWindowAddress;classes=@($sessionClasses)}|ConvertTo-Json -Depth 7|Set-Content -Encoding utf8 $cacheTemp
 Move-Item -LiteralPath $cacheTemp -Destination $resultCachePath -Force
 $names=@{};$catalog=Get-Content (Join-Path $lib 'servant-index.json') -Raw|ConvertFrom-Json;foreach($s in $catalog.servants){$names[[string]$s.id]=$s.name}
 function Experience($e){if($null -eq $e){return $null};@{levelBefore=$e.LevelBefore;levelAfter=$e.LevelAfter;pointsBefore=$e.PointsBefore;pointsAfter=$e.PointsAfter;actualGain=$e.ActualGain;levelUp=$e.LevelUp}}
 @{status=$result.Status;source='host-memory';capturedAt=[DateTimeOffset]::Now.ToString('o');deviceId=$target.deviceId;guestPid=$target.guestPid;environment=$result.Environment;resultWindow=$result.ResultWindowAddress;battleId=$result.BattleId;battleResultCode=$result.BattleResultCode;
  screen=$result.Screen;screenState=$result.ScreenState;awaitingTouch=$result.AwaitingTouch;bondsStatus=$result.BondsStatus;baseBondPoints=$result.BaseBondPoints;
  bonds=@($result.Bonds|ForEach-Object {@{displayIndex=$_.DisplayIndex;servantId=$_.ServantId;name=$names[[string]$_.ServantId];servantLevel=$_.ServantLevel;rankBefore=$_.RankBefore;rankAfter=$_.RankAfter;rankUp=$_.RankUp;pointsBefore=$_.PointsBefore;pointsAfter=$_.PointsAfter;awardedPoints=$_.AwardedPoints;basePoints=$_.BasePoints;bonusPoints=$_.BonusPoints;remainingPoints=$_.RemainingPoints;isMax=$_.IsMax;noBond=$_.NoBond}});
  masterExperience=(Experience $result.MasterExperience);mysticCodeExperience=(Experience $result.MysticCodeExperience);defaultExperience=$result.DefaultExperience;
  qp=@{before=$result.QpBefore;after=$result.QpAfter;actualGain=$result.QpGain;phaseClear=$result.PhaseClearQp;firstClear=$result.FirstClearQp};
  drops=@($result.Drops|ForEach-Object {@{index=$_.Index;typeCode=$_.TypeCode;objectId=$_.ObjectId;count=$_.Count;originalCount=$_.OriginalCount;isNew=$_.IsNew;isAdditionalReward=$_.IsAdditionalReward}});
  limitation='Read-only result data. Bond screen values verified; EXP/QP/drop screen comparison and navigation are not yet verified. Drop names and type codes are not mapped.'}|ConvertTo-Json -Depth 6
} catch {
 @{status='unavailable';reason=$_.Exception.Message;bonds=@();drops=@()}|ConvertTo-Json -Depth 4;exit 2
}
