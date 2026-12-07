function Test-FgoRetryableLoginDiscoveryFailure {
 param([string]$Reason)
 if($Reason -ceq 'Game metadata is not ready: no candidate mapping has eight independent type anchors'){return $true}
 $match=[regex]::Match($Reason,'^Missing or ambiguous UI/scene/data runtime types \(UIPanel=(\d+), AvalonSceneManager=(\d+), DataManager=(\d+);')
 if(-not $match.Success){return $false}
 $counts=@(1..3|ForEach-Object {[int]$match.Groups[$_].Value})
 return (@($counts|Where-Object {$_ -eq 0}).Count -gt 0 -and @($counts|Where-Object {$_ -gt 1}).Count -eq 0)
}
function Test-FgoRetryableLoginTimeout {
 param([string]$Reason,[bool]$InputSent)
 return (-not $InputSent -and $Reason -ceq 'Login did not reach a supported game scene')
}
function New-FgoFlowContext {
 param([string]$Repo,[switch]$NoCache)
 $lib=Join-Path $Repo 'tools/fgo-memory'
 . (Join-Path $lib 'Get-FgoMemoryTarget.ps1')
 . (Join-Path $lib 'Start-FgoAutomationSession.ps1')
 . (Join-Path $lib 'BattleSchema.ps1')
 $target=Get-FgoMemoryTarget
 if($target.versionCode -notin @(500,501,502,503,504,505,506) -or $target.device.effectiveMemoryMb -ne 6144){throw 'Flow reader requires a verified FGO build (500, 501, 502, 503, 504, 505 or 506) and the registered 6144 MiB device'}
 if(-not ('FgoFlowReader' -as [type])){Add-Type -Path @('GuestMemory.cs','HostMemory.cs','RuntimeDiscovery.cs','SupportReader.cs','SupportMetadata.cs','RuntimeCatalog.cs','FlowReader.cs','FlowShop.cs','FlowQuest.cs','FlowFriendSummon.cs','EventReader.cs','EventMapReader.cs','EventMapIoriPartyReader.cs','EventPartyRouteReader.cs','EventKingRaidReader.cs','EventPointNpcPartyReader.cs','EventPointNpRewardReader.cs','EventPointFarmReader.cs','EventTenthIoriReader.cs','EventTwelfthIoriReader.cs','EventMapMissionReader.cs','EventMissionServantReward.cs','EventFemaleMissionReader.cs','EventMachineMissionReader.cs','EventTerminalRewards.cs','EventRequiredDefenseReader.cs','EventLaterDefenseReader.cs','EventHumanoidMissionReader.cs','EventKingMissionReader.cs','EventMissionEfficiencyReader.cs' | ForEach-Object {Join-Path $lib $_})}
 $schemaPath=Join-Path $lib "runtime-schema-$($target.versionCode).json";$schemaHash=(Get-FileHash $schemaPath).Hash
 $schema=Get-FgoBattleSchema $target.versionCode $lib;$table=$schema.nameTable
 if($table.file -cne "runtime-names-$($target.versionCode).bin.gz"){throw 'Unexpected runtime metadata table path'}
 $names=[FgoRuntimeCatalog]::Load((Join-Path $lib $table.file),$table.sha256,$table.fileOffset,$table.length)
 $types=[FgoSupportMetadata+TypeEntry[]]@($schema.metadataTypes | ForEach-Object {$v=[FgoSupportMetadata+TypeEntry]::new();$v.Name=$_.Name;$v.NameOffset=$_.NameOffset;$v.InstanceSize=$_.InstanceSize;$v})
 $provider=[FgoSupportMetadata]::new($target.hostPid,$names,$types);$session=$null
 $cachePath=Join-Path $Repo 'artifacts/runtime/fgo-memory/flow-cache.json';$root=$null;$named=@();$decision='cold'
 try {
  if(-not $NoCache -and (Test-Path $cachePath)){
   try {
    $saved=Get-Content $cachePath -Raw | ConvertFrom-Json
    if(-not (Test-FgoRuntimeCache $saved $target $schemaHash)){throw 'Expired flow cache'}
    $root=[FgoGuestMemory+PagingRoot]::new();foreach($p in $saved.root.PSObject.Properties){$root.($p.Name)=$p.Value}
    $provider.RestoreMapping($saved.metadataBase,[ulong[]]$saved.metadataAnchors);$provider.Bind($root)
    $seeds=[FgoSupportMetadata+CachedClass[]]@($saved.metadataClasses | ForEach-Object {$v=[FgoSupportMetadata+CachedClass]::new();$v.Class=ConvertTo-FgoClass $_.Class;foreach($key in @('FieldsPointer','NamePointer','NamespacePointer')){$v.$key=$_.$key};$v})
    $provider.Seed($seeds);$named=@($saved.namedClasses);$decision='reused'
   }catch{$root=$null;$named=@();$decision='expired-or-invalid';$provider.Dispose();$provider=[FgoSupportMetadata]::new($target.hostPid,$names,$types)}
  }
  if(-not $root){
   $regions=@([FgoMemoryProbe]::Probe($target.hostPid,1)|Where-Object {$_.Bytes -ge 6GB -and $_.Bytes -le (6GB+65536)})
   if($regions.Count -ne 1){throw 'Expected one 6 GiB guest RAM mapping'}
   $all=[FgoRuntimeDiscovery]::ClassCopies($target.hostPid,$regions)
   $mappings=@($provider.RuntimeMappings($all));$verified=@()
   if(-not $mappings.Count){throw 'Game metadata is not ready: no candidate mapping has eight independent type anchors'}
   foreach($mapping in $mappings){
    $provider.RestoreMapping($mapping.MetadataBase,$mapping.Anchors);$valid=@{}
    foreach($name in @('UILabel','PlayMakerFSM','SceneRootComponent','Object')){
     $type=@($types | Where-Object Name -eq $name)
     if($type.Count -ne 1){continue}
     $candidates=@($mapping.Candidates | Where-Object {$_.NamePointer -eq $mapping.MetadataBase+[ulong]$type[0].NameOffset -and $_.InstanceSize -eq $type[0].InstanceSize})
     foreach($c in $candidates){
      $roots=[FgoGuestMemory]::FindRoots($target.hostPid,[Convert]::ToUInt64($regions[0].Address.Substring(2),16),$regions[0].Bytes,$c.Address,[ulong[]]@($c.HostAddress -band ([ulong]::MaxValue-4095)))
      if($roots.Count -gt 16){continue}
      foreach($possible in $roots){try{$provider.Bind($possible);$valid["$($possible.RamHost)/$($possible.RootPhysical)"]=$possible}catch{}}
      if($valid.Count){break}
     }
     if($valid.Count){break}
    }
    foreach($possible in $valid.Values){$verified+=@(@{root=$possible;mapping=$mapping})}
   }
   if($verified.Count -ne 1){throw "Expected one verified game address space, found $($verified.Count) across $($mappings.Count) candidate metadata mappings"}
   $root=$verified[0].root;$mapping=$verified[0].mapping
   $provider.RestoreMapping($mapping.MetadataBase,$mapping.Anchors);$provider.Bind($root)
   $lookup=@{};foreach($n in $names){$lookup[[ulong]($provider.MetadataBase+[ulong]$n.Offset)]=$n.Value}
   $session=[FgoGuestMemory+ReadSession]::new($target.hostPid,$root)
   $candidates=[FgoRuntimeDiscovery+ClassCandidate[]]@($all|Where-Object {$lookup.ContainsKey($_.NamePointer)})
   $live=[FgoRuntimeDiscovery]::LiveClasses($session,$candidates)
   $named=@(foreach($c in $live){@{name=$lookup[$c.NamePointer];address=$c.Address;size=$c.InstanceSize}})
  }
  $panel=@($named | Where-Object name -eq 'UIPanel');$scene=@($named | Where-Object name -eq 'AvalonSceneManager');$data=@($named|Where-Object name -eq 'DataManager')
  if($panel.Count -ne 1 -or $scene.Count -ne 1 -or $data.Count -ne 1){throw "Missing or ambiguous UI/scene/data runtime types (UIPanel=$($panel.Count), AvalonSceneManager=$($scene.Count), DataManager=$($data.Count); guestPid=$($target.guestPid), metadataBase=0x$('{0:X}' -f $provider.MetadataBase))"}
  if(-not $session){$session=[FgoGuestMemory+ReadSession]::new($target.hostPid,$root)}
  $read=[Func[ulong,int,byte[]]]{param($a,$n)$session.ReadVirtual($a,$n)}.GetNewClosure()
  $describe=[Func[ulong,FgoGuestMemory+ClassSpec]]{param($a)$provider.Describe($a)}.GetNewClosure()
  $uiRoot=@($named|Where-Object name -eq 'UIRoot');if($uiRoot.Count -ne 1){throw 'Missing or ambiguous UIRoot runtime type'}
  $reader=[FgoFlowReader]::new($read,$describe,$panel[0].address,$scene[0].address,$data[0].address,$uiRoot[0].address)
  return @{target=$target;repo=$Repo;root=$root;metadata=$provider;session=$session;reader=$reader;namedClasses=$named;cachePath=$cachePath;schemaHash=$schemaHash;cacheDecision=$decision;adb=(Join-Path $env:LOCALAPPDATA 'LightDroid/android-sdk/platform-tools/adb.exe')}
 }catch{if($session){$session.Dispose()};$provider.Dispose();throw}
}
function Save-FgoFlowContext($Context){
 . (Join-Path $Context.repo 'tools/fgo-memory/Start-FgoAutomationSession.ps1')
 Assert-FgoAutomationProcess $Context
 $t=$Context.target;$path=$Context.cachePath;$temporary=$path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
 New-Item -ItemType Directory -Force (Split-Path $path -Parent) | Out-Null
 @{versionCode=$t.versionCode;deviceId=$t.deviceId;hostPid=$t.hostPid;hostStartedAt=$t.hostStartedAt;guestPid=$t.guestPid;guestStartTicks=$t.guestStartTicks;
 schemaHash=$Context.schemaHash;root=$Context.root;metadataBase=$Context.metadata.MetadataBase;metadataAnchors=$Context.metadata.Anchors;namedClasses=$Context.namedClasses;metadataClasses=@($Context.metadata.CapturedClasses())} | ConvertTo-Json -Depth 9 | Set-Content -LiteralPath $temporary -Encoding utf8
 [IO.File]::Move($temporary,$path,$true)
}
function Resolve-FgoFlowSingletonClass {
 param($Context,[ValidateSet('CommonUI','ScriptManager')][string]$Name)
 Assert-FgoFlowReadTarget $Context
 $classes=@($Context.namedClasses|Where-Object name -CEQ $Name)
 if($classes.Count -eq 0){
  $lib=Join-Path $Context.repo 'tools/fgo-memory'
  . (Join-Path $lib 'BattleSchema.ps1')
  $schema=Get-FgoBattleSchema $Context.target.versionCode $lib;$table=$schema.nameTable
  $names=[FgoRuntimeCatalog]::Load((Join-Path $lib $table.file),$table.sha256,$table.fileOffset,$table.length)
  $entries=@($names|Where-Object Value -CEQ $Name)
  if($entries.Count -ne 1){throw "The $Name metadata name is missing or ambiguous"}
  $found=[FgoRuntimeDiscovery]::NamedClassReferences($Context.target.hostPid,$Context.root,($Context.metadata.MetadataBase+[ulong]$entries[0].Offset))
  foreach($candidate in $found){
   $type=$Context.metadata.Describe($candidate.Address)
   if($type.Name -cne $Name){throw "The $Name metadata identity changed"}
   $classes+=@(@{name=$type.Name;address=$type.Address;size=$type.InstanceSize})
  }
 }
 if($classes.Count -ne 1){throw "The $Name class is missing or ambiguous"}
 $address=[ulong]$classes[0].address
 $type=$Context.metadata.Describe($address)
 if($type.Name -cne $Name -or $type.InstanceSize -ne $classes[0].size){throw "The $Name metadata identity changed"}
 $null=$Context.reader.Singleton($address)
 Assert-FgoFlowReadTarget $Context
 if(-not @($Context.namedClasses|Where-Object name -CEQ $Name).Count){$Context.namedClasses+=@($classes[0])}
 return $address
}
function Resolve-FgoFlowCommonUiClass($Context){return Resolve-FgoFlowSingletonClass $Context 'CommonUI'}
function Read-FgoFlowSnapshot($Context){
 $last=$null;$failures=[Collections.Generic.List[object]]::new()
 for($attempt=0;$attempt -lt 5;$attempt++){
  try{$value=$Context.reader.Read();$Context.metadata.Seed($Context.metadata.CapturedClasses());$Context.lastSnapshotFailure=$null;return $value}catch{
   $last=$_.Exception.GetBaseException().Message
   $failures.Add(@{attempt=$attempt+1;reason=$last;exception=$_.Exception.ToString();scriptStack=$_.ScriptStackTrace})
   Start-Sleep -Milliseconds 200
  }
 }
 # Keep the outer exception chain: the base message alone drops metadata
 # addresses and the caller which distinguishes a scene from a widget failure.
 $Context.lastSnapshotFailure=@{reason=$last;at=[DateTimeOffset]::UtcNow.ToString('o');attempts=@($failures.ToArray());gameInputSent=$false}
 if($Context.eventPath){
  try{
   $path=Join-Path (Split-Path -Parent $Context.eventPath) ('snapshot-failure-'+[guid]::NewGuid().ToString('N')+'.json')
   $Context.lastSnapshotFailure|ConvertTo-Json -Depth 6|Set-Content -LiteralPath $path -Encoding utf8
   $Context.lastSnapshotFailure.path=$path
  }catch{$Context.lastSnapshotFailure.recordingError=$_.Exception.Message}
 }
 throw "Flow snapshot unavailable: $last"
}
function Assert-FgoFlowReadTarget($Context){
 . (Join-Path $Context.repo 'tools/fgo-memory/Start-FgoAutomationSession.ps1')
 Assert-FgoAutomationProcess $Context
}
function Read-FgoFlowScene($Context){
 # Scene transitions need no widget traversal. Inputs still use full snapshots.
 return $Context.reader.ReadScene()
}
function Close-FgoFlowContext($Context){if($Context){$Context.session.Dispose();$Context.metadata.Dispose()}}
function Read-FgoFlowData {
 param($Context,[ValidateSet('Terminal','GrandClasses','Shop','Inventory','ExchangeConfirmation','PartyQuest')][string]$Kind)
 $method='Read'+$Kind;$last=$null
 for($attempt=0;$attempt -lt 12;$attempt++){
  try{return $Context.reader.$method()}catch{$last=$_.Exception.GetBaseException().Message}
  Start-Sleep -Milliseconds 250
 }
 throw "Memory data is not stable ($Kind): $last"
}
function Read-FgoCurrentBattleQuest($Context){
 . (Join-Path $Context.repo 'tools/fgo-memory/BattleSchema.ps1')
 $path=Join-Path $Context.repo "artifacts/runtime/fgo-memory/battle-runtime-$($Context.target.versionCode).json"
 $saved=Get-Content -LiteralPath $path -Raw|ConvertFrom-Json
 if(-not (Test-FgoRuntimeCache $saved $Context.target $Context.schemaHash)){throw 'Battle locator is from another process or build'}
 return $Context.reader.ReadBattleQuest([ulong[]]@($saved.owners))
}






