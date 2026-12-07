#requires -Version 7
$ErrorActionPreference='Stop';$lib=Split-Path $PSScriptRoot -Parent
Add-Type -Path (@(Get-ChildItem $lib -Filter '*.cs' -File|Select-Object -ExpandProperty FullName)+@(Join-Path $PSScriptRoot 'FriendSummonRetiredEffectFixture.cs'))
. (Join-Path $lib 'FlowCommand.ps1')
. (Join-Path $lib 'FriendSummon.ps1')
$script:checks=0
function Check($Value,[string]$Name){if(-not $Value){throw "FAIL: $Name"};$script:checks++}
function Reject([scriptblock]$Action,[string]$Pattern){try{& $Action|Out-Null}catch{Check ($_.Exception.GetBaseException().Message -match $Pattern) ('reject: '+$Pattern);return};throw "Expected rejection: $Pattern"}
function Clone($Value){$Value|ConvertTo-Json -Depth 10|ConvertFrom-Json -AsHashtable}
function Button([string]$Text='btn_summon_bg2',[string]$Type='UISprite'){@{Address=100;Panel=101;Type=$Type;Text=$Text;PanelDepth=15;FullyVisible=$true;CenterVisible=$true;GeometrySupportsInput=$true;X=640.0;Y=517.75;Left=533.0;Right=747.0;Top=472.75;Bottom=562.75}}
function Frame {
 $b=Button
 return @{Root=1;Control=2;Info=3;Owner=4;GachaId=28;SubId=2;Stone=277;Points=8980230;IsPoint=$true;Phase='WaitSceneAction';Dialog=5;DialogState=0;DialogBaseState=0;IsResult=$false;ShowingEffect=$false;DrawButton=$b;ConfirmButton=$null;RepeatButton=$null;Request=6;Count=100;Cost=20000;RequestType=3;RequestId=28;RequestSubId=2;TicketItemId=0;Append=$true;ShopIndex=4;AppendDrawCount=100;AppendPayType=3;AppendShopIndex=4;Response=7;ResponseCount=100;LimitOver=$false;Ui=@{Status='matched';SceneChanging=$false;Scene='SummonRootComponent';Widgets=@($b)}}
}
$retired=[FriendSummonRetiredEffectFixture]::Read('idle')
Check ($retired.Retired -and -not $retired.AcceptsSkip -and -not $retired.Finished) 'destroyed effect wrapper at the idle banner is retired, not a running or completed animation'
Check ($null -eq [FriendSummonRetiredEffectFixture]::Read('missing')) 'missing effect supplies no skip target'
Reject {[FriendSummonRetiredEffectFixture]::Read('active')} 'destroyed while its controller is active'
Reject {[FriendSummonRetiredEffectFixture]::Read('result')} 'destroyed while its controller is active'
Reject {[FriendSummonRetiredEffectFixture]::Read('foreign-type')} 'Expected SummonEffectComponent'
Check (-not (Test-FgoFriendSummonReadTransitionFailure 'Destroyed/invalid Unity object')) 'unexpected destroyed live objects are not blindly retried'
$idle=Frame
$retiredBanner=Clone $idle;$retiredBanner.ShowingEffect=$true;$retiredBanner.EffectRetired=$true;$retiredBanner.Skip=$retired
Check ((Get-FgoFriendSummonStep $retiredBanner $null).kind -ceq 'draw') 'owned idle banner remains startable after its old effect is retired'
Check (-not (Test-FgoFriendSummonSkip $retiredBanner @{kind='result'})) 'retired wrappers can never authorize skip taps'
$bad=Clone $retiredBanner;$bad.InventoryFull=$true;Reject {Get-FgoFriendSummonStep $bad $null} 'inventory-full'
$bad=Clone $retiredBanner;$bad.Phase='Execute_SummonEffect';Reject {Get-FgoFriendSummonStep $bad $null} 'all dialogs closed'
Check ((Get-FgoFriendSummonStep $idle $null).kind -ceq 'draw') 'stale previous 100-draw request does not authorize a new confirmation'
$pending=New-FgoFriendSummonPending $idle 'draw'
$confirm=Clone $idle;$confirm.Phase='Show_ConfirmDlg';$confirm.DialogBaseState=2;$confirm.DialogState=6;$confirm.Count=100;$confirm.Cost=20000;$confirm.Append=$true;$confirm.ConfirmButton=Button '決定' 'UILabel';$confirm.Ui.Widgets=@($confirm.ConfirmButton)
Check ((Get-FgoFriendSummonStep $confirm $pending).kind -ceq 'confirm') 'owned hundred-draw confirmation accepted'
foreach($change in @({param($v)$v.RequestType=1},{param($v)$v.RequestType=7},{param($v)$v.TicketItemId=4001},{param($v)$v.Append=$false},{param($v)$v.Count=10},{param($v)$v.Cost=0},{param($v)$v.Cost=2000},{param($v)$v.ShopIndex=2},{param($v)$v.RequestId=29},{param($v)$v.RequestSubId=3},{param($v)$v.ConfirmButton.Text='購入'},{param($v)$v.ConfirmButton.FullyVisible=$false})){
 $bad=Clone $confirm;& $change $bad;Reject {Get-FgoFriendSummonStep $bad $pending} 'Unsupported'
}
foreach($key in @('Root','Control','Owner','GachaId','SubId','Stone')){$bad=Clone $confirm;$bad[$key]++;Reject {Get-FgoFriendSummonStep $bad $pending} 'changed'}
$bad=Clone $confirm;$bad.Points--;Reject {Get-FgoFriendSummonStep $bad $pending} 'balance changed'
$bad=Clone $confirm;$bad.DialogState=1;Reject {Get-FgoFriendSummonStep $bad $pending} 'inventory-full'
$bad.DialogState=3;Reject {Get-FgoFriendSummonStep $bad $pending} 'friend-points-depleted'
Reject {Get-FgoFriendSummonStep $confirm $null} 'all dialogs closed'
$bad=Clone $idle;$bad.Points=19999;Reject {Get-FgoFriendSummonStep $bad $null} 'friend-points-depleted'
$bad=Clone $idle;$bad.IsPoint=$false;Reject {Get-FgoFriendSummonStep $bad $null} 'Unsupported'
$bad=Clone $confirm;$bad.BlockingDialog=$true;Reject {Get-FgoFriendSummonStep $bad $pending} 'Unsupported summon notice'
$bad=Clone $confirm;$bad.DialogState=4;Reject {Get-FgoFriendSummonStep $bad $pending} 'Unsupported summon dialog'
$sent=New-FgoFriendSummonPending $confirm 'confirm'
$anim=Clone $confirm;$anim.Phase='Execute_SummonEffect';$anim.DialogBaseState=0;$anim.Points-=20000
Check ((Get-FgoFriendSummonStep $anim $sent).kind -ceq 'wait') 'debit alone cannot count a completed summon'
$bad=Clone $anim;$bad.Phase='Goto_BuyStone';Reject {Get-FgoFriendSummonStep $bad $sent} 'Unsupported summon phase'
$anim.Response=8;$anim.ResponseCount=99
Check ((Get-FgoFriendSummonStep $anim $sent).kind -ceq 'wait') 'incomplete response cannot count a completed batch'
$anim.ResponseCount=100
$receipt=Get-FgoFriendSummonStep $anim $sent
Check ($receipt.kind -ceq 'receipt' -and $receipt.count -eq 100 -and $receipt.cost -eq 20000) 'receipt requires debit and fresh complete response together'
$sent.kind='result';$sent.response=$receipt.response
Check ((Get-FgoFriendSummonStep $anim $sent).kind -ceq 'wait') 'animation causes no extra input'
$result=Clone $anim;$result.Phase='Show_FinalResultList';$result.IsResult=$true;$result.RepeatButton=Button '続けて100回召喚' 'UILabel'
Check ((Get-FgoFriendSummonStep $result $sent).kind -ceq 'repeat') 'confirmed results enable exactly the next selection'
$result.LimitOver=$true;Reject {Get-FgoFriendSummonStep $result $sent} 'inventory-full';$result.LimitOver=$false
$bad=Clone $anim;$bad.Points--;Reject {Get-FgoFriendSummonStep $bad $sent} 'result changed'
$bad=Clone $anim;$bad.Points--;Reject {Get-FgoFriendSummonStep $bad (New-FgoFriendSummonPending $confirm 'confirm')} 'Unexpected friend point'
$free=Clone $confirm;$free.DialogState=8;$free.Cost=0
Reject {Get-FgoFriendSummonStep $free $pending} 'Unsupported' # Daily free ten-draws are never substituted for a hundred-draw.
$bad=Clone $free;$bad.Cost=2000;Reject {Get-FgoFriendSummonStep $bad $pending} 'Unsupported'
$movie=Clone $anim;$movie.ShowingEffect=$true;$movie.Ui.SceneRoot=$movie.Root;$movie.Ui.Widgets=@();$movie.ConfirmButton=$null
$movie.Skip=@{Component=201;Card=202;Effect=203;Animation=204;Fsm=205;State=206;Phase='NoticeRarity Bronze';AcceptsSkip=$true;AnimationName='bronze';GachaId=28;Index=0;Count=100;Downloads=0;NoSkip=$false;NoSkipAll=$false;SkipStop=$false;EditMode=$false}
Check ((Get-FgoFriendSummonStep $movie $sent).kind -ceq 'skip') 'only an owned movie with confirmed results enables skipping'
$unnamed=Clone $movie;$unnamed.Skip.AnimationName='';Check ((Get-FgoFriendSummonStep $unnamed $sent).kind -ceq 'skip') 'ordinary rarity effects with an empty animation name still accept their owned EVENT_SKIP'
$ended=Clone $movie;$ended.Phase='WaitSceneAction';$ended.EffectFinished=$true;$ended.Skip.Finished=$true;$ended.Skip.AcceptsSkip=$false;$ended.Ui.Widgets=@($ended.DrawButton)
Check ((Get-FgoFriendSummonStep $ended $sent).kind -ceq 'draw') 'native completed movie can return directly to the next hundred-draw banner'
Check ((Get-FgoFriendSummonStep $ended $null).kind -ceq 'draw') 'stale outer showing flag is accepted only with proof that all hundred cards ended'
Check (-not (Test-FgoFriendSummonSkip $ended $sent)) 'ended movies never get skip taps'
$coveredEnd=Clone $ended;$coveredEnd.Ui.Widgets=@(@{PanelDepth=50;Left=0;Right=1280;Top=0;Bottom=720})
Check ((Get-FgoFriendSummonStep $coveredEnd $sent).kind -ceq 'wait') 'result overlay appearing after a movie blocks the background banner until transition ends'
Check (-not (Test-FgoFriendSummonSkip $movie (New-FgoFriendSummonPending $confirm 'confirm'))) 'unconfirmed delivery does not authorize a skip'
$bad=Clone $movie;$bad.Phase='WaitSceneAction';Check (Test-FgoFriendSummonSkip $bad $sent) 'own effect FSM gates skipping when the outer FSM is idle'
foreach($change in @({param($v)$v.ShowingEffect=$false},{param($v)$v.IsResult=$true},{param($v)$v.Phase='Show_FinalResultList'},{param($v)$v.DialogBaseState=2},{param($v)$v.BlockingDialog=$true},{param($v)$v.Skip.NoSkip=$true},{param($v)$v.Skip.NoSkipAll=$true},{param($v)$v.Skip.SkipStop=$true},{param($v)$v.Skip.EditMode=$true},{param($v)$v.Skip.Downloads=1},{param($v)$v.Skip.AcceptsSkip=$false},{param($v)$v.Skip.Fsm=0},{param($v)$v.Skip.Count=99},{param($v)$v.Skip.Index=100},{param($v)$v.Skip.Index=-1},{param($v)$v.Skip.GachaId=29},{param($v)$v.Skip.Animation=0},{param($v)$v.Ui.SceneRoot=9},{param($v)$v.Ui.SceneChanging=$true},{param($v)$v.RepeatButton=Button '続けて100回召喚' 'UILabel'},{param($v)$v.ConfirmButton=Button '決定' 'UILabel'},{param($v)$v.Ui.Widgets=@(@{Type='UILabel';Text='リトライ';CenterVisible=$true})})){
 $bad=Clone $movie;& $change $bad;Check (-not (Test-FgoFriendSummonSkip $bad $sent)) 'unsafe or changed movie has no skip permission'
}
# Snapshot retry is read-only and bounded; unsupported layouts are not retried.
function Assert-FgoFlowReadTarget($Context){}
$retryReader=[pscustomobject]@{attempt=0;failUntil=2;reason='Flow changed before snapshot validation';result=$movie}
$retryReader|Add-Member ScriptMethod ReadFriendSummon {$this.attempt++;if($this.attempt -le $this.failUntil){throw [IO.IOException]::new($this.reason)};return $this.result}
$retried=Read-FgoFriendSummonFrame @{reader=$retryReader}
Check ($retryReader.attempt -eq 3 -and $retried.Response -eq $movie.Response) 'animation transition retries only the read'
$retryReader.attempt=0;$retryReader.reason='Recycled UI widget';$retried=Read-FgoFriendSummonFrame @{reader=$retryReader};Check ($retryReader.attempt -eq 3 -and $retried.Response -eq $movie.Response) 'UI elements reparented after confirmation retry only their snapshot read'
$retryReader.attempt=0;$retryReader.failUntil=9;$retryReader.reason='Unsupported summon camera'
Reject {Read-FgoFriendSummonFrame @{reader=$retryReader}} 'Unsupported summon camera'
Check ($retryReader.attempt -eq 1) 'unsupported layout stops on its first failure'
$retryReader.attempt=0;$retryReader.reason='Flow state changed during read'
Reject {Read-FgoFriendSummonFrame @{reader=$retryReader}} 'Flow state changed during read'
Check ($retryReader.attempt -eq 5) 'unstable reads have a bounded retry limit'
# Transport and stop checks operate on in-memory frames only.
$script:frames=@($confirm,$confirm);$script:readIndex=0;$script:inputs=0;$script:journal=[Collections.Generic.List[object]]::new();$script:stop=$false
function Read-FgoFriendSummonFrame($Context){$v=$script:frames[$script:readIndex];$script:readIndex++;return $v}
function Assert-FgoFlowInputTarget($Context){}
function Send-FgoFlowTap($Context,$X,$Y){$script:inputs++;Check ($script:journal.Count -eq 1) 'durable intent precedes transport';throw 'lost transport reply'}
$checkStop={if($script:stop){throw 'stop-requested'}}
$save={param($v,$kind)$script:journal.Add((New-FgoFriendSummonPending $v $kind))}
Reject {Invoke-FgoFriendSummonStep @{} $pending 'confirm' $checkStop $save} 'lost transport reply'
Check ($script:inputs -eq 1 -and $script:journal[0].kind -ceq 'confirm') 'uncertain delivery is attempted once with a pending confirmation retained'
$script:inputs=0;$script:journal.Clear();$script:readIndex=0
$saveAndStop={param($v,$kind)$script:journal.Add((New-FgoFriendSummonPending $v $kind));$script:stop=$true}
Reject {Invoke-FgoFriendSummonStep @{} $pending 'confirm' $checkStop $saveAndStop} 'stop-requested'
Check ($script:inputs -eq 0) 'stop arriving after persistence still prevents transport'
$script:stop=$false;$script:readIndex=0;$changed=Clone $confirm;$changed.Cost=40000;$script:frames=@($confirm,$changed)
Reject {Invoke-FgoFriendSummonStep @{} $pending 'confirm' $checkStop $save} 'Unsupported'
Check ($script:inputs -eq 0) 'fresh changed cost sends zero input'
$script:frames=@($confirm,$confirm);$script:readIndex=0;$blocked=Clone $confirm;$blocked.Ui.Widgets+=@{PanelDepth=50;Left=0;Right=1280;Top=0;Bottom=720};$script:frames=@($blocked,$blocked)
Reject {Invoke-FgoFriendSummonStep @{} $pending 'confirm' $checkStop $save} 'covers the button'
Check ($script:inputs -eq 0) 'overlay prevents input'
$clip=Clone $blocked;$clip.Ui.Widgets[-1].VisibleBoundsKnown=$true;$clip.Ui.Widgets[-1].VisibleLeft=0;$clip.Ui.Widgets[-1].VisibleRight=1280;$clip.Ui.Widgets[-1].VisibleTop=0;$clip.Ui.Widgets[-1].VisibleBottom=500
Check ((Get-FgoMemoryButton $clip.Ui '決定' -OwnedAddress 100 -OwnedPanel 101).Address -eq 100) 'result cards clipped above the button do not block its touch point'
$clip.Ui.Widgets[-1].VisibleBottom=600;Reject {Get-FgoMemoryButton $clip.Ui '決定' -OwnedAddress 100 -OwnedPanel 101} 'covers the button'
$clip.Ui.Widgets[-1].VisibleBoundsKnown=$false;Reject {Get-FgoMemoryButton $clip.Ui '決定' -OwnedAddress 100 -OwnedPanel 101} 'covers the button'
# The skip path never changes the pending summon or sends a second uncertain tap.
$script:frames=@($movie,$movie);$script:readIndex=0;$script:inputs=0;$script:skipRecords=[Collections.Generic.List[string]]::new()
$script:fastGuard=$true
$fakeReader=[pscustomobject]@{};$fakeReader|Add-Member ScriptMethod CanSkipFriendSummon {param($v)return $script:fastGuard}
$fakeContext=@{reader=$fakeReader};$attempted=[Collections.Generic.HashSet[string]]::new()
$recordSkip={param($name,$data)$script:skipRecords.Add($name)}
function Send-FgoFlowTap($Context,$X,$Y){$script:inputs++;Check ($script:skipRecords[0] -ceq 'skip-input-attempt') 'skip intent is saved before transport';Check ($X -eq 640 -and $Y -eq 120) 'skip touch avoids summon and confirmation buttons';throw 'lost skip reply'}
Reject {Invoke-FgoFriendSummonSkip $fakeContext $sent $attempted $checkStop $recordSkip} 'lost skip reply'
Check ($script:inputs -eq 1 -and $sent.kind -ceq 'result') 'lost skip reply preserves the confirmed summon'
$script:readIndex=0
Check ((Invoke-FgoFriendSummonSkip $fakeContext $sent $attempted $checkStop $recordSkip).status -ceq 'already-attempted') 'same movie state is not tapped twice'
Check ($script:inputs -eq 1) 'deduplication sends zero additional input'
$attempted.Clear();$script:inputs=0;$script:readIndex=0;$script:frames=@($movie,$result)
Check ((Invoke-FgoFriendSummonSkip $fakeContext $sent $attempted $checkStop $recordSkip).status -ceq 'changed') 'switch to result during the input guard cancels the tap'
Check ($script:inputs -eq 0) 'result screen receives no skip input'
$attempted.Clear();$script:readIndex=0;$script:frames=@($movie,$movie);$script:fastGuard=$false
Check ((Invoke-FgoFriendSummonSkip $fakeContext $sent $attempted $checkStop $recordSkip).status -ceq 'changed') 'last small native read can withdraw a skip'
Check ($script:inputs -eq 0 -and $script:skipRecords[-1] -ceq 'skip-withdrawn') 'late movie end is journaled without input'
$attempted.Clear();$script:readIndex=0;$script:fastGuard=$true
$stopOnSkip={param($name,$data)$script:stop=$true}
Reject {Invoke-FgoFriendSummonSkip $fakeContext $sent $attempted $checkStop $stopOnSkip} 'stop-requested'
Check ($script:inputs -eq 0) 'stop after saving skip intent prevents the tap'
$script:stop=$false;$script:readIndex=0;$script:frames=@($confirm,$confirm)
Check ((Invoke-FgoFriendSummonSkip $fakeContext $pending $attempted $checkStop $recordSkip).status -ceq 'changed') 'confirmation screens never get a skip tap'
Check ($script:inputs -eq 0) 'no skip path can confirm a new summon'
$script:frames=@($ended,$result);$script:readIndex=0
Check ((Invoke-FgoFriendSummonStep @{} $sent 'draw' $checkStop $save).status -ceq 'changed') 'movie-to-result transition is observed again without tapping the background banner'
Check ($script:inputs -eq 0) 'result transition sends zero input'
$camera=[float[]]@(360,0,0,0,0,360,0,0,0,0,360,0,0,183.75,0,1)
$matrix=[float[]]@(1,0,0,0,0,1,0,0,0,0,1,0,0,26,0,1)
$p=[FgoFlowReader]::ProjectFriendSummon($matrix,$camera,214,90,4)
Check ($p[0] -eq 640 -and $p[1] -eq 517.75 -and $p[2] -eq 533 -and $p[5] -eq 562.75) 'native 720-unit summon panel maps to current physical viewport'
foreach($i in @(0,1,5,10,15)){$bad=[float[]]$camera.Clone();$bad[$i]+=1;Reject {[FgoFlowReader]::ProjectFriendSummon($matrix,$bad,214,90,4)} 'camera matrix'}
$bad=[float[]]$matrix.Clone();$bad[1]=0.1;Reject {[FgoFlowReader]::ProjectFriendSummon($bad,$camera,214,90,4)} 'rotation/shear'
$bad=[float[]]$camera.Clone();$bad[12]=[float]::NaN;Reject {[FgoFlowReader]::ProjectFriendSummon($matrix,$bad,214,90,4)} 'Invalid widget geometry'
$reader=[FgoFlowReader]::new($null,$null,0,0,0,0)
Reject {$reader.EnableFriendSummonLayout(504)} 'Unsupported friend summon build'
Reject {$reader.EnableFriendSummonLayout(506)} 'Unsupported friend summon build'
$repo=Split-Path (Split-Path $lib -Parent) -Parent
foreach($file in @((Join-Path $lib 'FriendSummon.ps1'),(Join-Path $repo 'scripts/Start-FgoFriendSummon.ps1'),(Join-Path $repo 'scripts/Stop-FgoFriendSummon.ps1'),(Join-Path $repo 'scripts/Get-FgoFriendSummonStatus.ps1'))){$tokens=$null;$errors=$null;$null=[Management.Automation.Language.Parser]::ParseFile($file,[ref]$tokens,[ref]$errors);Check (-not $errors) ('parse '+$file)}
@{status='passed';checks=$script:checks;gameInputs=0}|ConvertTo-Json
