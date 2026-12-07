#requires -Version 7
param([switch]$NoCache,[switch]$Cards,[string]$BaseUrl='http://127.0.0.1:5077')
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
$lib=Join-Path $repo 'tools/fgo-memory'
. (Join-Path $lib 'Get-FgoMemoryTarget.ps1')
$target=Get-FgoMemoryTarget -BaseUrl $BaseUrl
if($target.versionCode -in @(500,501,502,503,504,505,506)){
 & (Join-Path $PSHOME 'pwsh.exe') -NoProfile -File (Join-Path $PSScriptRoot 'Read-FgoBattle500.ps1') -Cards:$Cards -NoCache:$NoCache -BaseUrl $BaseUrl
 exit $LASTEXITCODE
}
Add-Type -Path @((Join-Path $lib 'HostMemory.cs'),(Join-Path $lib 'GuestMemory.cs'),(Join-Path $lib 'BattleReader.cs'))
$schemaFile=Get-Content (Join-Path $lib 'runtime-schema-498.json') -Raw|ConvertFrom-Json
if($target.versionCode -ne $schemaFile.versionCode){throw 'Installed FGO version is not supported by the verified runtime schema'}
$schema=[FgoGuestMemory+ClassSpec[]]@($schemaFile.classes|ForEach-Object {
 $c=[FgoGuestMemory+ClassSpec]::new();$c.Name=$_.Name;$c.Namespace=$_.Namespace;$c.InstanceSize=$_.InstanceSize
 foreach($field in $_.Fields){$f=[FgoGuestMemory+FieldSpec]::new();if($null -ne $field.Name){$f.Name=$field.Name};$f.Offset=$field.Offset;$c.Fields.Add($f)}
 $c
})
$cacheDir=Join-Path $repo 'artifacts/runtime/fgo-memory'
New-Item -ItemType Directory -Force -Path $cacheDir|Out-Null
$cachePath=Join-Path $cacheDir 'reader-cache.json'
$cache=$null;$root=$null;$owners=@();$discovered=$false
if(-not $NoCache -and (Test-Path -LiteralPath $cachePath)){
 try{
  $saved=Get-Content -LiteralPath $cachePath -Raw|ConvertFrom-Json
  if($saved.hostPid -eq $target.hostPid -and ([DateTimeOffset]$saved.hostStartedAt).UtcDateTime -eq ([DateTimeOffset]$target.hostStartedAt).UtcDateTime -and $saved.guestPid -eq $target.guestPid -and $saved.guestStartTicks -eq $target.guestStartTicks){
   $root=[FgoGuestMemory+PagingRoot]::new();foreach($p in $saved.root.PSObject.Properties){$root.($p.Name)=$p.Value}
   if([FgoGuestMemory]::DescribeClass($target.hostPid,$root,[uint64]$saved.actorClass).Name -ne 'BattleServantData'){throw 'Cached runtime type no longer matches'}
   $cache=$saved;$owners=[uint64[]]@($saved.owners)
  }
 }catch{$cache=$null;$root=$null}
}
$result=$null
if($root){
 try{$result=([FgoBattleReader]::new($target.hostPid,$root,$schema)).ReadParty([uint64[]]$owners,$true,[bool]$Cards)}catch{$result=$null}
}
if($null -eq $result -or $result.Status -ne 'matched'){
 $discovered=$true
 $regions=[FgoMemoryProbe]::Probe($target.hostPid,1)
 $candidates=[FgoMemoryProbe]::Discover($target.hostPid,$regions,4096)
 if($candidates.Count -eq 0){@{status='unavailable';reason='No battle structure found';members=@();enemies=@()}|ConvertTo-Json;exit 2}
 $actorTypes=@($candidates|ForEach-Object {[uint64]$_.Words[37]+([uint64]$_.Words[38] -shl 32)}|Sort-Object -Unique)
 if(-not $root){
  $validRoots=@()
  foreach($actorType in $actorTypes){foreach($region in $regions){
   $ramBase=[Convert]::ToUInt64($region.Address.Substring(2),16)
   $pages=[FgoGuestMemory]::FindClassPages($target.hostPid,$ramBase,$region.Bytes,$actorType)
   if(-not $pages.Count){continue}
   $possible=[FgoGuestMemory]::FindRoots($target.hostPid,$ramBase,$region.Bytes,$actorType,$pages)
   foreach($possibleRoot in $possible){
    try{if([FgoGuestMemory]::DescribeClass($target.hostPid,$possibleRoot,$actorType).Name -eq 'BattleServantData'){$validRoots+=@{root=$possibleRoot;actorClass=$actorType}}}catch{}
   }
  }}
  if($validRoots.Count -ne 1){@{status='unavailable';reason='Could not uniquely reconstruct the game address space';rootCount=$validRoots.Count;members=@();enemies=@()}|ConvertTo-Json;exit 2}
  $root=$validRoots[0].root;$actorClass=$validRoots[0].actorClass
 }else{$actorClass=[uint64]$cache.actorClass}
 $owners=@($candidates|Where-Object {([uint64]$_.Words[37]+([uint64]$_.Words[38] -shl 32)) -eq $actorClass}|ForEach-Object {[uint64]$_.Words[299]+([uint64]$_.Words[300] -shl 32)}|Where-Object {$_ -ne 0}|Sort-Object -Unique)
 $result=([FgoBattleReader]::new($target.hostPid,$root,$schema)).ReadParty([uint64[]]$owners,$true,[bool]$Cards)
 $cache=@{hostPid=$target.hostPid;hostStartedAt=$target.hostStartedAt;guestPid=$target.guestPid;guestStartTicks=$target.guestStartTicks;actorClass=$actorClass;root=$root;owners=$owners}
}
$end=Get-FgoMemoryTarget -BaseUrl $BaseUrl
if($end.hostPid -ne $target.hostPid -or $end.hostStartedAt -ne $target.hostStartedAt -or $end.guestPid -ne $target.guestPid -or $end.guestStartTicks -ne $target.guestStartTicks){throw 'FGO process changed while reading'}
if($result.Status -ne 'matched'){
 @{status=$result.Status;reason=$result.Reason;environments=$result.Environments;members=@();enemies=@()}|ConvertTo-Json -Depth 5;exit 2
}
# Publish cache only after binding and semantic checks succeed. Never cache HP, NP, or party membership.
$temporary=Join-Path $cacheDir ('cache-'+[guid]::NewGuid().ToString('N')+'.json')
$cache|ConvertTo-Json -Depth 6|Set-Content -Encoding utf8 $temporary
Move-Item -LiteralPath $temporary -Destination $cachePath -Force
$index=@{};$catalog=Get-Content (Join-Path $lib 'servant-index.json') -Raw|ConvertFrom-Json
foreach($svt in $catalog.servants){$index[[string]$svt.id]=$svt.name}
$members=@($result.Members|ForEach-Object {@{skills=@($_.Skills|ForEach-Object {@{number=$_.Number;skillId=$_.SkillId;level=$_.Level;cooldown=$_.Cooldown;sealedTurns=$_.SealedTurns;canExecute=$_.CanExecute}});position=$_.Position;slot=$_.Slot;servantId=$_.ServantId;name=$index[[string]$_.ServantId];uniqueId=$_.UniqueId;hp=$_.Hp;maxHp=$_.MaxHp;maxHpKind='base-before-buffs';npRaw=$_.NpRaw;npPercent=$_.NpPercent;npDisplayPercent=[Math]::Floor($_.NpPercent)}})
$enemies=@($result.Enemies|ForEach-Object {@{slot=$_.Slot;uniqueId=$_.UniqueId;servantId=$_.ServantId;name=$_.Name;hp=$_.Hp;maxHp=$_.MaxHp;maxHpKind='base-before-buffs';charge=$_.Charge;maxCharge=$_.MaxCharge;chargeRemaining=$_.ChargeRemaining}})
@{cardsStatus=$result.CardsStatus;cards=@($result.Cards|ForEach-Object {@{key=$_.Key;index=$_.Index;kind=$_.Kind;type=$_.Type;ownerPosition=$_.OwnerPosition;ownerUniqueId=$_.OwnerUniqueId;servantId=$_.ServantId;treasureDeviceId=$_.TreasureDeviceId;criticalPercent=$_.CriticalPercent;canSelect=$_.CanSelect;selected=$_.Selected}});selectedCards=@($result.SelectedCards);cardSelectionLimit=$result.CardSelectionLimit;masterSkills=@($result.MasterSkills|ForEach-Object {@{number=$_.Number;skillId=$_.SkillId;level=$_.Level;cooldown=$_.Cooldown;sealedTurns=$_.SealedTurns;canExecute=$_.CanExecute}});status='auto-discovered';enemies=$enemies;source='host-memory';capturedAt=[DateTimeOffset]::Now.ToString('o');deviceId=$target.deviceId;guestPid=$target.guestPid;rediscovered=$discovered;members=$members;playerCount=$result.PlayerCount;battlePhase=$result.BattlePhase;turn=$result.Turn;wave=$result.Wave;environment=$result.EnvironmentAddress;environments=$result.Environments;nameSource=$catalog.source;limitation='Read-only, sequential observations of the supported runtime layout; no image recognition or user-supplied values.'}|ConvertTo-Json -Depth 6





