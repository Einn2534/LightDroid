#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent
Add-Type -Path @(Get-ChildItem $lib -Filter '*.cs' -File|Select-Object -ExpandProperty FullName)
$checks=0
function Check($x){if(-not $x){throw 'FAIL'};$script:checks++}
function Reject([scriptblock]$b){try{& $b}catch{$script:checks++;return};throw 'Expected rejection'}
$cam=[float[]]@(288,0,0,0,0,288,0,0,0,0,288,0,0,0,0,1)
foreach($dir in @(-1,1)){foreach($offset in @(-30,0,30)){
 $m=[float[]]@($dir,0,0,0,0,$dir,0,0,0,0,1,0,($dir*490+$offset),0,0,1)
 $b=[FgoFlowReader]::ProjectPartyRouteArrow505($m,$cam,[float[]]@($offset,0,0),$dir)
 Check ([Math]::Abs($b[0]-(640+$dir*612.5)) -lt 0.001 -and $b[1] -eq 360 -and ($b[4]-$b[2]) -eq 40) # Moving/180-degree visual retains fixed collider.
}}
$m=[float[]]@(1,0,0,0,0,1,0,0,0,0,1,0,490,0,0,1)
Reject {[FgoFlowReader]::ProjectPartyRouteArrow505($m,$cam,[float[]]@(100,0,0),1)}
Reject {[FgoFlowReader]::ProjectPartyRouteArrow505($m,$cam,[float[]]@(0,1,0),1)}
Reject {[FgoFlowReader]::ProjectPartyRouteArrow505($m,$cam,[float[]]@(0,0,0),-1)}
$bad=[float[]]$m.Clone();$bad[1]=0.2;Reject {[FgoFlowReader]::ProjectPartyRouteArrow505($bad,$cam,[float[]]@(0,0,0),1)}
$bad=[float[]]$m.Clone();$bad[12]+=10;Reject {[FgoFlowReader]::ProjectPartyRouteArrow505($bad,$cam,[float[]]@(0,0,0),1)}
$bad=[float[]]$cam.Clone();$bad[0]=96;Reject {[FgoFlowReader]::ProjectPartyRouteArrow505($m,$bad,[float[]]@(0,0,0),1)}
$layout=[FgoFlowReader].GetMethod('SupportedPartyArrowComponents',[Reflection.BindingFlags]'NonPublic,Static')
$original=[string[]]::new(3);$original[0]='Transform';$original[2]='UICommonButton'
Check ($layout.Invoke($null,@(,$original)))
Check ($layout.Invoke($null,@(,[string[]]@('Transform','BoxCollider','UICommonButton','TweenColor'))))
Check (-not $layout.Invoke($null,@(,[string[]]@('Transform','BoxCollider','UICommonButton','TweenPosition'))))
Check (-not $layout.Invoke($null,@(,[string[]]@('Transform','BoxCollider','UICommonButton','TweenColor','TweenColor'))))
Check (-not $layout.Invoke($null,@(,[string[]]@('Transform',$null,'UICommonButton','TweenColor'))))
"PASS: $checks party arrow collider checks; no game inputs"
