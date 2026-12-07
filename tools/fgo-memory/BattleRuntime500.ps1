# Shares version-pinned metadata validation with the support reader; no old actor offsets.
function New-FgoBattleRuntime500 {
 param([string]$Repo,$Target,[switch]$NoCache,[ulong]$OwnedEnvironment)
 $lib=Join-Path $Repo 'tools/fgo-memory'
 if($Target.versionCode -notin @(500,501,502,503,504,505,506) -or $Target.device.effectiveMemoryMb -ne 6144){throw 'Battle reading requires a verified build (500, 501, 502, 503, 504, 505 or 506) and the registered 6144 MiB profile'}
 . (Join-Path $lib 'BattleSchema.ps1')
 $schemaFile=Get-FgoBattleSchema $Target.versionCode $lib
 if(-not ('FgoRuntimeCatalog' -as [type])){
  Add-Type -Path @('GuestMemory.cs','HostMemory.cs','BattleReader.cs','SkillTargetReader.cs','ResultReader.cs','ResultNavigationReader.cs','AutomationSession.cs','RuntimeDiscovery.cs','SupportReader.cs','SupportMetadata.cs','RuntimeCatalog.cs' | ForEach-Object {Join-Path $lib $_})
 }
 $schemaHash=(Get-FileHash (Join-Path $lib "runtime-schema-$($Target.versionCode).json")).Hash
 $schema=[FgoGuestMemory+ClassSpec[]]@($schemaFile.classes | ForEach-Object {ConvertTo-FgoClass $_})
 $table=$schemaFile.nameTable
 if($table.file -cne "runtime-names-$($Target.versionCode).bin.gz"){throw 'Unexpected runtime metadata table path'}
 $names=[FgoRuntimeCatalog]::Load((Join-Path $lib $table.file),$table.sha256,$table.fileOffset,$table.length)
 $types=[FgoSupportMetadata+TypeEntry[]]@($schemaFile.metadataTypes | ForEach-Object {$t=[FgoSupportMetadata+TypeEntry]::new();$t.Name=$_.Name;$t.NameOffset=$_.NameOffset;$t.InstanceSize=$_.InstanceSize;$t})
 $provider=[FgoSupportMetadata]::new($Target.hostPid,$names,$types)
 $cachePath=Join-Path $Repo "artifacts/runtime/fgo-memory/battle-runtime-$($Target.versionCode).json"
 $root=$null;$environmentClass=0UL;$owners=@();$decision='not-loaded';$session=$null
 try {
  if(-not $NoCache -and (Test-Path -LiteralPath $cachePath)){
   try{
    $saved=Get-Content -LiteralPath $cachePath -Raw | ConvertFrom-Json
    if(Test-FgoRuntimeCache $saved $Target $schemaHash){
     $root=[FgoGuestMemory+PagingRoot]::new();foreach($p in $saved.root.PSObject.Properties){$root.($p.Name)=$p.Value}
     $provider.RestoreMapping($saved.metadataBase,[ulong[]]@($saved.metadataAnchors));$provider.Bind($root)
     $seed=[FgoSupportMetadata+CachedClass[]]@($saved.metadataClasses | ForEach-Object {
      $c=[FgoSupportMetadata+CachedClass]::new();$c.Class=ConvertTo-FgoClass $_.Class
      foreach($key in @('FieldsPointer','NamePointer','NamespacePointer')){$c.$key=$_.$key};$c
     });$provider.Seed($seed)
     $cl=$provider.Describe($saved.environmentClass)
     if($cl.Name -ne 'BattleFieldEnvironmentData'){throw 'Battle environment type changed'}
     $environmentClass=[ulong]$saved.environmentClass;$owners=[ulong[]]@($saved.owners);$decision='reused'
    }else{$decision='expired-process-version-or-schema'}
   }catch{
    $root=$null;$environmentClass=0UL;$owners=@();$decision='invalid-cache'
    $provider.Dispose();$provider=[FgoSupportMetadata]::new($Target.hostPid,$names,$types)
   }
  }
  if(-not $root){
   # Verified navigation and support contexts can supply paging roots. Battle
   # classes, owners and current values are still resolved from the live game.
   foreach($file in @('flow-cache.json','support-cache.json')){
    if($root -or $NoCache){break}
    $path=Join-Path $Repo ('artifacts/runtime/fgo-memory/'+$file)
    if(-not (Test-Path -LiteralPath $path)){continue}
    try{
     $s=Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
     if($file -eq 'flow-cache.json' -and -not (Test-FgoRuntimeCache $s $Target $schemaHash)){throw 'Expired navigation paging context'}
     if($s.versionCode -ne $Target.versionCode -or $s.hostPid -ne $Target.hostPid -or ([DateTimeOffset]$s.hostStartedAt).UtcDateTime -ne ([DateTimeOffset]$Target.hostStartedAt).UtcDateTime -or $s.guestPid -ne $Target.guestPid -or $s.guestStartTicks -ne $Target.guestStartTicks){throw 'Expired paging context'}
     $root=[FgoGuestMemory+PagingRoot]::new();foreach($p in $s.root.PSObject.Properties){$root.($p.Name)=$p.Value}
     $provider.RestoreMapping($s.metadataBase,[ulong[]]@($s.metadataAnchors));$provider.Bind($root)
    }catch{$root=$null}
   }
   if(-not $root){$found=$provider.Discover();$root=$found.Root;$provider.Bind($root)}
  }
  if($OwnedEnvironment){
   $classSession=[FgoGuestMemory+ReadSession]::new($Target.hostPid,$root)
   try{$environmentClass=[BitConverter]::ToUInt64($classSession.ReadVirtual($OwnedEnvironment,8),0)}finally{$classSession.Dispose()}
   $cl=$provider.Describe($environmentClass)
   if($cl.Name -cne 'BattleFieldEnvironmentData'){throw 'Owned battle environment type changed'}
   $owners=[ulong[]]@($OwnedEnvironment)
   $decision='scene-owned'
  }elseif(-not $environmentClass){
   $type=@($types | Where-Object Name -eq 'BattleFieldEnvironmentData');if($type.Count -ne 1){throw 'Missing battle environment anchor'}
   $regions=@([FgoMemoryProbe]::Probe($Target.hostPid,1) | Where-Object {$_.Bytes -ge 6GB -and $_.Bytes -le (6GB+65536)})
   $copies=[FgoRuntimeDiscovery]::ClassCopies($Target.hostPid,$regions)
   $classSession=[FgoGuestMemory+ReadSession]::new($Target.hostPid,$root)
   try{$classes=[FgoRuntimeDiscovery]::LiveClasses($classSession,$copies)}finally{$classSession.Dispose()}
   $matches=@($classes | Where-Object {$_.NamePointer -eq $provider.MetadataBase+[ulong]$type[0].NameOffset -and $_.InstanceSize -eq $type[0].InstanceSize})
   if($matches.Count -ne 1){throw 'Battle environment class is missing or ambiguous'}
   $environmentClass=$matches[0].Address
   $cl=$provider.Describe($environmentClass);$null=[FgoBattleReader]::RestoreFieldNames($cl,$schema)
  }
  # Resolve all version-pinned runtime fields once per session. Current values are never cached.
  $resolver=[Func[ulong,FgoGuestMemory+ClassSpec]]{param($a) [FgoBattleReader]::RestoreFieldNames($provider.Describe($a),$schema)}.GetNewClosure()
  $session=[FgoAutomationSession]::new($Target.hostPid,$root,$resolver,$provider)
  $battle=$null
  if(-not $OwnedEnvironment){
   if($owners.Count){try{$battle=$session.Reader.ReadParty([ulong[]]$owners,$true,$false)}catch{}}
   if($null -eq $battle -or $battle.Status -ne 'matched'){
    $owners=[FgoRuntimeDiscovery]::SupportManagers($Target.hostPid,$root,$environmentClass)
    $battle=$session.Reader.ReadParty([ulong[]]$owners,$true,$false)
   }
  }
  $result=@{target=$Target;session=$session;metadata=$provider;root=$root;environmentClass=$environmentClass;owners=$owners;schemaHash=$schemaHash;cachePath=$cachePath;cacheDecision=$decision;battle=$battle;repo=$Repo;adb=(Join-Path $env:LOCALAPPDATA 'LightDroid/android-sdk/platform-tools/adb.exe')}
  return $result
 }catch{if($session){$session.Dispose()}else{$provider.Dispose()};throw}
}
function Save-FgoBattleRuntime500 {
 param($Context)
 Assert-FgoAutomationProcess $Context
 $t=$Context.target;$path=$Context.cachePath;$temp=$path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
 # The old class descriptions remain immutable within the verified process. Each
 # seeded description is checked again against its live header/field tuples on use.
 $classes=@($Context.metadata.CapturedClasses())
 New-Item -ItemType Directory -Force (Split-Path $path -Parent) | Out-Null
 @{versionCode=$t.versionCode;deviceId=$t.deviceId;hostPid=$t.hostPid;hostStartedAt=$t.hostStartedAt;guestPid=$t.guestPid;guestStartTicks=$t.guestStartTicks;
   schemaHash=$Context.schemaHash;root=$Context.root;environmentClass=$Context.environmentClass;owners=@($Context.owners);metadataBase=$Context.metadata.MetadataBase;metadataAnchors=@($Context.metadata.Anchors);metadataClasses=$classes} | ConvertTo-Json -Depth 9 | Set-Content -LiteralPath $temp -Encoding utf8
 [IO.File]::Move($temp,$path,$true)
}
