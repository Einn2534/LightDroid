using System;using System.IO;using System.Linq;
public sealed partial class FgoFlowReader {
 public sealed class PointNpNotice {
  public ulong Root,ListRoot,Map,Action,Manager,Machine,State,End,EndTarget,CommonClass,Common,Dialog,Click,Owner;public Widget Button;public string Title,Message;
 }
 static void ValidatePointNpNoticeContents(string title,string message){
  const string expected="松永久秀の\n宝具強化専用霊基を手に入れました。\n\n宝具強化専用霊基を使うと\n仮加入状態であっても宝具Lv.を上げることができます。\nサーヴァント宝具強化で、サーヴァントの宝具Lv.を上げましょう！\n\n宝具強化専用霊基は\n強化対象とすることやクエストに同行させることはできません。";
  if(title!="～宝具強化専用霊基について～"||message!=expected)throw new IOException("Unsupported point NPC NP reward notice contents");
 }
 void ValidatePointNpRewardAction(ulong action,ulong list,ulong state){
  Object(action,"ServantRewardAction");Object(list,"ScrTerminalListTop");Object(state,"StateTouchWait");
  if(P(list,"questRewardServantAction")!=action||N(action,"mServantId")!=705501||N(action,"mSvtType")!=12||N(action,"servantNum")!=1||!Flag(action,"mIsDoneLoad")||Flag(action,"mIsPlayReq")||Flag(action,"isPlayFinish")||Flag(action,"isSkip")||Flag(action,"mIsCommandCode"))throw new IOException("Unsupported point NPC NP reward action");
  ulong end=P(action,"mEndAct");Object(end,"Action");ulong target=P(end,"m_target");Object(target,"<>c__DisplayClass291_0");
  if(P(target,"<>4__this")!=list||P(target,"playEndAction")==0)throw new IOException("Point NPC NP reward has a foreign completion");
 }
 PointNpNotice ReadPointNpNoticeContext505(ulong owner,ulong commonClass){
  var entryScene=ReadScene();
  if(entryScene.SceneChanging||entryScene.Scene!="TerminalSceneComponent"||entryScene.SceneState!="Idle"){VerifySnapshot();return null;}
  ulong entryRoot=entryScene.SceneRoot;Object(entryRoot,"TerminalSceneComponent");Live(entryRoot);ulong entryList=P(entryRoot,"mTerminalList");Object(entryList,"ScrTerminalListTop");Live(entryList);
  if(P(entryList,"mTerminalScene")!=entryRoot)throw new IOException("Foreign point NPC NP terminal");
  // Other quest returns can have no map/war entity yet. They cannot own this
  // chapter-five notice and need no map traversal by this specialized reader.
  if(N(entryList,"originQuestId")!=94164005){VerifySnapshot();return null;}
  var terminal=ReadEventMapQuestList();var scene=ReadSceneOwned();var t=terminal.Terminal;
  if(terminal.WarId!=9208||terminal.EventId!=80639||N(t.ListRoot,"originQuestId")!=94164005){VerifySnapshot();return null;}
  ulong action=P(t.ListRoot,"questRewardServantAction");if(action==0){VerifySnapshot();return null;}Object(action,"ServantRewardAction");if(P(action,"m_CachedPtr")==0){VerifySnapshot();return null;}
  if(N(action,"mSvtType")!=12){VerifySnapshot();return null;}
  if(scene.SceneChanging||scene.Scene!="TerminalSceneComponent"||scene.SceneState!="Idle"||scene.SceneRoot!=t.Root||P(t.ListRoot,"mTerminalScene")!=t.Root||t.InputEnabled)throw new IOException("Point NPC NP reward terminal is not ready");
  ulong map=P(t.ListRoot,"mTerminalMap");Object(map,"ScrTerminalMap");Live(map);ulong maker=P(map,"targetFsm"),fsm=P(maker,"fsm");Object(maker,"PlayMakerFSM");Object(fsm,"Fsm");
  if(P(map,"terminalScene")!=t.Root||P(fsm,"owner")!=maker||N(map,"currentWarId")!=9208||N(map,"currentMapId")!=9208||String(P(fsm,"activeStateName"))!="State Roring")throw new IOException("Point NPC NP reward has no owned paused map");
  ulong manager,machine,state=MapClearRewardState(action,"ServantRewardAction",out manager,out machine);if(N(manager,"m_state")!=3||Object(state).Name!="StateTouchWait")throw new IOException("Point NPC NP reward is not awaiting its notice or touch");
  ValidatePointNpRewardAction(action,t.ListRoot,state);
  ulong common=Singleton(commonClass),dialog=P(common,"notifiDialog");Object(dialog,"NotificationDialog");Live(dialog);
  var result=new PointNpNotice{Root=t.Root,ListRoot=t.ListRoot,Map=map,Action=action,Manager=manager,Machine=machine,State=state,End=P(action,"mEndAct"),EndTarget=P(P(action,"mEndAct"),"m_target"),CommonClass=commonClass,Common=common,Dialog=dialog,Owner=owner};
  VerifySnapshot();var p=ReadEventProgress(94164005);
  if(owner==0||p.Owner!=owner||p.Phase!=2||p.ClearCount!=1||p.ChallengeCount!=2||p.Status!=0)throw new IOException("Point NPC NP reward lacks the completed fifth main");
  return result;
 }
 public PointNpNotice ReadPointNpNotice505(ulong owner,ulong commonClass){
  var source=ReadPointNpNoticeContext505(owner,commonClass);if(source==null)return null;
  if(N(source.Dialog,"baseState")==0&&!Flag(source.State,"isWaitCloseDialog")){VerifySnapshot();return null;}
  if(N(source.Dialog,"baseState")!=2||!Flag(source.Dialog,"isButtonEnable")||!Flag(source.State,"isWaitCloseDialog")||P(source.Dialog,"closeEndFunc")!=0)throw new IOException("Point NPC NP notice is not ready");
  source.Click=P(source.Dialog,"clickFunc");IoriOwnedDelegate(source.Click,"ClickDelegate",source.State,"<begin>b__1_0",1);
  ulong label=P(source.Dialog,"okBtnLabel"),panel=P(label,"panel");source.Button=ReadWidget(label,panel);var title=ReadWidget(P(source.Dialog,"titleLabel"),panel);var message=ReadWidget(P(source.Dialog,"messageLabel"),panel);
  if(source.Button==null||title==null||message==null||!source.Button.FullyVisible||!source.Button.CenterVisible||!source.Button.GeometrySupportsInput||source.Button.Text!="閉じる"||!title.CenterVisible||!message.CenterVisible)throw new IOException("Point NPC NP notice controls are unavailable");
  ValidatePointNpNoticeContents(title.Text,message.Text);source.Title=title.Text;source.Message=message.Text;VerifySnapshot();return source;
 }
 public bool ReadPointNpNoticeClosed505(ulong owner,ulong commonClass,ulong root,ulong list,ulong map,ulong action,ulong state,ulong dialog){
  var current=ReadPointNpNoticeContext505(owner,commonClass);if(current==null)throw new IOException("Point NPC NP notice source disappeared before confirmation");
  if(current.Root!=root||current.ListRoot!=list||current.Map!=map||current.Action!=action||current.State!=state||current.Dialog!=dialog)throw new IOException("Point NPC NP notice closed into another owner");
  bool closed=N(dialog,"baseState")==0&&!Flag(state,"isWaitCloseDialog");VerifySnapshot();return closed;
 }
}
