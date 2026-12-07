using System;
using System.IO;
using System.Linq;

public sealed partial class FgoFlowReader {
 ulong friendSummonMaster,friendSummonRows,friendSummonEntity;
 int friendSummonRowsVersion,friendSummonRowsCount,friendSummonGachaId;
 ulong friendSummonCommonUi;
 public void SetFriendSummonCommonUi(ulong type){if(Class(type).Name!="CommonUI")throw new IOException("Foreign summon CommonUI class");friendSummonCommonUi=type;}
 ulong FriendSummonEntity(int id){
  ulong master=Master("mstGacha","GachaMaster"),rows=P(master,"list");Object(rows,"List`1");
  int version=N(rows,"_version"),count=N(rows,"_size");
  if(master!=friendSummonMaster||rows!=friendSummonRows||version!=friendSummonRowsVersion||count!=friendSummonRowsCount||id!=friendSummonGachaId||friendSummonEntity==0){
   var entries=Entities(master,16384).Where(a=>{Object(a,"GachaEntity");return N(a,"id")==id;}).ToArray();
   if(entries.Length!=1)throw new IOException("Ambiguous summon master entry");
   friendSummonMaster=master;friendSummonRows=rows;friendSummonRowsVersion=version;friendSummonRowsCount=count;friendSummonGachaId=id;friendSummonEntity=entries[0];
  }
  Object(friendSummonEntity,"GachaEntity");if(N(friendSummonEntity,"id")!=id)throw new IOException("Cached summon master identity changed");
  return friendSummonEntity;
 }
 public sealed class FriendSummonFrame {
  public Snapshot Ui;
  public ulong Root,Control,Info,Entity,Owner,Dialog,Request,Response;
  public string Phase,Name,ResultPhase,Message;
  public int GachaId,SubId,Points,Stone,DialogState,DialogBaseState,Count,Cost,RequestType,TicketItemId,ShopIndex,RequestId,RequestSubId,ResponseCount,AppendDrawCount,AppendPayType,AppendShopIndex;
  public bool IsPoint,IsResult,ShowingEffect,LimitOver,Append,BlockingDialog,EffectFinished,EffectRetired,InventoryFull;
  public Widget DrawButton,ConfirmButton,RepeatButton;
  public FriendSummonEffect Skip;
 }
 public sealed class FriendSummonEffect {
  public ulong Component,Effect,Animation,Card,Fsm,State;
  public int GachaId,Index,Count,Downloads;
  public string AnimationName,Phase;
  public bool NoSkip,NoSkipAll,SkipStop,EditMode,AcceptsSkip,Finished,Retired;
 }
 FriendSummonEffect ReadFriendSummonEffect(ulong c){
  ulong a=P(c,"summonComp");if(a==0)return null;Object(a,"SummonEffectComponent");
  // Unity may destroy the effect while retaining its managed wrapper and the
  // outer showing flag. This is inactive only at the idle banner, never a skip.
  if(P(a,"m_CachedPtr")==0){
   if(SummonPhase(c,"fsm")!="WaitSceneAction"||Flag(c,"isResult"))throw new IOException("Summon effect was destroyed while its controller is active");
   return new FriendSummonEffect{Component=a,Retired=true};
  }
  Live(a);
  var s=new FriendSummonEffect{Component=a,GachaId=N(a,"gachaId"),Downloads=N(a,"DownloadCounter"),NoSkip=Flag(a,"isNoSkip"),NoSkipAll=Flag(a,"isNoSkipAll"),EditMode=Flag(a,"EditMode"),Effect=P(a,"effect"),Animation=P(a,"effAnimation"),AnimationName=String(P(a,"effAnimName"))};
  ulong nativeGo=U(P(a,"m_CachedPtr")+32),handle=U(nativeGo+24);if(handle==0)throw new IOException("Missing summon effect GameObject wrapper");
  ulong go=U(handle);var components=PartyNativeComponents505(go);
  if(components.Count(x=>x.Managed==a&&x.Type=="SummonEffectComponent")!=1)throw new IOException("Foreign summon effect component owner");
  var makers=components.Where(x=>x.Type=="PlayMakerFSM").ToArray();if(makers.Length!=1)throw new IOException("Ambiguous summon effect FSM");
  ulong maker=makers[0].Managed;s.Fsm=P(maker,"fsm");Object(s.Fsm,"Fsm");
  if(P(s.Fsm,"owner")!=maker||String(P(s.Fsm,"name"))!="SummonEffectFSM")throw new IOException("Foreign summon effect FSM");
  s.State=P(s.Fsm,"activeState");Object(s.State,"FsmState");s.Phase=String(P(s.Fsm,"activeStateName"));
  if(P(s.State,"fsm")!=s.Fsm||String(P(s.State,"name"))!=s.Phase)throw new IOException("Summon effect state changed");
  ulong transitions=P(s.State,"transitions");
  foreach(ulong t in Vector(transitions,checked((int)U(transitions+24)),64)){Object(t,"FsmTransition");ulong e=P(t,"fsmEvent");Object(e,"FsmEvent");if(String(P(e,"name"))=="EVENT_SKIP")s.AcceptsSkip=true;}
  ulong variables=P(s.Fsm,"variables");Object(variables,"FsmVariables");ulong ints=P(variables,"intVariables");int found=0;
  foreach(ulong v in Vector(ints,checked((int)U(ints+24)),64)){Object(v,"FsmInt");string name=String(P(v,"name"));if(name=="countIndex"){s.Index=N(v,"value");found++;}else if(name=="countMax"){s.Count=N(v,"value");found++;}}
  if(found!=2)throw new IOException("Missing summon effect card counters");
  var cards=List(P(a,"SummonInfos"),100);
  s.Finished=s.Count==100&&cards.Length==100&&s.Index==100&&s.Phase=="End Summon Effect"&&!s.AcceptsSkip;
  if(s.Finished)return s;
  if(s.Index<0||s.Index>=cards.Length||s.Count!=cards.Length)return null;
  s.Card=cards[s.Index];Object(s.Card,"SummonInfo");s.SkipStop=Flag(s.Card,"IsSkipStop");
  if(s.Effect==0||s.Animation==0)return null;
  Object(s.Effect,"GameObject");Live(s.Effect);Object(s.Animation,"Animation");Live(s.Animation);
  return s;
 }
 // Final small read just before the tap: a movie may end during the full UI read.
 public bool CanSkipFriendSummon(FriendSummonFrame expected){
  observed.Clear();classes.Clear();offsets.Clear();var ui=ReadSceneOwned();
  if(ui.SceneChanging||ui.Scene!="SummonRootComponent"||ui.SceneRoot!=expected.Root)return false;
  ulong c=P(ui.SceneRoot,"summonCtr");if(c!=expected.Control)return false;
  string phase=SummonPhase(c,"fsm");
  if(phase!=expected.Phase||(phase!="Execute_SummonEffect"&&phase!="show_effectAnimation"&&phase!="WaitSceneAction")||!Flag(c,"isShowingSummonEffect")||Flag(c,"isResult")||P(c,"gachaResInfoList")!=expected.Response)return false;
  ulong dlg=P(c,"confirmDlgInfo");if(N(dlg,"baseState")!=0)return false;
  foreach(string field in new[]{"cautionDlgInfo","infoDlgInfo","limitWarningDlgInfo","automaticSaleDlgComponent"}){ulong d=P(c,field);if(d!=0&&N(d,"baseState")!=0)return false;}
  var s=ReadFriendSummonEffect(c);var old=expected.Skip;
  bool ready=s!=null&&old!=null&&s.AcceptsSkip&&s.Fsm==old.Fsm&&s.State==old.State&&s.Phase==old.Phase&&s.Component==old.Component&&s.Card==old.Card&&s.Effect==old.Effect&&s.Animation==old.Animation&&s.AnimationName==old.AnimationName&&s.Index==old.Index&&s.Count==100&&s.GachaId==expected.GachaId&&s.Downloads==0&&!s.NoSkip&&!s.NoSkipAll&&!s.SkipStop&&!s.EditMode;
  VerifySnapshot();return ready;
 }
 string SummonPhase(ulong owner,string field){
  ulong maker=P(owner,field);Object(maker,"PlayMakerFSM");Live(maker);
  ulong f=P(maker,"fsm");Object(f,"Fsm");if(P(f,"owner")!=maker)throw new IOException("Foreign summon FSM");
  return String(P(f,"activeStateName"));
 }
 Widget SummonWidget(ulong owner,string field){
  ulong a=P(owner,field);if(a==0)return null;ulong panel=P(a,"panel");if(panel==0)return null;
  Object(panel,"UIPanel");Live(panel);if(Float(At(panel,"mAlpha"))<0.98f)return null;
  return ReadWidget(a,panel);
 }
 public FriendSummonFrame ReadFriendSummon(){
  if(!friendSummonLayoutEnabled)throw new IOException("Friend summon reader was not enabled");
  var ui=Read();if(ui.SceneChanging||ui.Scene!="SummonRootComponent")throw new IOException("Open the friend point summon screen first");
  ulong c=P(ui.SceneRoot,"summonCtr");Object(c,"SummonControl");Live(c);
  var v=new FriendSummonFrame{Ui=ui,Root=ui.SceneRoot,Control=c,Phase=SummonPhase(c,"fsm"),Info=P(c,"currentGachaInfo"),Dialog=P(c,"confirmDlgInfo"),IsResult=Flag(c,"isResult"),ShowingEffect=Flag(c,"isShowingSummonEffect")};
  Object(v.Info,"VaildGachaInfo");v.GachaId=N(v.Info,"id");v.SubId=N(v.Info,"gachaSubId");v.Name=String(P(v.Info,"name"));
  v.IsPoint=Flag(v.Info,"isPointSummon")&&N(v.Info,"type")==3;
  // Bind banner identity to the current master, rather than its translated text.
  v.Entity=FriendSummonEntity(v.GachaId);
  if(N(v.Entity,"type")!=3||N(v.Entity,"ticketItemId")!=0||String(P(v.Entity,"name"))!=v.Name||!v.IsPoint)throw new IOException("Selected summon does not use friend points");
  ulong game=P(c,"userGameEntity");Object(game,"UserGameEntity");
  var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1||P(games[0],"userId")!=P(game,"userId"))throw new IOException("Foreign summon user");
  v.Owner=P(games[0],"userId");v.Stone=N(games[0],"stone");
  var users=Entities(Master("tblUserGame","TblUserMaster"),2);
  if(users.Length!=1)throw new IOException("Ambiguous friend point inventory");Object(users[0],"TblUserEntity");
  if(P(users[0],"userId")!=v.Owner)throw new IOException("Foreign friend point inventory");v.Points=N(users[0],"friendPoint");
  if(v.Owner==0||v.Points<0||v.Stone<0)throw new IOException("Invalid summon balance");
  ulong ic=P(c,"summonInfoCtr");Object(ic,"SummonInfoControl");Live(ic);
  ulong icGame=P(ic,"usrData");Object(icGame,"UserGameEntity");
  if(P(ic,"currentSummonData")!=v.Info||P(icGame,"userId")!=v.Owner||N(ic,"summonType")!=3)throw new IOException("Summon button belongs to another banner");
  v.AppendDrawCount=N(v.Info,"appendDrawNum");v.AppendPayType=N(v.Info,"appendPayType");v.AppendShopIndex=N(v.Info,"appendShopIdIndex");
  if(v.AppendDrawCount!=100||v.AppendPayType!=3||v.AppendShopIndex!=4||N(ic,"appendGachaTime")!=100||!Flag(ic,"isDispPayMultiExSummon"))throw new IOException("Unsupported or unavailable hundred-draw friend point summon");
  ulong obj=P(ic,"multiExSummon");Object(obj,"SummonObjInfo");
  ulong parts=P(obj,"single");Object(parts,"SummonObjParts");v.DrawButton=SummonWidget(parts,"buttonImg");
  Object(v.Dialog,"SummonConfirmDlgComponent");Live(v.Dialog);v.DialogBaseState=N(v.Dialog,"baseState");v.DialogState=N(v.Dialog,"state");
  if(friendSummonCommonUi!=0){
   ulong common=Singleton(friendSummonCommonUi),shortage=P(common,"svtFrameShortDialog");
   if(shortage!=0){Object(shortage,"ServantFrameShortDlgComponent");if(P(shortage,"m_CachedPtr")!=0){Live(shortage);v.InventoryFull=N(shortage,"baseState")==2;}}
  }
  foreach(string field in new[]{"cautionDlgInfo","infoDlgInfo","limitWarningDlgInfo","automaticSaleDlgComponent"}){
   ulong d=P(c,field);if(d==0)continue;Live(d);if(N(d,"baseState")==2)v.BlockingDialog=true;
  }
  if(v.DialogBaseState==2){
   v.ConfirmButton=SummonWidget(v.Dialog,"confirmBtnLb");
   v.Message=String(P(P(v.Dialog,"confirmTitleLabel"),"mText"))+"\n"+String(P(P(v.Dialog,"confirmDetailLabel"),"mText"))+"\n"+String(P(P(v.Dialog,"infoMsgLabel"),"mText"))+"\n"+String(P(P(v.Dialog,"msgLabel"),"mText"));
  }
  v.Request=P(c,"gachaParamData");
  if(v.Request!=0){
   Object(v.Request,"GachaRqParamData");v.Count=N(v.Request,"gachaTime");v.Cost=N(v.Request,"gachaResourceNum");v.RequestType=N(v.Request,"gachaType");v.TicketItemId=N(v.Request,"ticketItemId");v.ShopIndex=N(v.Request,"shopIdIdx");v.RequestId=N(v.Request,"gachaId");v.RequestSubId=N(v.Request,"gachaSubId");
   v.Append=Flag(v.Request,"isAppendSummon");
  }
  v.Response=P(c,"gachaResInfoList");
  if(v.Response!=0){
   Object(v.Response,"GachaInfos[]");ulong length=U(v.Response+24);if(length>100)throw new IOException("Unsupported summon result count");
   foreach(ulong a in Vector(v.Response,(int)length,100)){Object(a,"GachaInfos");if(N(a,"objectId")<=0||N(a,"num")<1)throw new IOException("Invalid summon result item");}
   v.ResponseCount=(int)length;
  }
  ulong res=P(c,"summonResultInfo");Object(res,"SummonResultComponent");Live(res);
  if(P(res,"summonCtrl")!=c)throw new IOException("Foreign summon result owner");
  v.ResultPhase=SummonPhase(res,"fsm");v.LimitOver=Flag(res,"isLimitOver");v.RepeatButton=SummonWidget(res,"summonBtnLabel");
  if(v.ShowingEffect&&(v.Phase=="Execute_SummonEffect"||v.Phase=="show_effectAnimation"||v.Phase=="WaitSceneAction"))v.Skip=ReadFriendSummonEffect(c);
  v.EffectFinished=v.Skip!=null&&v.Skip.Finished;
  v.EffectRetired=v.Skip!=null&&v.Skip.Retired;
  VerifySnapshot();return v;
 }
}
