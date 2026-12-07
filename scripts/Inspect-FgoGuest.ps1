param([Parameter(Mandatory)][string]$DiscoveryPath,[Parameter(Mandatory)][string[]]$VirtualAddress,[ValidateRange(1,4096)][int]$Length=256,[switch]$Ascii,[switch]$Class,[switch]$Object)
$ErrorActionPreference='Stop'
$repo=Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'tools/fgo-memory/Get-FgoMemoryTarget.ps1')
$target=Get-FgoMemoryTarget
$evidence=Get-Content -LiteralPath $DiscoveryPath -Raw|ConvertFrom-Json
if($evidence.hostPid -ne $target.hostPid -or ([DateTimeOffset]$evidence.hostStartedAt).UtcDateTime -ne ([DateTimeOffset]$target.hostStartedAt).UtcDateTime){throw 'Paging discovery expired'}
if(@($evidence.pagingRoots).Count -ne 1){throw 'Need one verified paging root'}
Add-Type -Path (Join-Path $repo 'tools/fgo-memory/GuestMemory.cs')
$root=[FgoGuestMemory+PagingRoot]::new()
foreach($property in $evidence.pagingRoots[0].PSObject.Properties){$root.($property.Name)=$property.Value}
foreach($address in $VirtualAddress){
 $number=[Convert]::ToUInt64(($address -replace '^0x',''),16)
 if($Object){$type=[BitConverter]::ToUInt64([FgoGuestMemory]::ReadVirtual($target.hostPid,$root,$number,8),0);[FgoGuestMemory]::DescribeClass($target.hostPid,$root,$type)|ConvertTo-Json -Depth 5;continue}
 if($Class){[FgoGuestMemory]::DescribeClass($target.hostPid,$root,$number)|ConvertTo-Json -Depth 5;continue}
 $b=[FgoGuestMemory]::ReadVirtual($target.hostPid,$root,$number,$Length)
 if($Ascii){@{address=$address;text=([Text.Encoding]::UTF8.GetString($b)-split "`0")[0]}|ConvertTo-Json}
 else {
  $words=@(for($i=0;$i+8 -le $b.Length;$i+=8){@{offset=$i;hex=('{0:X16}'-f[BitConverter]::ToUInt64($b,$i));low=[BitConverter]::ToUInt32($b,$i);high=[BitConverter]::ToUInt32($b,$i+4)}})
  @{address=$address;words=$words}|ConvertTo-Json -Depth 4
 }
}
