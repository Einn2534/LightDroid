#requires -Version 7.0
[CmdletBinding()]
param([switch]$NoCache, [switch]$BoundRowsOnly, [switch]$Layout, [string]$ReceiptManager, [string]$ReceiptRoot, [string]$BaseUrl='http://127.0.0.1:5077', [switch]$AsObject, [hashtable]$ReadSession,
 [ValidatePattern('^0x[0-9A-Fa-f]{1,16}$')][string]$OwnedManager,[ValidatePattern('^0x[0-9A-Fa-f]{1,16}$')][string]$OwnedRoot)
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
$lib=Join-Path $repo 'tools/fgo-memory'
# Other readers compile GuestMemory into a different in-memory assembly. A fresh
# PowerShell keeps their types intact and avoids duplicate Add-Type definitions.
$loadedTypes=@('FgoSupportReader','FgoGuestMemory','FgoMemoryProbe','FgoRuntimeDiscovery','FgoSupportMetadata' | Where-Object { $_ -as [type] })
if ($loadedTypes.Count -gt 0 -and $loadedTypes.Count -lt 5) {
    if($AsObject){throw 'In-process support reading requires one compatible reader assembly'}
    $forward=@('-NoProfile','-File',$PSCommandPath,'-BaseUrl',$BaseUrl)
    if ($NoCache) { $forward+='-NoCache' }
    if ($BoundRowsOnly) { $forward+='-BoundRowsOnly' }
    if ($Layout) { $forward+='-Layout' }
    if ($ReceiptManager) { $forward+=@('-ReceiptManager',$ReceiptManager) }
    if ($ReceiptRoot) { $forward+=@('-ReceiptRoot',$ReceiptRoot) }
    if ($OwnedManager) { $forward+=@('-OwnedManager',$OwnedManager) }
    if ($OwnedRoot) { $forward+=@('-OwnedRoot',$OwnedRoot) }
    & (Join-Path $PSHOME 'pwsh.exe') @forward
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    return
}
$reader=$null;$metadata=$null;$cacheDecision='not-loaded';$rediscovered=$false;$keepMetadata=$false
function Write-SupportResult($Value){if($AsObject){return $Value};$Value|ConvertTo-Json -Depth 8}
try {
    . (Join-Path $lib 'Get-FgoMemoryTarget.ps1')
    $target=Get-FgoMemoryTarget -BaseUrl $BaseUrl
    if ($target.device.effectiveMemoryMb -ne 6144) { throw 'Support discovery requires the verified 6144 MiB Android profile' }
    if([bool]$OwnedManager -ne [bool]$OwnedRoot -or ($OwnedManager -and $target.versionCode -ne 506)){throw 'Owned support location requires a paired manager/root and build506'}
    $cacheDir=Join-Path $repo 'artifacts/runtime/fgo-memory'
    $cachePath=Join-Path $cacheDir 'support-cache.json'
    $context=$null;$result=$null
    if($ReadSession -and $ReadSession.initialized){
        if(-not $AsObject -or $NoCache -or $ReadSession.repo -cne $repo -or $ReadSession.baseUrl -cne $BaseUrl){throw 'Support read session configuration changed'}
        foreach($key in @('deviceId','hostPid','hostStartedAt','guestPid','guestStartTicks','versionCode')){
            if([string]$ReadSession.target.$key -cne [string]$target.$key){throw "Support read session process changed: $key"}
        }
        $schemaHash=(Get-FileHash -LiteralPath (Join-Path $lib "support-schema-$($target.versionCode).json")).Hash
        if($ReadSession.schemaHash -cne $schemaHash){throw 'Support read session schema changed'}
        $schema=$ReadSession.schema;$metadata=$ReadSession.metadata;$context=$ReadSession.context
        # Reuse only schema/discovery work. Rebind live page tables and verify
        # metadata anchors before creating a fresh reader for each snapshot.
        if($metadata){$metadata.Seed($metadata.CapturedClasses());$metadata.Bind($context.Root)}
        $cacheDecision='session-reused'
    }else{
    . (Join-Path $lib 'SupportSchema.ps1')
    $schemaFile=Get-FgoSupportSchema -VersionCode $target.versionCode -LibraryPath $lib
    if (($Layout -or $ReceiptManager) -and $target.versionCode -notin @(500,501,502,503,504,505,506)) { throw 'Support selection geometry requires a verified build (500, 501, 502, 503, 504, 505 or 506)' }
    $schemaHash=(Get-FileHash -LiteralPath (Join-Path $lib "support-schema-$($target.versionCode).json")).Hash
    if (-not ('FgoSupportReader' -as [type])) {
        $sources=@('HostMemory.cs','GuestMemory.cs','RuntimeDiscovery.cs','SupportReader.cs','SupportMetadata.cs')
        # Selection may refresh the support list through FlowRuntime later in
        # this same process. Compile its shared types in one assembly up front.
        if($AsObject){$sources+=@('RuntimeCatalog.cs','FlowReader.cs','FlowShop.cs','FlowQuest.cs','EventReader.cs','EventMapReader.cs','EventMapMissionReader.cs')}
        Add-Type -Path @($sources | ForEach-Object { Join-Path $lib $_ })
    }
    $schema=[FgoGuestMemory+ClassSpec[]]@($schemaFile.classes | ForEach-Object {
        $c=[FgoGuestMemory+ClassSpec]::new();$c.Name=$_.Name;$c.Namespace=$_.Namespace;$c.InstanceSize=$_.InstanceSize
        foreach($entry in $_.Fields){$f=[FgoGuestMemory+FieldSpec]::new();$f.Name=$entry.Name;$f.Offset=$entry.Offset;$c.Fields.Add($f)}
        $c
    })
    if ($schemaFile.metadataNames) {
        $names=[FgoSupportMetadata+NameEntry[]]@($schemaFile.metadataNames | ForEach-Object {
            $n=[FgoSupportMetadata+NameEntry]::new();$n.Offset=$_.offset;$n.Value=$_.value;$n
        })
        $types=[FgoSupportMetadata+TypeEntry[]]@($schemaFile.metadataTypes | ForEach-Object {
            $t=[FgoSupportMetadata+TypeEntry]::new();$t.Name=$_.Name;$t.NameOffset=$_.NameOffset;$t.InstanceSize=$_.InstanceSize;$t
        })
        $metadata=[FgoSupportMetadata]::new($target.hostPid,$names,$types)
    }
    if($NoCache){$cacheDecision='disabled'}
    if (-not $NoCache -and (Test-Path -LiteralPath $cachePath)) {
        try {
            $saved=Get-Content -LiteralPath $cachePath -Raw | ConvertFrom-Json
            if ($saved.hostPid -eq $target.hostPid -and ([DateTimeOffset]$saved.hostStartedAt).UtcDateTime -eq ([DateTimeOffset]$target.hostStartedAt).UtcDateTime -and
                $saved.guestPid -eq $target.guestPid -and $saved.guestStartTicks -eq $target.guestStartTicks -and $saved.versionCode -eq $target.versionCode) {
                $context=[FgoRuntimeDiscovery+SupportContext]::new()
                $context.Root=[FgoGuestMemory+PagingRoot]::new();foreach($p in $saved.root.PSObject.Properties){$context.Root.($p.Name)=$p.Value}
                $context.ManagerClass=$saved.managerClass;$context.Managers=[ulong[]]@($saved.managers)
                if ($metadata) {
                    if ($saved.schemaHash -ne $schemaHash) { throw 'Support metadata catalog changed' }
                    $metadata.RestoreMapping($saved.metadataBase,[ulong[]]@($saved.metadataAnchors))
                    $metadata.Bind($context.Root)
                    $cachedClasses=[FgoSupportMetadata+CachedClass[]]@($saved.metadataClasses | Where-Object { $null -ne $_ } | ForEach-Object {
                        $entry=[FgoSupportMetadata+CachedClass]::new()
                        $entry.FieldsPointer=$_.FieldsPointer;$entry.NamePointer=$_.NamePointer;$entry.NamespacePointer=$_.NamespacePointer
                        $c=[FgoGuestMemory+ClassSpec]::new()
                        foreach($key in @('Name','Namespace','Address','Parent','StaticFields','InstanceSize')){$c.$key=$_.Class.$key}
                        foreach($field in $_.Class.Fields){$f=[FgoGuestMemory+FieldSpec]::new();foreach($key in @('Name','NameError','Offset','Type','NamePointer')){if($null -ne $field.$key){$f.$key=$field.$key}};$c.Fields.Add($f)}
                        $entry.Class=$c;$entry
                    })
                    $metadata.Seed($cachedClasses)
                    $managerType=$metadata.Describe($context.ManagerClass)
                } else { $managerType=[FgoGuestMemory]::DescribeClass($target.hostPid,$context.Root,$context.ManagerClass) }
                if ($managerType.Name -ne 'FollowerSelectItemListViewManager') { throw 'Support context expired' }
                $cacheDecision='reused'
            } else {
                $cacheDecision='expired-process-or-version'
            }
        } catch { $context=$null;$cacheDecision='invalid-cache' }
    }
    }
    if (($Layout -or $ReceiptManager) -and $target.versionCode -notin @(500,501,502,503,504,505,506)) { throw 'Support selection geometry requires a verified build (500, 501, 502, 503, 504, 505 or 506)' }
    if ($ReceiptManager) {
        if (-not $context -or $cacheDecision -notin @('reused','session-reused') -or $ReceiptManager -notmatch '^0x[0-9A-Fa-f]+$' -or $ReceiptRoot -notmatch '^0x[0-9A-Fa-f]+$') { throw 'Expired or invalid support receipt context' }
        if($OwnedManager -and ($ReceiptManager -ne $OwnedManager -or $ReceiptRoot -ne $OwnedRoot)){throw 'Support receipt belongs to another list'}
        $address=[Convert]::ToUInt64($ReceiptManager.Substring(2),16)
        if ($address -notin $context.Managers) { throw 'Unknown support receipt manager' }
        $reader=$metadata.CreateReader($schema)
        $receipt=$reader.ReadSelectionReceipt($address,[Convert]::ToUInt64($ReceiptRoot.Substring(2),16))
        $ending=Get-FgoMemoryTarget -BaseUrl $BaseUrl
        if ($ending.deviceId -ne $target.deviceId -or $ending.hostPid -ne $target.hostPid -or $ending.hostStartedAt -ne $target.hostStartedAt -or $ending.guestPid -ne $target.guestPid -or $ending.guestStartTicks -ne $target.guestStartTicks -or $ending.versionCode -ne $target.versionCode) { throw 'FGO process changed during receipt read' }
        $keepMetadata=$AsObject -and $null -ne $ReadSession -and $ReadSession.initialized
        Write-SupportResult @{status='receipt';deviceId=$target.deviceId;hostPid=$target.hostPid;hostStartedAt=$target.hostStartedAt;guestPid=$target.guestPid;guestStartTicks=$target.guestStartTicks;versionCode=$target.versionCode;receipt=$receipt}
        return
    }
    if ($context -and -not $OwnedManager) {
        $reader=if($metadata){$metadata.CreateReader($schema)}else{[FgoSupportReader]::new($target.hostPid,$context.Root,$schema)}
        try { $result=$reader.ReadCandidates($context.Managers,[bool]$Layout,[int]$target.versionCode) } catch {
            $reader.Dispose();$reader=$null
            $context.Managers=[FgoRuntimeDiscovery]::SupportManagers($target.hostPid,$context.Root,$context.ManagerClass)
            $rediscovered=$true
        }
    } elseif(-not $context) {
        $rediscovered=$true
        $context=if($metadata){$metadata.Discover()}else{[FgoRuntimeDiscovery]::DiscoverSupport($target.hostPid)}
    }
    if($OwnedManager){
        $context.Managers=[ulong[]]@([Convert]::ToUInt64($OwnedManager.Substring(2),16))
        if($cacheDecision -cne 'session-reused'){$cacheDecision='scene-owned'}
    }
    if ($null -eq $result) {
        $reader=if($metadata){$metadata.CreateReader($schema)}else{[FgoSupportReader]::new($target.hostPid,$context.Root,$schema)}
        $result=$reader.ReadCandidates($context.Managers,[bool]$Layout,[int]$target.versionCode)
    }
    if($OwnedManager -and ($result.ManagerAddress -ne $OwnedManager -or $result.RootAddress -ne $OwnedRoot)){throw 'The current support list differs from the owned scene'}
    $ending=Get-FgoMemoryTarget -BaseUrl $BaseUrl
    if ($ending.deviceId -ne $target.deviceId -or $ending.hostPid -ne $target.hostPid -or $ending.hostStartedAt -ne $target.hostStartedAt -or
        $ending.guestPid -ne $target.guestPid -or $ending.guestStartTicks -ne $target.guestStartTicks -or $ending.versionCode -ne $target.versionCode) { throw 'FGO process changed during support read' }
    New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null
    $temporary=Join-Path $cacheDir ('support-'+[guid]::NewGuid().ToString('N')+'.tmp')
    # Cache discovery and immutable metadata bound to both process lifetimes.
    # Candidate IDs/stats are read anew; equipment names use a separate catalog.
    @{hostPid=$target.hostPid;hostStartedAt=$target.hostStartedAt;guestPid=$target.guestPid;guestStartTicks=$target.guestStartTicks;versionCode=$target.versionCode;
      root=$context.Root;managerClass=$context.ManagerClass;managers=@($context.Managers);schemaHash=$schemaHash;
      metadataBase=$(if($metadata){$metadata.MetadataBase}else{$null});metadataAnchors=$(if($metadata){@($metadata.Anchors)}else{@()});
      metadataClasses=$(if($metadata){@($metadata.CapturedClasses())}else{@()})} | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $temporary -Encoding utf8
    [IO.File]::Move($temporary,$cachePath,$true)
    if($AsObject -and $null -ne $ReadSession){
        $ReadSession.repo=$repo;$ReadSession.baseUrl=$BaseUrl;$ReadSession.target=$target;$ReadSession.schemaHash=$schemaHash
        $ReadSession.schema=$schema;$ReadSession.metadata=$metadata;$ReadSession.context=$context;$ReadSession.initialized=$true
        $keepMetadata=$true
    }
    $candidates=@($result.Candidates | Where-Object { -not $BoundRowsOnly -or $_.ViewBound })
    # Normalize field names to the camelCase JSON used by the other readers.
    $options=[Text.Json.JsonSerializerOptions]::new();$options.IncludeFields=$true;$options.PropertyNamingPolicy=[Text.Json.JsonNamingPolicy]::CamelCase
    $rows=[Text.Json.JsonSerializer]::Serialize($candidates,$options) | ConvertFrom-Json -NoEnumerate
    . (Join-Path $lib 'EquipCatalog.ps1')
    $equipmentNames=Set-FgoEquipmentNames -Candidates $rows -CatalogPath (Join-Path $lib 'equip-index.json')
    Write-SupportResult @{status='matched';source='host-memory';screen=$result.Screen;state=$result.State;capturedAt=[DateTimeOffset]::Now.ToString('o');
      deviceId=$target.deviceId;hostPid=$target.hostPid;hostStartedAt=$target.hostStartedAt;guestPid=$target.guestPid;guestStartTicks=$target.guestStartTicks;versionCode=$target.versionCode;managerAddress=$result.ManagerAddress;rootAddress=$result.RootAddress;questId=$result.QuestId;questPhase=$result.QuestPhase;rediscovered=$rediscovered;cacheDecision=$cacheDecision;
      metadataNames=@{source=$(if($metadata){'versioned-installed-apk-catalog-with-live-anchors'}else{'live-with-validated-schema'});verifiedNames=$(if($metadata){$metadata.VerifiedNames}else{$null});restoredNames=$(if($metadata){$metadata.RestoredNames}else{0});reusedClasses=$(if($metadata){$metadata.ReusedClasses}else{0})};
      totalCount=$result.Candidates.Count;returnedCount=$candidates.Count;boundRowsOnly=[bool]$BoundRowsOnly;candidates=$rows;equipmentNames=$equipmentNames;
      limitation='Sequential read with final consistency checks. Bound rows are instantiated UI rows, not a guarantee of full on-screen visibility. No OCR or game input.'}
} catch {
    $keepMetadata=$false
    if($null -ne $ReadSession){if($ReadSession.metadata -and $ReadSession.metadata -ne $metadata){$ReadSession.metadata.Dispose()};$ReadSession.Clear()}
    Write-SupportResult @{status='unavailable';source='host-memory';reason=$_.Exception.Message;cacheDecision=$cacheDecision;rediscovered=$rediscovered;candidates=@()}
    if(-not $AsObject){exit 2}
} finally { if ($reader) { $reader.Dispose() }; if ($metadata -and -not $keepMetadata) { $metadata.Dispose() } }
