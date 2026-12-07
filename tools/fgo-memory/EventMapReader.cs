using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

// Separate map navigation. The list reader and its input gate are unchanged.
public sealed partial class FgoFlowReader {
 // The PowerShell Kanda guard reads through this reader's observed set.
 // Verify it before another native entry point can reset that snapshot.
 public void VerifyEventKandaPartyItemsSnapshot(){VerifySnapshot();}
 public sealed class MapClearReward {
  public ulong Root,ListRoot,Map,Fsm,Action,Manager,Machine,State,Callback,CallbackTarget,Touch,Overlay,Prompt,Panel,TouchParent;public int WarId,EventId,QuestId,ServantId;
  public string Kind;public Widget TouchPoint;public string[] Messages;public ulong[] Labels;
 }
 public static double[] ProjectEventMapRewardTouch(float[] first,float[] second,float[] camera,int width,int height,int pivot){
  var b1=Project(first,camera,width,height,pivot);var b=Project(second,camera,width,height,pivot);
  if(Math.Abs(b1[0]-b[0])>0.5||Math.Abs(b1[1]-b[1])>0.5||new[]{b1,b}.Any(x=>x[0]<12||x[0]>1268||x[1]<58||x[1]>708||x[4]-x[2]<24||x[5]-x[3]<24))throw new IOException("Map servant reward touch geometry is unsupported");
  return b;
 }
 ulong MapClearRewardState(ulong action,string type,out ulong manager,out ulong machine,bool retired=false){
  Object(action,type);if(retired){if(P(action,"m_CachedPtr")!=0)throw new IOException("Reward action is not retired");}else Live(action);manager=P(action,"mFSM");Object(manager,"CStateManager`1");machine=P(manager,"m_fsm");Object(machine,"CFSM`1");
  if(P(machine,"that")!=action)throw new IOException("Foreign map clear reward state machine");
  ulong state=P(machine,"m_current"),table=P(manager,"m_state_table");int index=N(manager,"m_state");
  var states=Vector(table,checked((int)U(table+24)),16);
  if(index<0||index>=states.Length||states[index]!=state)throw new IOException("Map clear reward state table changed");return state;
 }
 public MapClearReward ReadEventMapClearReward(int warId,int eventId,int questId){
  var map=ReadEventMap(warId);if(map.EventId!=eventId)throw new IOException("Foreign map clear reward event");
  if(map.State!="State Roring"){VerifySnapshot();return null;}
  ulong action=P(map.ListRoot,"questRewardItemAction"),manager,machine;if(action==0){VerifySnapshot();return null;}
  if(N(map.ListRoot,"originQuestId")!=questId)throw new IOException("Map item reward belongs to another completed quest");
  ulong state=MapClearRewardState(action,"QuestRewardItemAction",out manager,out machine);
  if(Object(state).Name!="StateTouchWait"||N(manager,"m_state")!=4){VerifySnapshot();return null;}
  if(Flag(action,"forcePause"))throw new IOException("Map clear reward is paused");
  ulong callback=P(action,"mEndAct");Object(callback,"Action");ulong target=P(callback,"m_target");
  if(P(target,"<>4__this")!=map.ListRoot||P(target,"playEndAction")==0)throw new IOException("Foreign map clear reward completion callback");
  ulong touch=P(action,"mScreenTouchInfo");Object(touch,"ScreenTouchInformationComponent");Live(touch);
  ulong overlay=P(touch,"overSp");Object(overlay,"UISprite");Live(overlay);ulong panel=P(overlay,"panel");Object(panel,"UIPanel");Live(panel);
  if(String(P(overlay,"mSpriteName"))!="img_txt_touchscreen"||Flag(touch,"isOnClick"))throw new IOException("Map clear reward touch is already submitted or unsupported");
  // This prefab's blinking overlay is a child of its visible prompt. Keep
  // the controller reference and verify that exact parent, never another
  // same-named sprite merely sharing the panel.
  ulong prompt=overlay,parent=P(overlay,"mParent");
  if(parent!=0&&Object(parent).Name=="UISprite"){
   Live(parent);if(P(parent,"panel")!=panel||String(P(parent,"mSpriteName"))!="img_txt_touchscreen")throw new IOException("Foreign map item reward prompt parent");prompt=parent;
  }
  var promptWidget=ReadWidget(prompt,panel);
  if(promptWidget==null||!promptWidget.FullyVisible||!promptWidget.CenterVisible||!promptWidget.GeometrySupportsInput)throw new IOException("Map item reward prompt is not visible");
  ulong array=P(action,"itemLabelDispList");Object(array,"UILabel[]");var labels=Vector(array,checked((int)U(array+24)),4);var messages=new List<string>();
  if(labels.Length<1)throw new IOException("Map clear reward has no item labels");
  foreach(ulong label in labels){Object(label,"UILabel");var widget=ReadWidget(label,panel);if(widget==null||!widget.CenterVisible||!widget.Text.EndsWith(" GET!",StringComparison.Ordinal))throw new IOException("Map clear reward label is not owned and visible");messages.Add(widget.Text);}
  var result=new MapClearReward{Kind="items",QuestId=questId,Root=map.Root,ListRoot=map.ListRoot,Map=map.Map,Fsm=map.Fsm,WarId=warId,EventId=eventId,Action=action,Manager=manager,Machine=machine,State=state,Callback=callback,CallbackTarget=target,Touch=touch,Overlay=overlay,Prompt=prompt,Panel=panel,Messages=messages.ToArray(),Labels=labels};
  VerifySnapshot();return result;
 }
 public bool ReadEventMapClearRewardClosed(int warId,int eventId,ulong expectedRoot,ulong expectedList,ulong expectedMap,ulong expectedAction){
  var terminal=ReadEventMapQuestList();var t=terminal.Terminal;ulong map=P(t.ListRoot,"mTerminalMap");Object(map,"ScrTerminalMap");Live(map);
  if(terminal.WarId!=warId||terminal.EventId!=eventId||t.Root!=expectedRoot||t.ListRoot!=expectedList||map!=expectedMap||P(map,"terminalScene")!=expectedRoot||N(map,"currentWarId")!=warId)throw new IOException("Map clear reward returned to another owner");
  ulong action=P(t.ListRoot,"questRewardItemAction"),manager,machine;if(action==0){VerifySnapshot();return true;}if(action!=expectedAction)throw new IOException("Map clear reward action was replaced");
  ulong state=MapClearRewardState(action,"QuestRewardItemAction",out manager,out machine);
  if(Object(state).Name!="StateNone"||N(manager,"m_state")!=0){VerifySnapshot();return false;}
  ulong array=P(action,"itemLabelDispList");Object(array,"UILabel[]");var labels=Vector(array,checked((int)U(array+24)),4);
  foreach(ulong label in labels){Object(label,"UILabel");if(ReadWidget(label,P(label,"panel"))!=null){VerifySnapshot();return false;}}
  VerifySnapshot();return true;
 }
 void ValidateRetiredMapItemReward(ulong action,ulong list,ulong expectedManager,ulong expectedMachine,ulong callback,ulong target,ulong touch,ulong overlay,ulong prompt,ulong[] labels){
  ulong manager,machine,state=MapClearRewardState(action,"QuestRewardItemAction",out manager,out machine,true);
  if(manager!=expectedManager||machine!=expectedMachine||N(manager,"m_state")!=0||Object(state).Name!="StateNone")throw new IOException("Retired map item reward has no saved end state");
  if(P(action,"mEndAct")!=callback||P(action,"mScreenTouchInfo")!=touch)throw new IOException("Retired map item reward source changed");
  Object(callback,"Action");if(P(callback,"m_target")!=target)throw new IOException("Retired map item reward callback changed");
  Object(target,"<>c__DisplayClass290_0");if(P(target,"<>4__this")!=list)throw new IOException("Foreign retired map item reward owner");
  ulong next=P(target,"playEndAction");Object(next,"Action`1");ulong closure=P(next,"m_target");Object(closure,"<>c__DisplayClass287_0");
  if(P(closure,"<>4__this")!=list)throw new IOException("Foreign retired map item reward continuation");
  Object(touch,"ScreenTouchInformationComponent");Object(overlay,"UISprite");Object(prompt,"UISprite");
  if(P(touch,"overSp")!=overlay||new[]{touch,overlay,prompt}.Any(a=>P(a,"m_CachedPtr")!=0)||P(overlay,"panel")!=0||P(prompt,"panel")!=0)throw new IOException("Map item reward touch surfaces are not retired");
  ulong array=P(action,"itemLabelDispList");Object(array,"UILabel[]");var current=Vector(array,checked((int)U(array+24)),4);
  if(labels==null||labels.Length<1||labels.Length>4||!current.SequenceEqual(labels))throw new IOException("Retired map item reward labels changed");
  foreach(ulong label in current){Object(label,"UILabel");if(P(label,"m_CachedPtr")!=0||P(label,"panel")!=0)throw new IOException("Map item reward label is not retired");}
 }
 public bool ReadEventMapClearRewardEnd(int warId,int eventId,ulong root,ulong list,ulong map,ulong action,ulong manager,ulong machine,ulong callback,ulong target,ulong touch,ulong overlay,ulong prompt,ulong[] labels){
  var current=ReadEventMap(warId);
  if(current.EventId!=eventId||current.Root!=root||current.ListRoot!=list||current.Map!=map)throw new IOException("Map item reward end returned to another owner");
  if(!current.InputEnabled&&!current.ListInputEnabled){VerifySnapshot();return false;}
  ulong slot=P(list,"questRewardItemAction");
  if(slot==0){VerifySnapshot();return true;}
  if(slot!=action)throw new IOException("Map item reward end action was replaced");Object(action,"QuestRewardItemAction");
  if(P(action,"m_CachedPtr")!=0)return ReadEventMapClearRewardClosed(warId,eventId,root,list,map,action);
  ValidateRetiredMapItemReward(action,list,manager,machine,callback,target,touch,overlay,prompt,labels);VerifySnapshot();return true;
 }
 public MapClearReward ReadEventMapServantReward(int warId,int eventId,int questId){
  var map=ReadEventMap(warId);if(map.EventId!=eventId)throw new IOException("Foreign map servant reward event");
  if(map.State!="State Roring"){VerifySnapshot();return null;}
  ulong action=P(map.ListRoot,"questRewardServantAction"),manager,machine;if(action==0){VerifySnapshot();return null;}
  if(N(map.ListRoot,"originQuestId")!=questId)throw new IOException("Map servant reward belongs to another completed quest");
  ulong state=MapClearRewardState(action,"ServantRewardAction",out manager,out machine);
  if(Object(state).Name!="StateTouchWait"||N(manager,"m_state")!=3){VerifySnapshot();return null;}
  int id=N(action,"mServantId");
  if(id<=0||N(action,"servantNum")!=1||N(action,"mSvtType")!=1||!Flag(action,"mIsDoneLoad")||Flag(action,"mIsPlayReq")||Flag(action,"isPlayFinish")||Flag(action,"isSkip")||Flag(action,"mIsCommandCode"))throw new IOException("Map servant acquisition is unsupported or not ready");
  ulong callback=P(action,"mEndAct");Object(callback,"Action");ulong target=P(callback,"m_target");
  if(P(target,"<>4__this")!=map.ListRoot||P(target,"playEndAction")==0)throw new IOException("Foreign map servant reward completion callback");
  ulong parent=P(action,"mTouchParent");Object(parent,"GameObject");Live(parent);
  ulong touch=P(action,"mScreenTouchInfo");Object(touch,"ScreenTouchInformationComponent");Live(touch);ulong overlay=P(touch,"overSp");Object(overlay,"UISprite");Live(overlay);
  if(String(P(overlay,"mSpriteName"))!="img_txt_touchscreen"||Flag(touch,"isOnClick"))throw new IOException("Map servant reward touch was already submitted");
  ulong panel=P(overlay,"panel");Object(panel,"UIPanel");Live(panel);if(N(panel,"mClipping")!=0)throw new IOException("Map servant reward touch is clipped");
  // As in battle result showEq, StateTouchWait owns the full-screen surface;
  // its decorative prompt may be alpha-hidden. Derive a point inside that
  // prompt's actual transform, without requiring its blinking alpha.
  var camera=Floats(At(panel,"worldToLocal"),16);int width=N(overlay,"mWidth"),height=N(overlay,"mHeight"),pivot=N(overlay,"mPivot");
  // Only this prompt's pulsing local matrix is allowed to change. Read it
  // twice and require the same interior center; camera, dimensions, owner,
  // callback and touch-state bytes remain in the structural snapshot.
  var structural=observed;float[] first,second;
  try{observed=new();first=Floats(At(overlay,"mLocalToPanel"),16);observed=new();second=Floats(At(overlay,"mLocalToPanel"),16);}finally{observed=structural;}
  var b=ProjectEventMapRewardTouch(first,second,camera,width,height,pivot);
  var point=new Widget{Address=overlay,Panel=panel,PanelDepth=N(panel,"mDepth"),Type="OwnedMapRewardTouch",Text="img_txt_touchscreen",X=b[0],Y=b[1],Left=b[2],Top=b[3],Right=b[4],Bottom=b[5],CenterVisible=true,FullyVisible=b[2]>=0&&b[3]>=0&&b[4]<=1280&&b[5]<=720};
  var result=new MapClearReward{Kind="servant",QuestId=questId,ServantId=id,TouchParent=parent,TouchPoint=point,Root=map.Root,ListRoot=map.ListRoot,Map=map.Map,Fsm=map.Fsm,WarId=warId,EventId=eventId,Action=action,Manager=manager,Machine=machine,State=state,Callback=callback,CallbackTarget=target,Touch=touch,Overlay=overlay,Panel=panel,Messages=Array.Empty<string>(),Labels=Array.Empty<ulong>()};
  VerifySnapshot();return result;
 }
 public bool ReadEventMapServantRewardClosed(int warId,int eventId,ulong expectedRoot,ulong expectedList,ulong expectedMap,ulong expectedAction){
  var terminal=ReadEventMapQuestList();var t=terminal.Terminal;ulong map=P(t.ListRoot,"mTerminalMap");Object(map,"ScrTerminalMap");Live(map);
  if(terminal.WarId!=warId||terminal.EventId!=eventId||t.Root!=expectedRoot||t.ListRoot!=expectedList||map!=expectedMap||P(map,"terminalScene")!=expectedRoot||N(map,"currentWarId")!=warId)throw new IOException("Map servant reward returned to another owner");
  ulong action=P(t.ListRoot,"questRewardServantAction");if(action==0){VerifySnapshot();return true;}if(action!=expectedAction)throw new IOException("Map servant reward action was replaced");
  // A destroyed managed reference can remain in this slot. It is not by
  // itself a closure proof; the separate retired-End reader owns that case.
  Object(action,"ServantRewardAction");VerifySnapshot();return false;
 }
 public MapClearReward ReadEventMapServantRewardEnd(int warId,int eventId,int questId,int servantId,ulong commonClass){
  var terminal=ReadEventMapQuestList();var t=terminal.Terminal;
  if(terminal.WarId!=warId||terminal.EventId!=eventId)throw new IOException("Foreign retired servant reward event");
  ulong map=P(t.ListRoot,"mTerminalMap");Object(map,"ScrTerminalMap");Live(map);
  if(P(map,"terminalScene")!=t.Root||N(map,"currentWarId")!=warId)throw new IOException("Foreign retired reward map");
  ulong maker=P(map,"targetFsm");Object(maker,"PlayMakerFSM");Live(maker);ulong fsm=P(maker,"fsm");Object(fsm,"Fsm");if(P(fsm,"owner")!=maker)throw new IOException("Foreign retired reward map FSM");
  if(!t.InputEnabled||t.Fsm!="WaitInput"||t.SceneState!="Idle"||String(P(fsm,"activeStateName"))!="Map Touch Disable"){VerifySnapshot();return null;}
  ulong action=P(t.ListRoot,"questRewardServantAction");if(action==0){VerifySnapshot();return null;}Object(action,"ServantRewardAction");
  if(P(action,"m_CachedPtr")!=0){VerifySnapshot();return null;}
  if(N(t.ListRoot,"originQuestId")!=questId||N(action,"mServantId")!=servantId||N(action,"mSvtType")!=1||N(action,"servantNum")!=1||Flag(action,"mIsCommandCode"))throw new IOException("Retired servant reward changed");
  ulong manager,machine,state=MapClearRewardState(action,"ServantRewardAction",out manager,out machine,true);
  if(Object(state).Name!="StateEnd"||N(manager,"m_state")!=7){VerifySnapshot();return null;}
  ulong callback=P(action,"mEndAct");Object(callback,"Action");ulong target=P(callback,"m_target");if(P(target,"<>4__this")!=t.ListRoot)throw new IOException("Foreign retired reward callback");
  ulong touch=P(action,"mScreenTouchInfo");Object(touch,"ScreenTouchInformationComponent");ulong overlay=P(touch,"overSp");Object(overlay,"UISprite");ulong parent=P(action,"mTouchParent");Object(parent,"GameObject");
  if(new[]{touch,overlay,parent}.Any(a=>P(a,"m_CachedPtr")!=0)){VerifySnapshot();return null;}
  ulong common=Singleton(commonClass);foreach(string field in new[]{"servantStatusDialog","servantStatusDialogFront","servantEquipStatusDialog","servantCoinConfirmDialog"})if(P(common,field)!=0){VerifySnapshot();return null;}
  var result=new MapClearReward{Kind="servant",Root=t.Root,ListRoot=t.ListRoot,Map=map,Fsm=fsm,WarId=warId,EventId=eventId,QuestId=questId,ServantId=servantId,Action=action,Manager=manager,Machine=machine,State=state,Callback=callback,CallbackTarget=target,Touch=touch,Overlay=overlay,TouchParent=parent};
  VerifySnapshot();return result;
 }
 public sealed class MapTemporaryJoinNotice {
  public ulong Root,ListRoot,Map,Action,State,Script,Template,Closure,Dialog,Callback,CloseEvent;public int WarId,EventId,QuestId,ServantId;
  public string Title,Message;public Widget Button;
 }
 public sealed class MapAcquisitionDetail {
  public ulong Root,ListRoot,Map,Action,State,Common,Dialog,Callback,Info,UserView,HeaderLabel,TabTitle;public int WarId,EventId,QuestId,ServantId;public string ClassName;public Widget Button;
 }
 public MapAcquisitionDetail ReadEventMapServantDetail(int warId,int eventId,int questId,int servantId,ulong commonClass){
  var map=ReadEventMap(warId);if(map.EventId!=eventId)throw new IOException("Foreign acquisition detail event");
  return ReadAcquisitionDetailCore(map,warId,eventId,questId,servantId,commonClass,questId);
 }
 MapAcquisitionDetail ReadAcquisitionDetailCore(EventMap map,int warId,int eventId,int questId,int servantId,ulong commonClass,int displayBeforeQuestId){
  if(map.State!="State Roring"){VerifySnapshot();return null;}
  ulong action=P(map.ListRoot,"questRewardServantAction"),manager,machine;if(action==0){VerifySnapshot();return null;}
  if(N(map.ListRoot,"originQuestId")!=questId)throw new IOException("Acquisition detail belongs to another quest");
  ulong state=MapClearRewardState(action,"ServantRewardAction",out manager,out machine);
  if(Object(state).Name!="StateDetail"||N(manager,"m_state")!=5){VerifySnapshot();return null;}
  if(P(state,"that")!=action||N(action,"mServantId")!=servantId||N(action,"mSvtType")!=1||N(action,"servantNum")!=1||Flag(action,"mIsCommandCode"))throw new IOException("Acquisition detail servant changed");
  ulong end=P(action,"mEndAct");Object(end,"Action");if(P(P(end,"m_target"),"<>4__this")!=map.ListRoot)throw new IOException("Foreign acquisition detail return owner");
  ulong common=Singleton(commonClass),dialog=P(common,"servantStatusDialog");Object(dialog,"ServantStatusDialog");Live(dialog);
  foreach(string other in new[]{"servantStatusDialogFront","servantEquipStatusDialog","servantCoinConfirmDialog"})if(P(common,other)!=0)throw new IOException("Another servant detail occupies the acquisition frame");
  ulong callback=P(dialog,"callbackFunc");Object(callback,"EndDelegate");if(P(callback,"m_target")!=state)throw new IOException("Acquisition detail callback is not its reward state");
  if(N(dialog,"kind")!=6||N(dialog,"tabKind")!=0||Flag(dialog,"isExit")||Flag(dialog,"isInit"))throw new IOException("Acquisition detail is not ready");
  ulong info=P(dialog,"mainInfo");Object(info,"ServantStatusListViewItem");ulong view=P(info,"userSvtEntity");Object(view,"UserServantEntity");
  // This screen deliberately uses a dummy display entity. Bind it to the
  // same reward action, never treat its placeholder IDs as user inventory.
  if(view!=P(action,"userSvtEntity")||N(info,"<BeforeClearQuestId>k__BackingField")!=displayBeforeQuestId)throw new IOException("Acquisition detail displays another reward");
  ulong label=P(dialog,"servantClassNameLabel"),panel=P(label,"panel");Object(label,"UILabel");Object(panel,"UIPanel");Live(panel);var caption=ReadWidget(label,panel);
  ulong tab=P(dialog,"statusTitleSprite");var selected=ReadWidget(tab,P(tab,"panel"));
  if(caption==null||!caption.CenterVisible||string.IsNullOrWhiteSpace(caption.Text)||selected==null||!selected.CenterVisible||selected.Text!="btn_txt_status_on")throw new IOException("Acquisition status frame is not visible");
  // Use the existing detail-navigation rule: the unique named Return in
  // the displayed dialog's owned header panel. The action's StateDetail
  // callback and view backlink additionally pin its acquisition owner.
  var backs=new List<Widget>();foreach(ulong a in List(P(panel,"widgets"))){if(Object(a).Name!="UISprite")continue;var w=ReadWidget(a,panel);if(w!=null&&w.CenterVisible&&w.Text=="btn_servantdetail_return2")backs.Add(w);}
  if(backs.Count!=1||!backs[0].FullyVisible||!backs[0].GeometrySupportsInput)throw new IOException("Acquisition detail return control is ambiguous");
  VerifySnapshot();return new MapAcquisitionDetail{Root=map.Root,ListRoot=map.ListRoot,Map=map.Map,Action=action,State=state,Common=common,Dialog=dialog,Callback=callback,Info=info,UserView=view,HeaderLabel=label,TabTitle=tab,WarId=warId,EventId=eventId,QuestId=questId,ServantId=servantId,ClassName=caption.Text,Button=backs[0]};
 }
 ulong MapScriptStaticPointer(ulong scriptClass,string field){
  var c=Class(scriptClass);if(c.Name!="ScriptManager"||c.StaticFields==0)throw new IOException("Foreign map join script class");
  var f=c.Fields.Single(x=>x.Name==field);if(f.Type==0||(BitConverter.ToUInt16(R(f.Type+8,2),0)&0x10)==0)throw new IOException("Map join script field is not static");
  return U(c.StaticFields+(ulong)f.Offset);
 }
 public MapTemporaryJoinNotice ReadEventMapTemporaryJoinNotice(int warId,int eventId,int questId,int servantId,ulong scriptClass,string eventName){
  var map=ReadEventMap(warId);if(map.EventId!=eventId)throw new IOException("Foreign map temporary join event");
  return ReadTemporaryJoinNoticeCore(map,warId,eventId,questId,servantId,scriptClass,eventName,false);
 }
 MapTemporaryJoinNotice ReadTemporaryJoinNoticeCore(EventMap map,int warId,int eventId,int questId,int servantId,ulong scriptClass,string eventName,bool pointEntry){
  if(map.State!="State Roring"){VerifySnapshot();return null;}
  ulong action=P(map.ListRoot,"questRewardServantAction"),manager,machine;if(action==0){VerifySnapshot();return null;}
  if(N(map.ListRoot,"originQuestId")!=questId)throw new IOException("Temporary join notice belongs to another completed quest");
  ulong state=MapClearRewardState(action,"ServantRewardAction",out manager,out machine);
  if(Object(state).Name!="StateTalk"||N(manager,"m_state")!=4){VerifySnapshot();return null;}
  if(N(action,"mServantId")!=servantId||servantId<=0||N(action,"mSvtType")!=1||N(action,"servantNum")!=1||Flag(action,"mIsCommandCode"))throw new IOException("Temporary join servant changed");
  ulong end=P(action,"mEndAct");Object(end,"Action");if(P(P(end,"m_target"),"<>4__this")!=map.ListRoot)throw new IOException("Foreign temporary join reward callback");
  ulong script=Singleton(scriptClass);
  ulong dialog=P(script,"notificationDialog");Object(dialog,"ScriptNotificationDialog");Live(dialog);
  if(N(dialog,"baseState")==0){VerifySnapshot();return null;}
  if(N(dialog,"baseState")!=2||N(dialog,"state")!=2)throw new IOException("Temporary join notice is not ready");
  ulong template=MapScriptStaticPointer(scriptClass,"templateCallbackFunc");Object(template,"Action");ulong closure=P(template,"m_target");
  if(P(closure,"rewardAction")!=action||N(closure,"svtId")!=servantId||N(closure,"limitCount")!=N(action,"mLimitCount")||Flag(closure,"isEventJoinSkip"))throw new IOException("Temporary join script does not belong to this acquisition");
  ulong callback=P(dialog,"callbackFunc");Object(callback,"CallbackFunc");if(P(callback,"m_target")!=script||P(dialog,"closeCallbackFunc")!=0)throw new IOException("Foreign temporary join notice callback");
  ulong control=P(dialog,"closeButton");Object(control,"UICommonButton");Live(control);var events=List(P(control,"onClick"),16);
  if(events.Length!=1||P(events[0],"mTarget")!=dialog||String(P(events[0],"mMethodName"))!="OnClickClose"||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)throw new IOException("Temporary join close control is not ready");
  ulong close=P(dialog,"closeLabel"),panel=P(close,"panel");var button=ReadWidget(close,panel);var title=ReadWidget(P(dialog,"titleLabel"),panel);var message=ReadWidget(P(dialog,"titledMessageLabel"),panel);
  if(button==null||title==null||message==null||!button.FullyVisible||!button.GeometrySupportsInput||!title.CenterVisible||!message.CenterVisible||button.Text!="閉じる"||
   title.Text!="～仮加入状態のサーヴァントについて～"||string.IsNullOrWhiteSpace(eventName)||
   !(message.Text.Contains("「"+eventName+"」",StringComparison.Ordinal)||(pointEntry&&message.Text.Contains("『"+eventName+"』",StringComparison.Ordinal)))||
   !message.Text.Contains("イベント期間限定で加入します。",StringComparison.Ordinal)||!message.Text.Contains("正式加入となります。",StringComparison.Ordinal))throw new IOException("Temporary join notice contents are unsupported");
  if(pointEntry)ValidatePointEntryJoinContents(title.Text,message.Text,servantId);
  var result=new MapTemporaryJoinNotice{Root=map.Root,ListRoot=map.ListRoot,Map=map.Map,Action=action,State=state,Script=script,Template=template,Closure=closure,Dialog=dialog,Callback=callback,CloseEvent=events[0],WarId=warId,EventId=eventId,QuestId=questId,ServantId=servantId,Title=title.Text,Message=message.Text,Button=button};
  VerifySnapshot();return result;
 }
 public sealed class MapPartyCondition {
  public ulong Root,Setup,Dialog,Callback,Restriction,CloseEvent;public int QuestId,Phase,EventId;public string Title,Message;public Widget Button;
 }
 public bool ReadEventMapPartyConditionClosed(int questId,int phase,int eventId,ulong expectedRoot,ulong expectedSetup,ulong expectedDialog){
  var setup=ReadEventSetup();var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.Scene!="PartyOrganizationRootComponent"||scene.SceneState!="WaitQuest"||scene.SceneRoot!=expectedRoot||setup.Root!=expectedRoot||setup.Setup!=expectedSetup||setup.QuestId!=questId||setup.Phase!=phase)throw new IOException("Map condition closure belongs to another prepared party");
  ulong restriction=P(setup.Root,"questRestrictionInfo");Object(restriction,"QuestRestrictionInfo");
  if(N(restriction,"questId")!=questId||N(restriction,"questPhase")!=phase||N(restriction,"eventId")!=eventId)throw new IOException("Foreign map condition closure restriction");
  ulong dialog=P(setup.Root,"partyOrganizationRestrictionHelpDialog");
  if(dialog==0){VerifySnapshot();return true;}
  if(dialog!=expectedDialog)throw new IOException("Map condition dialog was replaced before closure confirmation");
  Object(dialog,"PartyOrganizationRestrictionHelpDialog");Live(dialog);
  bool closed=N(dialog,"baseState")==0;
  if(closed){ulong label=P(dialog,"closeLabel");if(ReadWidget(label,P(label,"panel"))!=null)closed=false;}
  VerifySnapshot();return closed;
 }
 public MapPartyCondition ReadEventMapPartyCondition(int questId,int phase,int eventId){
  var setup=ReadEventSetup();var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.Scene!="PartyOrganizationRootComponent"||scene.SceneState!="WaitQuest"||scene.SceneRoot!=setup.Root||setup.QuestId!=questId||setup.Phase!=phase)throw new IOException("Map party condition belongs to another quest");
  ulong dialog=P(setup.Root,"partyOrganizationRestrictionHelpDialog");Object(dialog,"PartyOrganizationRestrictionHelpDialog");Live(dialog);
  if(N(dialog,"baseState")!=2||N(dialog,"state")!=2)throw new IOException("Map party condition is not ready");
  ulong callback=P(dialog,"callbackFunc");Object(callback,"CallbackFunc");if(P(callback,"m_target")!=setup.Root)throw new IOException("Foreign map party condition callback");
  ulong restriction=P(setup.Root,"questRestrictionInfo");Object(restriction,"QuestRestrictionInfo");
  if(N(restriction,"questId")!=questId||N(restriction,"questPhase")!=phase||N(restriction,"eventId")!=eventId)throw new IOException("Foreign map party condition restriction");
  ulong control=P(dialog,"closeButton");Object(control,"UICommonButton");Live(control);var events=List(P(control,"onClick"),16);
  if(events.Length!=1||P(events[0],"mTarget")!=dialog||String(P(events[0],"mMethodName"))!="OnClickClose"||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)throw new IOException("Map party condition close is not ready");
  ulong close=P(dialog,"closeLabel"),panel=P(close,"panel");var button=ReadWidget(close,panel);
  var title=ReadWidget(P(dialog,"titleLabel"),panel);var message=ReadWidget(P(dialog,"messageLabel"),panel);
  if(button==null||title==null||message==null||button.Panel!=panel||title.Panel!=panel||message.Panel!=panel||!button.FullyVisible||!button.GeometrySupportsInput||!title.CenterVisible||!message.CenterVisible||button.Text!="閉じる"||
   (title.Text!="[FCF050]編成条件"&&title.Text!="編成条件")||string.IsNullOrWhiteSpace(message.Text))throw new IOException("Map party condition controls are unsupported");
  var result=new MapPartyCondition{Root=setup.Root,Setup=setup.Setup,Dialog=dialog,Callback=callback,Restriction=restriction,CloseEvent=events[0],QuestId=questId,Phase=phase,EventId=eventId,Title=title.Text,Message=message.Text,Button=button};
  VerifySnapshot();return result;
 }
 public Widget ReadEventSupportDragSurface(ulong manager,ulong root,ulong row,int sourceIndex,int sortIndex,int questId,int phase){
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.Scene!="FollowerRootComponent"||scene.SceneRoot!=root||scene.SceneState!="WaitShowFriend")throw new IOException("Support drag scene changed");
  Object(manager,"FollowerSelectItemListViewManager");Live(manager);
  if(P(root,"operationItemListViewManager")!=manager||N(root,"state")!=3||Flag(root,"isForceFadeOut")||!Flag(manager,"isInput")||Flag(manager,"isScrollRefresh")||N(manager,"questId")!=questId||N(manager,"questPhase")!=phase)
   throw new IOException("Support drag owner or quest changed");
  ulong callback=P(manager,"callbackFunc");Object(callback,"CallbackFunc");if(P(callback,"m_target")!=root)throw new IOException("Foreign support drag callback");
  if(!List(P(manager,"itemList"),2048).Contains(row)||!List(P(manager,"itemSortList"),2048).Contains(row))throw new IOException("Support drag row is no longer in this list");
  Object(row,"FollowerSelectItemListViewItem");if(N(row,"index")!=sourceIndex||N(row,"sortIndex")!=sortIndex)throw new IOException("Support drag row changed");
  ulong view=P(row,"viewObject");Object(view,"FollowerSelectItemListViewObject");Live(view);
  if(P(view,"manager")!=manager||P(view,"linkItem")!=row)throw new IOException("Recycled support drag row");
  ulong draw=P(view,"itemDraw");Object(draw,"FollowerSelectItemListViewItemDraw");Live(draw);ulong sprite=P(draw,"baseSprite");Object(sprite,"UISprite");Live(sprite);
  ulong scroll=P(manager,"scrollView");Object(scroll,"UIScrollView");Live(scroll);ulong panel=P(sprite,"panel");
  if(P(scroll,"mPanel")!=panel)throw new IOException("Foreign support drag viewport");
  if(N(scroll,"movement")!=1||Flag(scroll,"mPressed")||Math.Abs(Float(At(scroll,"mScroll")))>0.01||Floats(At(scroll,"mMomentum"),3).Any(x=>Math.Abs(x)>0.01))throw new IOException("Support drag viewport is moving or unsupported");
  var w=ReadWidget(sprite,panel);if(w==null||!w.CenterVisible||!w.GeometrySupportsInput)throw new IOException("Support drag surface is not visible");
  var layout=FgoSupportReader.ProjectLayout(Floats(At(sprite,"mLocalToPanel"),16),Floats(At(panel,"worldToLocal"),16),Floats(At(panel,"mClipRange"),4),Floats(At(panel,"mClipOffset"),2),N(sprite,"mWidth"),N(sprite,"mHeight"),N(sprite,"mPivot"));
  // Match the existing support reader's interior hit point (80 logical units
  // left of the board center). Its decorative right edge lies within 1px of
  // the mask; only the fully visible row height and interior drag path matter.
  if(!layout.FullyVisible||layout.X<=w.Left+12||layout.X>=w.Right-12)throw new IOException("Support drag row is clipped");
  w.X=layout.X;w.Y=layout.Y;w.Type="SupportDragSurface";
  VerifySnapshot();return w;
 }
 public sealed class MapNpcSupportSource {public ulong NpcMasterId,Follower,Leader;public Widget Surface;}
 ulong ValidateMapNpcSupportSource(ulong follower,ulong leader,ulong user,int servantId){
  Object(follower,"FollowerInfo");Object(leader,"ServantLeaderInfo");ulong leaders=P(follower,"eventUserSvtLeaderHash");Object(leaders,"ServantLeaderInfo[]");
  if(!Vector(leaders,checked((int)U(leaders+24)),512).Contains(leader)||P(follower,"userId")!=user||P(leader,"userId")!=user||N(leader,"npcFlag")!=1||N(leader,"classId")!=0||N(leader,"supportDeckId")!=1)throw new IOException("Foreign prepared NPC source");
  ulong svt=At(leader,"svtId"),master=P(follower,"npcFollowerSvtId");if((I(svt)^I(svt+4))!=servantId||servantId<=0||master==0||master>int.MaxValue)throw new IOException("Prepared NPC servant differs from selection");return master;
 }
 public MapNpcSupportSource ReadEventMapNpcSupportSource(ulong manager,ulong root,ulong row,int index,int sort,int questId,int phase,ulong follower,ulong leader,ulong user,int servantId){
  var w=ReadEventSupportDragSurface(manager,root,row,index,sort,questId,phase);
  if(!Flag(row,"isNpc")||P(row,"followerInfo")!=follower||P(row,"servantEntity")!=P(leader,"baseServantEntity"))throw new IOException("Foreign NPC selection row");
  ulong master=ValidateMapNpcSupportSource(follower,leader,user,servantId);int followerIndex=N(row,"followerIndex");ulong array=P(follower,"eventUserSvtLeaderHash");var leaders=Vector(array,checked((int)U(array+24)),512);
  if(followerIndex<0||followerIndex>=leaders.Length||leaders[followerIndex]!=leader||N(follower,"npcInitIdx")!=followerIndex||N(row,"followerClassId")!=8||N(row,"supportDeckId")!=0||Flag(row,"<IsGrandSupport>k__BackingField"))throw new IOException("NPC selection slot changed");
  VerifySnapshot();return new MapNpcSupportSource{NpcMasterId=master,Follower=follower,Leader=leader,Surface=w};
 }
 public sealed class MapNpcPartyReceipt {public ulong Root,Setup,Party,Row,Follower,Leader,User,NpcMasterId;public int QuestId,Phase,ServantId;}
 void ValidateMapNpcCopiedStats(ulong leader,int level,int npLevel,int hp,int atk,int[] skillIds,int[] skillLevels){
  Object(leader,"ServantLeaderInfo");
  if(level<1||npLevel<1||skillIds==null||skillLevels==null||skillIds.Length!=3||skillLevels.Length!=3||N(leader,"lv")!=level||N(leader,"treasureDeviceLv")!=npLevel||N(leader,"hp")!=hp||N(leader,"atk")!=atk)throw new IOException("Copied NPC support stats differ from selection");
  for(int i=0;i<3;i++)if(N(leader,"skillId"+(i+1))!=skillIds[i]||N(leader,"skillLv"+(i+1))!=skillLevels[i])throw new IOException("Copied NPC support skills differ from selection");
 }
 void ValidateMapNpcPartySlot(ulong root,ulong row,ulong follower,ulong leader,ulong npcMasterId){
  Object(root,"PartyOrganizationRootComponent");Object(row,"PartyOrganizationListViewItem");Object(follower,"FollowerInfo");
  if(npcMasterId==0||P(follower,"npcFollowerSvtId")!=npcMasterId||P(root,"followerInfo")!=follower||N(root,"followerClassId")!=0||N(root,"followerGrandGraphId")!=0||!Flag(row,"isFollower")||P(row,"followerInfo")!=follower||N(row,"followerClassId")!=0||N(row,"followerGrandGraphId")!=0||P(row,"npcFollowerSvtId")!=0)throw new IOException("Prepared NPC party route differs from selection");
  int index=N(row,"followerIndex");ulong source=P(follower,"eventUserSvtLeaderHash");Object(source,"ServantLeaderInfo[]");var leaders=Vector(source,checked((int)U(source+24)),512);
  if(index<0||index>=leaders.Length||leaders[index]!=leader||N(follower,"npcInitIdx")!=index)throw new IOException("Prepared NPC party slot differs from selection");
  // The party copies NPC data into canonical class 0. Its native servant
  // getter chooses user/event hash by quest return type; both branches must
  // resolve to this exact current leader, independent of the old UI objects.
  ulong normal=P(follower,"userSvtLeaderHash");Object(normal,"ServantLeaderInfo[]");var aliases=Vector(normal,checked((int)U(normal+24)),512);
  if(index>=aliases.Length||aliases[index]!=leader)throw new IOException("Prepared NPC party source routes disagree");
  ulong entity=P(leader,"baseServantEntity");Object(entity,"ServantEntity");
  if(P(row,"<BaseServantEntity>k__BackingField")!=entity)throw new IOException("Prepared NPC row servant disagrees with source");
 }
 public MapNpcPartyReceipt ReadEventMapNpcPartyReceipt(int questId,int phase,ulong user,int servantId,ulong npcMasterId,int level,int npLevel,int hp,int atk,int[] skillIds,int[] skillLevels){
  var setup=ReadEventSetup();var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.Scene!="PartyOrganizationRootComponent"||scene.SceneState!="WaitQuest"||scene.SceneRoot!=setup.Root||setup.QuestId!=questId||setup.Phase!=phase)throw new IOException("NPC support has not reached its prepared party");
  ulong party=P(setup.Root,"partyItem");Object(party,"PartyListViewItem");
  if(P(party,"setupInfo")!=P(setup.Root,"setupInfo"))throw new IOException("Foreign NPC support party");
  ulong follower=P(setup.Root,"followerInfo");Object(follower,"FollowerInfo");
  ulong restriction=P(setup.Root,"questRestrictionInfo");Object(restriction,"QuestRestrictionInfo");if(N(restriction,"questId")!=questId||N(restriction,"questPhase")!=phase)throw new IOException("Foreign NPC party restriction");
  ulong array=P(party,"memberList");Object(array,"PartyOrganizationListViewItem[]");var members=Vector(array,checked((int)U(array+24)),6);if(members.Length!=6)throw new IOException("Unsupported NPC support party size");
  var selected=new List<ulong>();foreach(ulong row in members){Object(row,"PartyOrganizationListViewItem");if(P(row,"setupInfo")!=P(setup.Root,"setupInfo")||P(row,"questRestrictionInfo")!=restriction)throw new IOException("Foreign NPC support member");if(Flag(row,"isFollower")){if(P(row,"followerInfo")!=follower)throw new IOException("Prepared NPC support differs from selection");selected.Add(row);}}
  if(selected.Count!=1)throw new IOException("Prepared NPC support is ambiguous");
  int index=N(selected[0],"followerIndex");ulong leaderArray=P(follower,"eventUserSvtLeaderHash");Object(leaderArray,"ServantLeaderInfo[]");var leaders=Vector(leaderArray,checked((int)U(leaderArray+24)),512);if(index<0||index>=leaders.Length)throw new IOException("Invalid copied NPC source index");ulong leader=leaders[index];
  if(ValidateMapNpcSupportSource(follower,leader,user,servantId)!=npcMasterId)throw new IOException("Prepared NPC master differs from selection");
  ValidateMapNpcPartySlot(setup.Root,selected[0],follower,leader,npcMasterId);
  ValidateMapNpcCopiedStats(leader,level,npLevel,hp,atk,skillIds,skillLevels);
  VerifySnapshot();return new MapNpcPartyReceipt{Root=setup.Root,Setup=setup.Setup,Party=party,Row=selected[0],Follower=follower,Leader=leader,User=user,QuestId=questId,Phase=phase,ServantId=servantId,NpcMasterId=npcMasterId};
 }
 public sealed class EventMissionResult {public ulong Root,Manager,Dialog,Callback,CloseEvent,Owner;public int Id,EventId;public string Message;public Widget Button;}
 public bool ReadEventMissionResultAbsent(ulong commonUiClass){
  observed.Clear();classes.Clear();offsets.Clear();
  bool absent=P(Singleton(commonUiClass),"missionRewardGetDlgComp")==0;VerifySnapshot();return absent;
 }
 public EventMissionResult ReadEventMissionResult(int warId,int eventId,int missionId,ulong commonUiClass){
  var progress=ReadEventMissionProgress(eventId,missionId);
  if(progress.Status!=5)throw new IOException("Mission reward is not received");
  var reward=ReadEventRewardPanel(warId);if(reward.EventId!=eventId)throw new IOException("Foreign mission result scene");
  ulong dialog=P(Singleton(commonUiClass),"missionRewardGetDlgComp");
  if(dialog==0){if(ReadSceneOwned().SceneState!="Wait_Action")throw new IOException("Mission result closure is not ready");VerifySnapshot();return null;}
  Object(dialog,"MissionRewardGetDialog");Live(dialog);
  if(N(dialog,"baseState")==0){VerifySnapshot();return null;}
  if(N(dialog,"baseState")!=2||N(dialog,"state")!=2)throw new IOException("Mission result is not ready");
  ulong manager=P(reward.Root,"eventMissionListViewManager");Object(manager,"EventMissionItemListViewManager");Live(manager);
  ulong mission=P(manager,"missionToRecieve");Object(mission,"EventMissionEntity");
  if(N(manager,"currentEventId")!=eventId||P(manager,"eventRootComponent")!=reward.Root||N(manager,"selectEventMissionId")!=missionId||N(mission,"id")!=missionId)
   throw new IOException("Foreign mission reward identity");
  ulong callback=P(dialog,"closeFunc");Object(callback,"ClickDelegate");ulong closure=P(callback,"m_target");
  if(P(closure,"<>4__this")!=manager)throw new IOException("Foreign mission result callback");
  ulong control=P(dialog,"closeButton");Object(control,"UICommonButton");Live(control);
  var events=List(P(control,"onClick"),16);
  if(events.Length!=1||P(events[0],"mTarget")!=dialog||String(P(events[0],"mMethodName"))!="OnClickClose"||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)
   throw new IOException("Unsupported mission result close control");
  ulong label=P(dialog,"itemGetDetailLabel");Object(label,"UILabel");Live(label);ulong panel=P(label,"panel");Object(panel,"UIPanel");Live(panel);
  var message=ReadWidget(label,panel);if(message==null||!message.CenterVisible||string.IsNullOrWhiteSpace(message.Text))throw new IOException("Mission result message is unavailable");
  var closes=new List<Widget>();
  foreach(ulong a in List(P(panel,"widgets"))){var w=ReadWidget(a,panel);if(w!=null&&w.CenterVisible&&w.Type=="UILabel"&&w.Text=="閉じる")closes.Add(w);}
  if(closes.Count!=1||!closes[0].FullyVisible||!closes[0].GeometrySupportsInput)throw new IOException("Mission result close label is ambiguous");
  VerifySnapshot();return new EventMissionResult{Root=reward.Root,Manager=manager,Dialog=dialog,Callback=callback,CloseEvent=events[0],Owner=progress.Owner,Id=missionId,EventId=eventId,Message=message.Text,Button=closes[0]};
 }
 public sealed class EventMissionProgress {public ulong Owner,Entity;public int Id,EventId,Status;}
 public EventMissionProgress ReadEventMissionProgress(int eventId,int missionId){
  observed.Clear();classes.Clear();offsets.Clear();return ReadEventMissionProgressOwned(eventId,missionId);
 }
 EventMissionProgress ReadEventMissionProgressOwned(int eventId,int missionId){
  var games=Entities(Master("userGame","UserGameMaster"),2);
  if(games.Length!=1)throw new IOException("Mission user is ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId");
  if(owner==0)throw new IOException("Mission user is unavailable");var result=new EventMissionProgress{Owner=owner,EventId=eventId,Id=missionId};
  foreach(ulong a in Entities(Master("userEventMission","UserEventMissionMaster"),30000)){
   Object(a,"UserEventMissionEntity");if(P(a,"userId")!=owner)throw new IOException("Foreign mission progress owner");
   if(N(a,"missionId")!=missionId)continue;
   if(result.Entity!=0||N(a,"missionTargetId")!=eventId)throw new IOException("Mission progress identity disagrees");
   result.Entity=a;result.Status=N(a,"missionProgressType");
  }
  if(result.Entity==0)throw new IOException("Saved mission progress is unavailable");VerifySnapshot();return result;
 }
 public sealed class EventMissionRow {public ulong Root,Manager,Row,Entity,View;public int EventId,Id,Number,Status,Target,Progress,Index,SortIndex;public string Message;public Widget Button,Surface;}
 public static bool EventMissionCaptionMatches(string displayed,string expected){
  if(string.IsNullOrEmpty(displayed)||string.IsNullOrEmpty(expected))return false;
  string plain=System.Text.RegularExpressions.Regex.Replace(displayed,@"\[(?:[0-9a-fA-F]{6}|-)\]","");
  // NGUI inserts visual line wraps into this label. Retain every other
  // character, including spaces, punctuation, event name and target count.
  return plain.Replace("\r\n","").Replace("\n","")==expected.Replace("\r\n","").Replace("\n","");
 }
 public List<EventMissionRow> ReadEventMissions(int warId,int eventId){
  var reward=ReadEventRewardPanel(warId);if(reward.EventId!=eventId||!Flag(reward.Root,"isMission"))throw new IOException("Foreign mission panel");
  ulong manager=P(reward.Root,"eventMissionListViewManager");Object(manager,"EventMissionItemListViewManager");Live(manager);
  if(P(manager,"eventRootComponent")!=reward.Root||N(manager,"currentEventId")!=eventId||!Flag(manager,"isClickListViewEnabled"))throw new IOException("Mission list is not ready");
  var result=new List<EventMissionRow>();var seen=new HashSet<int>();
  foreach(ulong row in List(P(manager,"itemList"),512)){
   Object(row,"EventMissionItemListViewItem");ulong entity=P(row,"eventMissionEnt");Object(entity,"EventMissionEntity");
   var r=new EventMissionRow{Root=reward.Root,Manager=manager,Row=row,Entity=entity,EventId=N(row,"currentEventId"),Id=N(row,"currentMissionId"),Number=N(row,"dispNo"),Status=N(row,"progStatus"),Target=N(row,"targetNum"),Progress=N(row,"progNum"),Message=String(P(row,"condMsg")),View=P(row,"viewObject"),Index=N(row,"index"),SortIndex=N(row,"sortIndex")};
   if(r.EventId!=eventId||r.Id!=N(entity,"id")||r.Number!=N(entity,"dispNo")||!seen.Add(r.Id))throw new IOException("Foreign mission row");
   if(r.View!=0){Object(r.View,"EventMissionItemListViewObject");Live(r.View);
    if(P(r.View,"manager")!=manager||P(r.View,"linkItem")!=row)throw new IOException("Recycled mission row");
    if(!Flag(r.View,"isBusy")){
     ulong draw=P(r.View,"itemDraw");Object(draw,"EventMissionItemListViewItemDraw");Live(draw);
     ulong board=P(draw,"baseSprite");Object(board,"UISprite");Live(board);r.Surface=ReadWidget(board,P(board,"panel"));
    }
    if(!Flag(r.View,"isBusy")&&Flag(row,"isColliderEnable")&&r.Status==3&&r.Target>0&&r.Progress>=r.Target){
     ulong draw=P(r.View,"itemDraw");Object(draw,"EventMissionItemListViewItemDraw");Live(draw);
     ulong label=P(draw,"missionCondLb"),board=P(draw,"baseSprite");Object(label,"UILabel");Object(board,"UISprite");Live(label);Live(board);
     string displayed=String(P(label,"mText"));
     if(!EventMissionCaptionMatches(displayed,r.Message)||P(label,"panel")!=P(board,"panel"))throw new IOException("Mission caption disagrees");
     var w=ReadWidget(label,P(label,"panel"));var bg=ReadWidget(board,P(board,"panel"));
     if(w!=null&&bg!=null&&bg.FullyVisible&&w.CenterVisible&&w.GeometrySupportsInput&&w.X>bg.Left+2&&w.X<bg.Right-2&&w.Y>bg.Top+2&&w.Y<bg.Bottom-2)r.Button=w;
    }
   }
   result.Add(r);
  }
  VerifySnapshot();return result;
 }
 public sealed class EventMissionList {
  public ulong Root,Manager,Scroll,Owner;public int EventId,MissionId,FilterMode;public Viewport Viewport;public List<EventMissionRow> Rows=new();
 }
 public EventMissionList ReadEventMissionList(int warId,int eventId,int missionId){
  return ReadEventMissionListCore(warId,eventId,missionId,false);
 }
 public EventMissionList ReadEventMissionClearList(int warId,int eventId,int missionId){
  if(warId!=9206||eventId!=80632||missionId<80632001||missionId>80632100)throw new IOException("Unsupported CLEAR mission scroll event");
  return ReadEventMissionListCore(warId,eventId,missionId,true);
 }
 EventMissionList ReadEventMissionListCore(int warId,int eventId,int missionId,bool clear){
  var rows=ReadEventMissions(warId,eventId);var target=rows.SingleOrDefault(r=>r.Id==missionId);
  if(target==null||target.Status!=3||target.Target<=0||target.Progress<target.Target)throw new IOException("Mission scroll target is not claimable");
  var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.Scene!="EventRewardRootComponent"||scene.SceneState!="Wait_Action"||scene.SceneRoot!=target.Root)throw new IOException("Mission scroll scene is not idle");
  ulong manager=target.Manager;
  int filter=clear?1:0;
  if(N(manager,"filterStatus")!=filter||N(manager,"tempFilterStatus")!=0)throw new IOException("Unsupported mission scroll filter");
  if(Flag(manager,"isScrollRefresh"))throw new IOException("Mission list is moving");
  var sorted=List(P(manager,"itemSortList"),512);
  if(sorted.Length==0||sorted.Distinct().Count()!=sorted.Length||!sorted.Contains(target.Row)||sorted.Any(a=>!rows.Any(r=>r.Row==a)))throw new IOException("Mission sorted source changed");
  if(!clear&&(sorted.Length!=rows.Count||!sorted.ToHashSet().SetEquals(rows.Select(r=>r.Row))))throw new IOException("Mission sorted source changed");
  var result=new EventMissionList{Root=target.Root,Manager=manager,EventId=eventId,MissionId=missionId,FilterMode=filter};
  for(int i=0;i<sorted.Length;i++){
   var r=rows.Single(r=>r.Row==sorted[i]);if(r.SortIndex!=i)throw new IOException("Mission sorted row index disagrees");
   if(clear&&(r.Status!=3&&r.Status!=4||r.Target<=0||r.Progress<r.Target))throw new IOException("Incomplete row in CLEAR mission source");result.Rows.Add(r);
  }
  var user=ReadEventMissionProgressOwned(eventId,missionId);
  if(user.Status!=4||user.Owner==0||user.Entity==0)throw new IOException("Mission scroll has no owned unclaimed user record");result.Owner=user.Owner;
  result.Scroll=P(manager,"scrollView");Object(result.Scroll,"UIScrollView");Live(result.Scroll);
  if(N(result.Scroll,"movement")!=1)throw new IOException("Unsupported mission scroll movement");
  if(Flag(result.Scroll,"mPressed")||Math.Abs(Float(At(result.Scroll,"mScroll")))>0.01||Floats(At(result.Scroll,"mMomentum"),3).Any(x=>Math.Abs(x)>0.01))throw new IOException("Mission list is moving");
  result.Viewport=ReadScrollViewport(manager,result.Scroll);
  foreach(var r in rows.Where(r=>r.Surface!=null))if(r.Surface.Panel!=result.Viewport.Panel)throw new IOException("Foreign mission scroll surface");
  VerifySnapshot();return result;
 }
 public sealed class MasterMissionMapBanner {
  public ulong Root,ListRoot,Map,PlayerStatus,Alert,Panel;public Widget Bounds;public List<Widget> Widgets=new();
 }
 public MasterMissionMapBanner ReadMasterMissionMapBanner(int warId,int eventId){
  if(warId!=9206||eventId!=80632)throw new IOException("Unsupported master mission map banner event");
  var terminal=ReadEventMapQuestList();var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.Scene!="TerminalSceneComponent"||scene.SceneState!="Idle"||terminal.WarId!=warId||terminal.EventId!=eventId||terminal.Terminal.Root!=scene.SceneRoot)throw new IOException("Master mission banner has no owned map terminal");
  ulong root=scene.SceneRoot,list=terminal.Terminal.ListRoot,map=P(list,"mTerminalMap"),status=P(root,"mPlayerStatus");Object(status,"ScrPlayerStatus");Live(status);
  if(P(list,"mPlayerStatus")!=status||P(root,"mTerminalMap")!=map)throw new IOException("Master mission banner player status owner changed");
  ulong alert=P(status,"masterMissionAlertPanel");Object(alert,"UIWidget");Live(alert);ulong panel=P(alert,"panel");Object(panel,"UIPanel");Live(panel);
  if(P(alert,"mParent")!=panel||N(panel,"mClipping")!=0||!Flag(alert,"mIsVisibleByAlpha")||!Flag(alert,"mIsVisibleByPanel")||!Flag(alert,"mIsInFront")||Float(At(alert,"finalAlpha"))<0.98f)throw new IOException("Master mission banner is not a visible owned panel");
  var result=new MasterMissionMapBanner{Root=root,ListRoot=list,Map=map,PlayerStatus=status,Alert=alert,Panel=panel};
  foreach(ulong address in List(P(panel,"widgets"),512)){
   var type=Object(address);if(type.Name!="UISprite"&&type.Name!="UILabel"&&type.Name!="UITexture")continue;
   ulong parent=P(address,"mParent");bool owned=false;
   for(int depth=0;depth<16&&parent!=0&&parent!=panel;depth++){if(parent==alert){owned=true;break;}var parentType=Object(parent);if(parentType.Name!="UIWidget"&&parentType.Name!="UISprite"&&parentType.Name!="UILabel"&&parentType.Name!="UITexture")break;Live(parent);parent=P(parent,"mParent");}
   if(!owned)continue;var widget=ReadWidget(address,panel);if(widget!=null&&widget.CenterVisible)result.Widgets.Add(widget);
  }
  if(result.Widgets.Count==0||N(panel,"mDepth")!=25)throw new IOException("Master mission banner has no visible owned widgets");
  double left=Math.Max(0,result.Widgets.Min(w=>w.Left)),top=Math.Max(0,result.Widgets.Min(w=>w.Top)),right=Math.Min(1280,result.Widgets.Max(w=>w.Right)),bottom=Math.Min(720,result.Widgets.Max(w=>w.Bottom));
  if(left>=right||top>=bottom)throw new IOException("Master mission banner bounds are unavailable");
  // The layout widget itself does not enclose its children. Use the visible
  // children's projected union solely as an area to avoid, never as a tap.
  result.Bounds=new Widget{Address=alert,Panel=panel,Type="OwnedMasterMissionAlertBounds",PanelDepth=25,X=(left+right)/2,Y=(top+bottom)/2,Left=left,Top=top,Right=right,Bottom=bottom,Width=(int)Math.Ceiling(right-left),Height=(int)Math.Ceiling(bottom-top),FullyVisible=true,CenterVisible=true};
  VerifySnapshot();return result;
 }
 public Widget ReadEventMissionEntrance(int warId,int eventId){
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.Scene!="TerminalSceneComponent"||scene.SceneState!="Idle")throw new IOException("Mission entrance scene is not ready");
  ulong map=P(scene.SceneRoot,"mTerminalMap"),title=P(scene.SceneRoot,"mTitleInfo");Object(map,"ScrTerminalMap");Live(map);Object(title,"TitleInfoControl");Live(title);
  if(P(map,"terminalScene")!=scene.SceneRoot||N(map,"currentWarId")!=warId||N(title,"mWarEventId")!=eventId||N(title,"mDoneSetEventId")!=eventId)throw new IOException("Foreign event mission entrance");
  ulong war=P(map,"mWarEnt");Object(war,"WarEntity");if(N(war,"id")!=warId||N(war,"eventId")!=eventId)throw new IOException("Mission entrance war disagrees");
  ulong button=P(title,"mEventItemEventBtn");Object(button,"UISprite");Live(button);var w=ReadWidget(button,P(button,"panel"));
  if(w==null||w.Text!="btn_event_1"||!w.FullyVisible||!w.GeometrySupportsInput)throw new IOException("Unsupported event mission entrance button");
  VerifySnapshot();return w;
 }
 public sealed class KingMissionMapStatusBlockers {
  public ulong Root,ListRoot,Map,PlayerStatus,Alert,Panel,Tween,Icon,Notice,Badge,Label;public Widget Bounds;public List<Widget> Widgets=new();
 }
 public KingMissionMapStatusBlockers ReadKingMissionMapStatusBlockers(int warId,int eventId){
  if(warId!=9206||eventId!=80632)throw new IOException("Unsupported king mission status event");
  var banner=ReadMasterMissionMapBanner(warId,eventId);ulong status=banner.PlayerStatus;
  // Discovery above has its own verified snapshot. Rebind every retained owner
  // and alert member before the small geometry snapshot: the status icon has a
  // continuous vertical tween, so unrelated discovery reads must not stretch
  // the final geometry observation interval.
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.Scene!="TerminalSceneComponent"||scene.SceneState!="Idle"||scene.SceneRoot!=banner.Root)throw new IOException("King status scene changed");
  Object(banner.Root,"TerminalSceneComponent");Live(banner.Root);Object(banner.ListRoot,"ScrTerminalListTop");Live(banner.ListRoot);Object(banner.Map,"ScrTerminalMap");Live(banner.Map);Object(status,"ScrPlayerStatus");Live(status);
  if(P(banner.Root,"mTerminalList")!=banner.ListRoot||P(banner.Root,"mTerminalMap")!=banner.Map||P(banner.Root,"mPlayerStatus")!=status||P(banner.ListRoot,"mTerminalScene")!=banner.Root||P(banner.ListRoot,"mTerminalMap")!=banner.Map||P(banner.ListRoot,"mPlayerStatus")!=status||P(banner.Map,"terminalScene")!=banner.Root||N(banner.Map,"currentWarId")!=warId||P(status,"masterMissionAlertPanel")!=banner.Alert)throw new IOException("King status owner changed");
  ulong war=P(banner.Map,"mWarEnt");Object(war,"WarEntity");if(N(war,"id")!=warId||N(war,"eventId")!=eventId)throw new IOException("King status event changed");
  Object(banner.Alert,"UIWidget");Live(banner.Alert);Object(banner.Panel,"UIPanel");Live(banner.Panel);
  if(P(banner.Alert,"panel")!=banner.Panel||P(banner.Alert,"mParent")!=banner.Panel||N(banner.Panel,"mDepth")!=25)throw new IOException("King status panel changed");
  var members=List(P(banner.Panel,"widgets"),512);
  var result=new KingMissionMapStatusBlockers{Root=banner.Root,ListRoot=banner.ListRoot,Map=banner.Map,PlayerStatus=status,Alert=banner.Alert,Panel=banner.Panel};
  result.Tween=P(status,"masterMissionTween");Object(result.Tween,"TweenPosition");Live(result.Tween);
  result.Icon=P(result.Tween,"mRect");Object(result.Icon,"UISprite");Live(result.Icon);
  ulong transform=P(result.Tween,"mTrans");Object(transform,"Transform");Live(transform);
  if(P(result.Icon,"mTrans")!=transform||P(result.Icon,"mParent")!=result.Panel||P(result.Icon,"panel")!=result.Panel)throw new IOException("Foreign master mission status icon");
  result.Notice=P(status,"mMasterMissionNoticeNumber");Object(result.Notice,"NoticeNumberComponent");Live(result.Notice);
  result.Badge=P(result.Notice,"mWidget");Object(result.Badge,"UISprite");Live(result.Badge);result.Label=P(result.Notice,"numberLabel");Object(result.Label,"UILabel");Live(result.Label);
  if(P(result.Badge,"mParent")!=result.Panel||P(result.Label,"mParent")!=result.Badge||P(result.Badge,"panel")!=result.Panel||P(result.Label,"panel")!=result.Panel)throw new IOException("Foreign master mission notice widgets");
  var icon=ReadWidget(result.Icon,result.Panel);var badge=ReadWidget(result.Badge,result.Panel);var label=ReadWidget(result.Label,result.Panel);int number=N(result.Notice,"mNumber");
  if(icon==null||badge==null||label==null||icon.Text!="status_icon_master_mission"||badge.Text!="icon_noticebg_01"||number<1||number>9999||label.Text!=number.ToString(System.Globalization.CultureInfo.InvariantCulture)||!icon.CenterVisible||!badge.CenterVisible||!label.CenterVisible)throw new IOException("Unsupported master mission status display");
  foreach(var old in banner.Widgets){
   Object(old.Address);Live(old.Address);if(!members.Contains(old.Address)||P(old.Address,"panel")!=result.Panel)throw new IOException("King status alert member changed");
   ulong parent=P(old.Address,"mParent");bool owned=false;for(int depth=0;depth<16&&parent!=0&&parent!=result.Panel;depth++){if(parent==result.Alert){owned=true;break;}var type=Object(parent);if(type.Name!="UIWidget"&&type.Name!="UISprite"&&type.Name!="UILabel"&&type.Name!="UITexture")break;Live(parent);parent=P(parent,"mParent");}
   var current=owned?ReadWidget(old.Address,result.Panel):null;if(current==null||!current.CenterVisible)throw new IOException("King status alert changed");result.Widgets.Add(current);
  }
  if(!members.Contains(result.Icon)||!members.Contains(result.Badge)||!members.Contains(result.Label))throw new IOException("King status display left its panel");
  result.Widgets.AddRange(new[]{icon,badge,label});
  if(result.Widgets.Select(w=>w.Address).Distinct().Count()!=result.Widgets.Count||result.Widgets.Any(w=>w.Panel!=result.Panel||w.PanelDepth!=25))throw new IOException("Ambiguous master mission status widgets");
  double left=Math.Max(0,result.Widgets.Min(w=>w.Left)),top=Math.Max(0,result.Widgets.Min(w=>w.Top)),right=Math.Min(1280,result.Widgets.Max(w=>w.Right)),bottom=Math.Min(720,result.Widgets.Max(w=>w.Bottom));
  if(left>=right||top>=bottom)throw new IOException("Master mission status bounds unavailable");
  result.Bounds=new Widget{Address=result.Alert,Panel=result.Panel,Type="OwnedMasterMissionStatusBounds",PanelDepth=25,X=(left+right)/2,Y=(top+bottom)/2,Left=left,Top=top,Right=right,Bottom=bottom,Width=(int)Math.Ceiling(right-left),Height=(int)Math.Ceiling(bottom-top),FullyVisible=true,CenterVisible=true};
  VerifySnapshot();return result;
 }
 public sealed class EventMissionTabControl {
  public ulong Root,Manager,TabManager,Control,ClickEvent,Background,MissionScene,ShopScene,Owner;public int EventId;public Widget Button;
 }
 public bool EventMissionTabSelected(int warId,int eventId,ulong expectedRoot=0){
  var reward=ReadEventRewardPanel(warId);var scene=ReadSceneOwned();
  if(warId!=9206||eventId!=80632||reward.EventId!=eventId||expectedRoot!=0&&reward.Root!=expectedRoot||scene.SceneRoot!=reward.Root)throw new IOException("Foreign mission tab destination");
  bool selected=!scene.SceneChanging&&scene.SceneState=="Wait_Action"&&!reward.Tutorial&&Flag(reward.Root,"isMission")&&N(reward.Root,"state")==6&&N(reward.Root,"currentMoveIdx")==0&&N(reward.Root,"currentEventSlotIndex")==0&&!Flag(reward.Root,"isSwitching");
  VerifySnapshot();return selected;
 }
 public bool EventMissionDirectEntrySelected(int warId,int eventId){
  // Direct entry remembers Mission at state 0; switching from Shop uses 6.
  // Keep the existing switched-tab profile separate and prove the active list.
  var reward=ReadEventRewardPanel(warId);var scene=ReadSceneOwned();
  if(warId!=9206||eventId!=80632||reward.EventId!=eventId||scene.SceneRoot!=reward.Root)throw new IOException("Foreign direct mission entrance");
  if(scene.SceneChanging||scene.SceneState!="Wait_Action"||reward.Tutorial||!Flag(reward.Root,"isMission")||N(reward.Root,"state")!=0||N(reward.Root,"currentMoveIdx")!=0||N(reward.Root,"currentEventSlotIndex")!=0||Flag(reward.Root,"isSwitching")){VerifySnapshot();return false;}
  ulong manager=P(reward.Root,"eventMissionListViewManager");Object(manager,"EventMissionItemListViewManager");Live(manager);
  if(P(manager,"eventRootComponent")!=reward.Root||N(manager,"currentEventId")!=eventId||!Flag(manager,"isClickListViewEnabled")||Flag(manager,"isScrollRefresh"))throw new IOException("Direct mission list is not ready");
  ulong tabs=P(reward.Root,"doubleChangeBtnInfoObj");Object(tabs,"EventRewardButtonChangeManager");Live(tabs);
  if(N(tabs,"eventId")!=eventId||N(tabs,"eventCount")!=2)throw new IOException("Unsupported direct mission tab layout");
  ulong array=P(reward.Root,"eventRewardSceneEntArray");Object(array,"EventRewardSceneEntity[]");if(U(array+24)!=2)throw new IOException("Unsupported direct mission scene count");
  for(int i=0;i<2;i++){
   ulong ent=U(array+32+(ulong)i*8);Object(ent,"EventRewardSceneEntity");
   if(N(ent,"eventId")!=eventId||N(ent,"slot")!=i||N(ent,"type")!=(i==0?4:1)||N(ent,"groupId")!=0||N(ent,"tabImageId")!=i||U(At(ent,"flag"))!=(i==0?0UL:2UL))throw new IOException("Direct mission scene profile changed");
  }
  ulong captions=P(tabs,"btnTxtSprites");Object(captions,"UISprite[]");if(U(captions+24)!=2)throw new IOException("Unsupported direct mission captions");
  ulong on=U(captions+32),off=U(captions+40);Object(on,"UISprite");Live(on);Object(off,"UISprite");Live(off);
  ulong panel=P(on,"panel");Object(panel,"UIPanel");Live(panel);if(P(off,"panel")!=panel)throw new IOException("Foreign direct mission caption panel");
  var selected=ReadWidget(on,panel);var other=ReadWidget(off,panel);
  if(selected==null||other==null||selected.Text!="btn_txt_on_80632_0"||other.Text!="btn_txt_off_80632_1"||!selected.FullyVisible||!other.FullyVisible||!selected.GeometrySupportsInput||!other.GeometrySupportsInput)throw new IOException("Direct mission captions are not selected");
  VerifySnapshot();return true;
 }
 public EventMissionTabControl ReadEventMissionTabControl(int warId,int eventId){
  var reward=ReadEventRewardPanel(warId);var scene=ReadSceneOwned();
  if(warId!=9206||eventId!=80632||reward.EventId!=eventId||reward.Tutorial||scene.SceneChanging||scene.SceneRoot!=reward.Root||scene.SceneState!="Wait_Action"||
   !Flag(reward.Root,"isMission")||N(reward.Root,"state")!=6||N(reward.Root,"currentMoveIdx")!=1||N(reward.Root,"currentEventSlotIndex")!=1||Flag(reward.Root,"isSwitching"))throw new IOException("Mission tab scene is not ready");
  ulong manager=P(reward.Root,"eventMissionListViewManager");Object(manager,"EventMissionItemListViewManager");Live(manager);
  if(P(manager,"eventRootComponent")!=reward.Root||N(manager,"currentEventId")!=0&&N(manager,"currentEventId")!=eventId||Flag(manager,"isClickListViewEnabled"))throw new IOException("Mission tab list is already active or foreign");
  ulong tabs=P(reward.Root,"doubleChangeBtnInfoObj");Object(tabs,"EventRewardButtonChangeManager");Live(tabs);
  if(N(tabs,"eventId")!=eventId||N(tabs,"eventCount")!=2)throw new IOException("Unsupported mission tab layout");
  ulong[] Pair(ulong owner,string field,string type){ulong a=P(owner,field);Object(a,type+"[]");if(U(a+24)!=2)throw new IOException("Unsupported mission tab array");return new[]{U(a+32),U(a+40)};}
  var scenes=Pair(reward.Root,"eventRewardSceneEntArray","EventRewardSceneEntity");
  for(int i=0;i<2;i++){
   Object(scenes[i],"EventRewardSceneEntity");
   if(N(scenes[i],"eventId")!=eventId||N(scenes[i],"slot")!=i||N(scenes[i],"groupId")!=0||N(scenes[i],"type")!=(i==0?4:1)||N(scenes[i],"tabImageId")!=i||U(At(scenes[i],"flag"))!=(i==0?0UL:2UL))throw new IOException("Mission tab scene profile changed");
  }
  var controls=Pair(tabs,"eventBtns","UICommonButton");var backgrounds=Pair(tabs,"eventBtnImages","UISprite");var captions=Pair(tabs,"btnTxtSprites","UISprite");
  var releases=Pair(tabs,"releaseEntityArray","EventRewardSceneReleaseEntity");if(releases.Any(a=>a!=0)||P(tabs,"tabImageIds")!=0)throw new IOException("Unsupported mission tab release gate");
  for(int i=0;i<2;i++){Object(controls[i],"UICommonButton");Live(controls[i]);Object(backgrounds[i],"UISprite");Live(backgrounds[i]);Object(captions[i],"UISprite");Live(captions[i]);}
  ulong control=controls[0];var events=List(P(control,"onClick"),8);
  if(events.Length!=1||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)throw new IOException("Mission tab button is not ready");
  ValidateOwnedNoArgumentCallback(events[0],reward.Root,"OnClickSlot1");
  ulong panel=P(captions[0],"panel");Object(panel,"UIPanel");Live(panel);
  var button=ReadWidget(captions[0],panel);var bg=ReadWidget(backgrounds[0],panel);var selected=ReadWidget(captions[1],P(captions[1],"panel"));
  if(P(backgrounds[0],"panel")!=panel||P(captions[1],"panel")!=panel||button==null||bg==null||selected==null||button.Text!="btn_txt_off_80632_0"||bg.Text!="btn_bg_off_2"||selected.Text!="btn_txt_on_80632_1"||
   !button.FullyVisible||!button.GeometrySupportsInput||!bg.FullyVisible||!bg.GeometrySupportsInput||!selected.FullyVisible||button.X<=bg.Left+2||button.X>=bg.Right-2||button.Y<=bg.Top+2||button.Y>=bg.Bottom-2)throw new IOException("Mission tab surface is not ready");
  var progress=ReadEventMissionProgressOwned(eventId,80632005);if(progress.Status!=4&&progress.Status!=5)throw new IOException("Mission tab has no achieved No5 owner");
  VerifySnapshot();return new EventMissionTabControl{Root=reward.Root,Manager=manager,TabManager=tabs,Control=control,ClickEvent=events[0],Background=backgrounds[0],MissionScene=scenes[0],ShopScene=scenes[1],Owner=progress.Owner,EventId=eventId,Button=button};
 }
 public sealed class EventMissionFilterControl {
  public ulong Root,Manager,Control,ClickEvent,Owner,UserEntity;public int EventId,MissionId,Status;public Widget Button;
 }
 void ValidateEventMissionFilterCallback(ulong action,ulong manager){
  ValidateOwnedNoArgumentCallback(action,manager,"OnClickFilterList");
 }
 void ValidateOwnedNoArgumentCallback(ulong action,ulong manager,string methodName){
  if(P(action,"mTarget")!=manager||String(P(action,"mMethodName"))!=methodName||Flag(action,"mRawDelegate")||Flag(action,"oneShot")||P(action,"mArgs")!=0)throw new IOException("Unsupported mission filter callback arguments");
  ulong parameters=P(action,"mParameters");
  if(!Flag(action,"mCached")){
   Object(parameters,"Parameter[]");
   if(U(parameters+24)!=0||P(action,"mCachedCallback")!=0||P(action,"mMethod")!=0||P(action,"mParameterInfos")!=0)throw new IOException("Unsupported uncached mission filter callback");
   return;
  }
  // NGUI clears mParameters after caching its no-argument callback. Bind
  // that cache to the same manager, reflected method and IL2CPP MethodInfo.
  if(parameters!=0)throw new IOException("Unsupported cached mission filter parameters");
  ulong callback=P(action,"mCachedCallback");Object(callback,"Callback");
  ulong method=P(callback,"method"),reflection=P(action,"mMethod"),infos=P(action,"mParameterInfos");
  Object(reflection,"RuntimeMethodInfo");Object(infos,"RuntimeParameterInfo[]");
  if(P(callback,"m_target")!=manager||P(callback,"method_code")!=manager||P(callback,"delegates")!=0||
   P(reflection,"mhandle")!=method||U(infos+24)!=0||U(method+32)!=Object(manager).Address||R(method+82,1)[0]!=0)
   throw new IOException("Foreign cached mission filter method");
  var name=System.Text.Encoding.ASCII.GetBytes(methodName+"\0");
  if(!R(U(method+24),name.Length).SequenceEqual(name)||U(method)!=P(callback,"method_ptr")||U(method)!=P(callback,"invoke_impl"))throw new IOException("Cached mission filter method identity disagrees");
 }
 public EventMissionFilterControl ReadEventMissionFilterControl(int warId,int eventId,int missionId){
  var reward=ReadEventRewardPanel(warId);var scene=ReadSceneOwned();
  if(reward.EventId!=eventId||!Flag(reward.Root,"isMission")||scene.SceneChanging||scene.SceneRoot!=reward.Root||scene.SceneState!="Wait_Action")throw new IOException("Mission filter scene is not ready");
  ulong manager=P(reward.Root,"eventMissionListViewManager");Object(manager,"EventMissionItemListViewManager");Live(manager);
  int status=N(manager,"filterStatus");
  if(P(manager,"eventRootComponent")!=reward.Root||N(manager,"currentEventId")!=eventId||!Flag(manager,"isClickListViewEnabled")||Flag(manager,"isScrollRefresh")||status<0||status>4||N(manager,"tempFilterStatus")!=0)throw new IOException("Mission filter is not ready");
  var progress=ReadEventMissionProgressOwned(eventId,missionId);
  if(progress.Owner==0||progress.Entity==0||progress.Status!=4)throw new IOException("Mission filter target has no unclaimed user record");
  ulong control=P(manager,"filterBtn");Object(control,"UICommonButton");Live(control);var events=List(P(control,"onClick"),16);
  if(events.Length!=1||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)throw new IOException("Mission filter callback is not ready");
  ValidateEventMissionFilterCallback(events[0],manager);
  ulong sprite=P(manager,"filterBtnTxt");Object(sprite,"UISprite");Live(sprite);var button=ReadWidget(sprite,P(sprite,"panel"));
  if(button==null||!button.FullyVisible||!button.GeometrySupportsInput||string.IsNullOrEmpty(button.Text))throw new IOException("Mission filter caption is not visible");
  if((status==0)!=(button.Text=="btn_txt_all"))throw new IOException("Mission filter is not ready");
  var backgrounds=new List<Widget>();foreach(ulong a in List(P(button.Panel,"widgets"))){
   if(Object(a).Name!="UISprite")continue;var w=ReadWidget(a,button.Panel);
   if(w!=null&&w.Text=="btn_mission_bg"&&Math.Abs(w.X-button.X)<1&&Math.Abs(w.Y-button.Y)<1)backgrounds.Add(w);
  }
  if(backgrounds.Count!=1||!backgrounds[0].FullyVisible||!backgrounds[0].GeometrySupportsInput||button.X<=backgrounds[0].Left+2||button.X>=backgrounds[0].Right-2||button.Y<=backgrounds[0].Top+2||button.Y>=backgrounds[0].Bottom-2)throw new IOException("Mission filter hit surface is ambiguous");
  VerifySnapshot();return new EventMissionFilterControl{Root=reward.Root,Manager=manager,Control=control,ClickEvent=events[0],Owner=progress.Owner,UserEntity=progress.Entity,EventId=eventId,MissionId=missionId,Status=status,Button=button};
 }
 // Map mission lists use an owned chapter caption (e.g. メインクエスト 第二幕)
 // instead of either the full name or the list event's generic caption.
 // Keep that layout in this reader; the existing list label rules stay intact.
 public EventTerminal ReadPointMapTerminal505(){
  // Closed map boards retain retired title widgets. For the owned event map,
  // use the map reader's header-only path until its board enables input.
  var scene=ReadScene();if(scene.SceneChanging||scene.Scene!="TerminalSceneComponent"||scene.SceneState!="Idle")throw new IOException("Event map quest list is not ready");
  ulong root=scene.SceneRoot;Object(root,"TerminalSceneComponent");Live(root);ulong list=P(root,"mTerminalList");Object(list,"ScrTerminalListTop");Live(list);
  ulong map=P(list,"mTerminalMap");Object(map,"ScrTerminalMap");Live(map);
  if(P(list,"mTerminalScene")!=root||P(map,"terminalScene")!=root)throw new IOException("Foreign point-map terminal header");
  int warId=N(map,"currentWarId");VerifySnapshot();return warId==9208?ReadEventMapQuestList():ReadEventTerminal();
 }
 public EventTerminal ReadEventMapQuestList(){
  try{return ReadEventMapQuestListSnapshot();}
  catch(IOException e) when(e.Message=="Invalid flow memory range"&&Equals(e.Data["FlowReadAddress"],"0x0")&&Equals(e.Data["FlowReadLength"],8)){
   // The board can enable input while its row or one of its widgets is still
   // being created. A null object cannot authorize an input.
   VerifySnapshot();
   throw new IOException("Event map quest list is not ready");
  }
 }
 EventTerminal ReadEventMapQuestListSnapshot(){
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.Scene!="TerminalSceneComponent"||scene.SceneState!="Idle")throw new IOException("Event map quest list is not ready");
  var t=new TerminalSnapshot{Root=scene.SceneRoot,SceneState=scene.SceneState};
  t.ListRoot=P(t.Root,"mTerminalList");Object(t.ListRoot,"ScrTerminalListTop");Live(t.ListRoot);
  if(P(t.ListRoot,"mTerminalScene")!=t.Root)throw new IOException("Foreign map quest list");
  ulong map=P(t.ListRoot,"mTerminalMap");Object(map,"ScrTerminalMap");Live(map);
  if(P(map,"terminalScene")!=t.Root)throw new IOException("Foreign map list scene");
  int warId=N(map,"currentWarId");ulong war=P(map,"mWarEnt");
  if(war==0){VerifySnapshot();throw new IOException("Event map quest list is not ready");}Object(war,"WarEntity");
  int eventId=N(war,"eventId");
  if(warId<8000||eventId<=0||N(war,"id")!=warId)throw new IOException("Foreign map quest war");
  var result=new EventTerminal{Terminal=t,WarId=warId,EventId=eventId,WarName=String(P(war,"name"))};
  t.Manager=P(t.ListRoot,"mQuestBoardListViewManager");Object(t.Manager,"QuestBoardListViewManager");Live(t.Manager);
  if(P(t.Manager,"mTerminalScene")!=t.Root||P(t.Manager,"mTerminalList")!=t.ListRoot)throw new IOException("Foreign map quest board");
  ulong items=P(t.Manager,"itemList");t.InputEnabled=items!=0&&Flag(t.Manager,"isInput");t.Fsm=t.InputEnabled?"WaitInput":t.SceneState;
  if(!t.InputEnabled){VerifySnapshot();return result;}t.Viewport=ReadViewport(t.Manager);
  var seen=new HashSet<int>();
  foreach(ulong row in List(items,2048)){
   Object(row,"QuestBoardListViewItem");ulong info=P(row,"<quest_info>k__BackingField");if(info==0)continue;Object(info,"QuestInfo");ulong entity=P(info,"questEnt");Object(entity,"QuestEntity");
   var q=new EventQuest{QuestId=N(info,"questId"),WarId=N(info,"warId"),Name=String(P(entity,"name")),Phase=N(info,"questPhase"),PhaseCount=N(info,"phaseCount"),
    Type=N(entity,"type"),AfterClear=N(entity,"afterClear"),TouchType=N(info,"touchType"),DisplayType=N(info,"dispType"),Chapter=N(entity,"chapterId"),Priority=N(entity,"priority"),
    Flags=U(At(entity,"flag")),ConsumeType=N(entity,"consumeType"),Cost=N(entity,"actConsume")};
   q.Row=new QuestRow{Row=row,Info=info,Entity=entity,QuestId=q.QuestId,WarId=q.WarId,Name=q.Name,View=P(row,"viewObject")};
   if(q.QuestId<=0||!seen.Add(q.QuestId)||q.QuestId!=N(entity,"id")||q.WarId!=warId||!SupportedEventMapQuestPhase(q.Phase,q.PhaseCount,q.Type,q.AfterClear)||q.Cost<0)
    throw new IOException("Invalid map quest list source");
   if(q.Row.View!=0){
    Object(q.Row.View,"QuestBoardListViewObject");Live(q.Row.View);
    if(P(q.Row.View,"manager")!=t.Manager||P(q.Row.View,"linkItem")!=row)throw new IOException("Recycled map quest row");
    ulong draw=P(q.Row.View,"itemDraw");Object(draw,"QuestBoardListViewItemDraw");Live(draw);
    if(P(draw,"mListViewObject")!=q.Row.View)throw new IOException("Foreign map quest draw");
    ulong label=P(draw,"mTitleNameLb");Object(label,"UILabel");Live(label);string text=String(P(label,"mText"));ulong panel=P(label,"panel");Object(panel,"UIPanel");Live(panel);
    bool hidden=HiddenEventMapQuestLabel(text,q.Name,q.Type,q.AfterClear,q.TouchType,q.DisplayType)||(eventId==80639&&(HiddenPointEventQuestLabel(text,q.Name,warId,q.TouchType,q.DisplayType,q.Type,q.AfterClear)||HiddenPointEventUnnamedMainLabel(text,q.Name,q.QuestId,warId,q.TouchType,q.DisplayType,q.Type,q.AfterClear,q.Phase,q.PhaseCount,q.Flags)));
    if(text!=q.Name&&!hidden&&!HiddenEventQuestLabel(text,warId,q.TouchType,q.DisplayType,q.Type,q.AfterClear))throw new IOException("Map quest label disagrees with source");
    if(q.TouchType==0&&q.DisplayType==2&&q.Type==1&&q.AfterClear==1){
     ulong notice=P(draw,"mAdvanceNoticeLb");Object(notice,"UILabel");Live(notice);
     if(P(notice,"panel")!=panel)throw new IOException("Foreign map quest unlock label");
     if(Flag(notice,"mIsVisibleByAlpha")&&Flag(notice,"mIsInFront")&&Float(At(notice,"finalAlpha"))>=0.98f)q.UnlockMessage=String(P(notice,"mText"));
    }else if(text==q.Name){
     ulong board=P(draw,"mcBaseP");Object(board,"UISprite");Live(board);if(P(board,"panel")!=panel)throw new IOException("Foreign map quest board panel");q.Row.Button=ReadWidget(board,panel);
    }
   }
   result.Quests.Add(q);t.Quests.Add(q.Row);
  }
  VerifySnapshot();return result;
 }
 public static bool HiddenEventMapQuestLabel(string text,string name,int type,int afterClear,int touch,int display){
  if(type!=1||afterClear!=1||touch!=0||display!=2||string.IsNullOrEmpty(name))return false;
  int space=name.IndexOf(' ');if(space<=0)return false;
  string chapter=name.Substring(0,space);
  if(!System.Text.RegularExpressions.Regex.IsMatch(chapter,@"^第[一二三四五六七八九十百]+幕$"))return false;
  return text=="メインクエスト "+chapter;
 }
 public static bool SupportedEventMapQuestPhase(int phase,int count,int type,int afterClear){return phase>=0&&count>=1&&(phase<count||(phase==1&&count==1&&type==5&&afterClear==3));}
 bool EventMapQuestSpotMatches(ulong questInfo,ulong quest,ulong spotInfo,ulong warInfo,int spotId,int warId,int eventId){
  if(N(quest,"id")==94162314)return EventMapThirteenthQuestSpotMatches(questInfo,quest,spotInfo,warInfo,spotId,warId,eventId);
  if(N(quest,"spotId")==spotId)return true;
  if(EventMapSecondStageQuestSpotMatches(questInfo,quest,spotInfo,warInfo,spotId,warId,eventId))return true;
  if(N(quest,"id")==94163005)return EventMapKaneijiTerritorySpotMatches(questInfo,quest,spotInfo,warInfo,spotId,warId,eventId);
  if(N(quest,"id")==94162310)return EventMapTenthQuestSpotMatches(questInfo,quest,spotInfo,warInfo,spotId,warId,eventId);
  if(N(quest,"id")==94162309)return EventMapNinthQuestSpotMatches(questInfo,quest,spotInfo,warInfo,spotId,warId,eventId);
  if(N(quest,"id")==94162307)return EventMapSeventhQuestSpotMatches(questInfo,quest,spotInfo,warInfo,spotId,warId,eventId);
  // This story moves from Kanda to Asakusa for its second phase. Read the
  // typed phase detail rather than relaxing the ordinary base-spot check.
  if(warId!=9206||eventId!=80632||N(quest,"id")!=94162305||N(questInfo,"questId")!=94162305||N(questInfo,"questPhase")!=1||N(questInfo,"phaseCount")!=2||N(quest,"spotId")!=920602||spotId!=920600||N(quest,"type")!=1||N(quest,"afterClear")!=1||N(quest,"consumeType")!=1||N(quest,"actConsume")!=0||U(At(quest,"flag"))!=2)return false;
  if(P(questInfo,"<SpotInfo>k__BackingField")!=spotInfo||P(questInfo,"<WarInfo>k__BackingField")!=warInfo)throw new IOException("Moved map quest lost its current spot/war owner");
  var phases=List(P(questInfo,"phaseInfoList"),8);var phaseIds=new HashSet<int>();foreach(ulong phase in phases){Object(phase,"PhaseInfo");int id=N(phase,"phase");if(N(phase,"questId")!=94162305||id<1||id>2||!phaseIds.Add(id))throw new IOException("Moved map quest phase list changed");}if(phases.Length!=2)throw new IOException("Moved map quest has no complete phase list");
  int matches=0;foreach(ulong detail in Entities(Master("mstQuestPhaseDetail","QuestPhaseDetailMaster"),10000)){
   Object(detail,"QuestPhaseDetailEntity");if(N(detail,"questId")!=94162305)continue;int phase=N(detail,"phase");if(phase<1||phase>2||N(detail,"spotId")!=(phase==1?920602:920600)||N(detail,"consumeType")!=1||N(detail,"actConsume")!=0||U(At(detail,"flag"))!=2||!phaseIds.Remove(phase))throw new IOException("Moved map quest phase detail changed");matches++;
  }
  if(matches!=2||phaseIds.Count!=0)throw new IOException("Moved map quest phase details missing");return true;
 }
 bool EventMapSeventhQuestSpotMatches(ulong questInfo,ulong quest,ulong spotInfo,ulong warInfo,int spotId,int warId,int eventId){
  // Act seven's second section moves from Asakusa to Shinagawa. Unlike
  // act five, its second phase is a five-AP battle with different flags.
  if(warId!=9206||eventId!=80632||N(quest,"id")!=94162307||N(questInfo,"questId")!=94162307||N(questInfo,"questPhase")!=1||N(questInfo,"phaseCount")!=2||N(quest,"spotId")!=920600||spotId!=920606||N(quest,"type")!=1||N(quest,"afterClear")!=1||N(quest,"consumeType")!=1||N(quest,"actConsume")!=0||U(At(quest,"flag"))!=0)return false;
  if(P(questInfo,"<SpotInfo>k__BackingField")!=spotInfo||P(questInfo,"<WarInfo>k__BackingField")!=warInfo)throw new IOException("Seventh-act map quest lost its current spot/war owner");
  var phases=List(P(questInfo,"phaseInfoList"),8);var phaseIds=new HashSet<int>();
  foreach(ulong phase in phases){Object(phase,"PhaseInfo");int id=N(phase,"phase");if(N(phase,"questId")!=94162307||id<1||id>2||!phaseIds.Add(id))throw new IOException("Seventh-act map quest phase list changed");}
  if(phases.Length!=2)throw new IOException("Seventh-act map quest has no complete phase list");
  int matches=0;foreach(ulong detail in Entities(Master("mstQuestPhaseDetail","QuestPhaseDetailMaster"),10000)){
   Object(detail,"QuestPhaseDetailEntity");if(N(detail,"questId")!=94162307)continue;int phase=N(detail,"phase");
   if(phase<1||phase>2||N(detail,"spotId")!=(phase==1?920600:920606)||N(detail,"consumeType")!=1||N(detail,"actConsume")!=(phase==1?0:5)||U(At(detail,"flag"))!=(phase==1?2UL:18014398513676288UL)||!phaseIds.Remove(phase))throw new IOException("Seventh-act map quest phase detail changed");matches++;
  }
  if(matches!=2||phaseIds.Count!=0)throw new IOException("Seventh-act map quest phase details missing");return true;
 }
 bool EventMapKaneijiTerritorySpotMatches(ulong questInfo,ulong quest,ulong spotInfo,ulong warInfo,int spotId,int warId,int eventId){
  if(warId!=9206||eventId!=80632||N(quest,"id")!=94163005||N(questInfo,"questId")!=94163005||N(questInfo,"questPhase")!=0||N(questInfo,"phaseCount")!=1||N(quest,"spotId")!=920637||spotId!=920614||N(quest,"type")!=1||N(quest,"afterClear")!=1||N(quest,"consumeType")!=1||N(quest,"actConsume")!=5||U(At(quest,"flag"))!=0)return false;
  if(P(questInfo,"<SpotInfo>k__BackingField")!=spotInfo||P(questInfo,"<WarInfo>k__BackingField")!=warInfo)throw new IOException("Kaneiji territory quest lost its current spot/war owner");
  var phases=List(P(questInfo,"phaseInfoList"),8);if(phases.Length!=1)throw new IOException("Kaneiji territory quest phase list changed");
  Object(phases[0],"PhaseInfo");if(N(phases[0],"questId")!=94163005||N(phases[0],"phase")!=1)throw new IOException("Kaneiji territory quest phase identity changed");
  int matches=0;foreach(ulong detail in Entities(Master("mstQuestPhaseDetail","QuestPhaseDetailMaster"),10000)){
   Object(detail,"QuestPhaseDetailEntity");if(N(detail,"questId")!=94163005)continue;
   if(N(detail,"phase")!=1||N(detail,"spotId")!=920614||N(detail,"consumeType")!=1||N(detail,"actConsume")!=5||U(At(detail,"flag"))!=18014398509481984UL)throw new IOException("Kaneiji territory quest phase detail changed");matches++;
  }
  if(matches!=1)throw new IOException("Kaneiji territory quest phase detail missing or duplicated");return true;
 }
 bool EventMapNinthQuestSpotMatches(ulong questInfo,ulong quest,ulong spotInfo,ulong warInfo,int spotId,int warId,int eventId){
  int completed=N(questInfo,"questPhase");int[] spots={920614,920600,920608};ulong[] flags={2UL,4194304UL,4194304UL};
  if(warId!=9206||eventId!=80632||N(quest,"id")!=94162309||N(questInfo,"questId")!=94162309||completed<1||completed>2||N(questInfo,"phaseCount")!=3||N(quest,"spotId")!=spots[0]||spotId!=spots[completed]||N(quest,"type")!=1||N(quest,"afterClear")!=1||N(quest,"consumeType")!=1||N(quest,"actConsume")!=0||U(At(quest,"flag"))!=0)return false;
  if(P(questInfo,"<SpotInfo>k__BackingField")!=spotInfo||P(questInfo,"<WarInfo>k__BackingField")!=warInfo)throw new IOException("Ninth-act map quest lost its current spot/war owner");
  var phases=List(P(questInfo,"phaseInfoList"),8);var phaseIds=new HashSet<int>();
  foreach(ulong phase in phases){Object(phase,"PhaseInfo");int id=N(phase,"phase");if(N(phase,"questId")!=94162309||id<1||id>3||!phaseIds.Add(id))throw new IOException("Ninth-act map quest phase list changed");}
  if(phases.Length!=3)throw new IOException("Ninth-act map quest has no complete phase list");
  int matches=0;foreach(ulong detail in Entities(Master("mstQuestPhaseDetail","QuestPhaseDetailMaster"),10000)){
   Object(detail,"QuestPhaseDetailEntity");if(N(detail,"questId")!=94162309)continue;int phase=N(detail,"phase");
   if(phase<1||phase>3||N(detail,"spotId")!=spots[phase-1]||N(detail,"consumeType")!=1||N(detail,"actConsume")!=(phase==1?0:5)||U(At(detail,"flag"))!=flags[phase-1]||!phaseIds.Remove(phase))throw new IOException("Ninth-act map quest phase detail changed");matches++;
  }
  if(matches!=3||phaseIds.Count!=0)throw new IOException("Ninth-act map quest phase details missing");return true;
 }
 bool EventMapTenthQuestSpotMatches(ulong questInfo,ulong quest,ulong spotInfo,ulong warInfo,int spotId,int warId,int eventId){
  int completed=N(questInfo,"questPhase");int[] spots={920609,920618,920618,920618,920618},costs={5,0,5,5,0};ulong[] flags={18014398513676288UL,2UL,4194304UL,36028827368947712UL,2UL};
  if(warId!=9206||eventId!=80632||N(quest,"id")!=94162310||N(questInfo,"questId")!=94162310||completed<1||completed>4||N(questInfo,"phaseCount")!=5||N(quest,"spotId")!=spots[0]||spotId!=spots[completed]||N(quest,"type")!=1||N(quest,"afterClear")!=1||N(quest,"consumeType")!=1||N(quest,"actConsume")!=5||U(At(quest,"flag"))!=0)return false;
  if(P(questInfo,"<SpotInfo>k__BackingField")!=spotInfo||P(questInfo,"<WarInfo>k__BackingField")!=warInfo)throw new IOException("Tenth-act map quest lost its current spot/war owner");
  var phases=List(P(questInfo,"phaseInfoList"),8);var phaseIds=new HashSet<int>();
  foreach(ulong phase in phases){Object(phase,"PhaseInfo");int id=N(phase,"phase");if(N(phase,"questId")!=94162310||id<1||id>5||!phaseIds.Add(id))throw new IOException("Tenth-act map quest phase list changed");}
  if(phases.Length!=5)throw new IOException("Tenth-act map quest has no complete phase list");
  int matches=0;foreach(ulong detail in Entities(Master("mstQuestPhaseDetail","QuestPhaseDetailMaster"),10000)){
   Object(detail,"QuestPhaseDetailEntity");if(N(detail,"questId")!=94162310)continue;int phase=N(detail,"phase");
   if(phase<1||phase>5||N(detail,"spotId")!=spots[phase-1]||N(detail,"consumeType")!=1||N(detail,"actConsume")!=costs[phase-1]||U(At(detail,"flag"))!=flags[phase-1]||!phaseIds.Remove(phase))throw new IOException("Tenth-act map quest phase detail changed");matches++;
  }
  if(matches!=5||phaseIds.Count!=0)throw new IOException("Tenth-act map quest phase details missing");return true;
 }
 bool EventMapSecondStageQuestSpotMatches(ulong questInfo,ulong quest,ulong spotInfo,ulong warInfo,int spotId,int warId,int eventId){
  // Map 9207 retains these existing side quests at its own same-named spots.
  // This validates map membership only; it does not authorize their selection.
  int id=N(quest,"id");(int source,int destination,int ap,bool repeat) p=id switch {
   94162500=>(920607,920635,5,false),94162501=>(920608,920628,5,false),94162502=>(920609,920629,5,false),94162503=>(920603,920626,5,false),
   94162504=>(920611,920636,5,false),94162505=>(920612,920641,5,false),94162506 or 94162507=>(920600,920624,5,false),
   94162800=>(920600,920624,30,true),94162801=>(920600,920624,35,true),94162802=>(920600,920624,40,true),94162803=>(920601,920625,40,true),
   94162804=>(920603,920626,40,true),94162805=>(920604,920627,40,true),94162806=>(920613,920631,40,true),94162807=>(920608,920628,40,true),94162808=>(920609,920629,40,true),
   _=>(0,0,0,false)
  };
  if(p.source==0)return false;int completed=N(questInfo,"questPhase");
  if(warId!=9206||eventId!=80632||N(questInfo,"questId")!=id||N(quest,"spotId")!=p.source||spotId!=p.destination||N(quest,"type")!=5||N(quest,"afterClear")!=(p.repeat?3:1)||N(quest,"consumeType")!=1||N(quest,"actConsume")!=p.ap||U(At(quest,"flag"))!=(p.repeat?549755813888UL:0UL)||N(questInfo,"phaseCount")!=1||completed<0||completed>1)return false;
  Object(spotInfo,"SpotInfo");Object(warInfo,"WarInfo");
  if(P(questInfo,"<SpotInfo>k__BackingField")!=spotInfo||P(questInfo,"<WarInfo>k__BackingField")!=warInfo||N(spotInfo,"spotId")!=spotId||N(warInfo,"warId")!=warId||!List(P(spotInfo,"questInfoList"),256).Contains(questInfo))throw new IOException("Second-stage quest lost its current spot/war owner");
  ulong lookup=P(Master("mstSpot","SpotMaster"),"_lookup");ulong original=MissionDictionaryValue(lookup,null,p.source.ToString(),"SpotEntity"),current=MissionDictionaryValue(lookup,null,p.destination.ToString(),"SpotEntity");
  if(P(spotInfo,"mine")!=current||N(original,"id")!=p.source||N(current,"id")!=p.destination||N(original,"warId")!=warId||N(current,"warId")!=warId||N(original,"mapId")!=9206||N(current,"mapId")!=9207||string.IsNullOrWhiteSpace(String(P(original,"name")))||String(P(original,"name"))!=String(P(current,"name")))throw new IOException("Second-stage quest spot masters changed");
  var maps=List(P(warInfo,"mapInfoList"),256).Where(a=>N(a,"mapId")==9207).ToArray();
  if(maps.Length!=1||N(maps[0],"warId")!=warId||!List(P(maps[0],"spotInfoList"),2048).Contains(spotInfo))throw new IOException("Second-stage quest is outside its owned map");
  var phases=List(P(questInfo,"phaseInfoList"),8);if(phases.Length!=1)throw new IOException("Second-stage quest phase list changed");Object(phases[0],"PhaseInfo");
  if(N(phases[0],"questId")!=id||N(phases[0],"phase")!=1)throw new IOException("Second-stage quest phase identity changed");
  if(!p.repeat){ulong detail=MissionDictionaryValue(P(Master("mstQuestPhaseDetail","QuestPhaseDetailMaster"),"_lookup"),null,id+":1","QuestPhaseDetailEntity");
   if(N(detail,"questId")!=id||N(detail,"phase")!=1||N(detail,"spotId")!=p.source||N(detail,"consumeType")!=1||N(detail,"actConsume")!=5||U(At(detail,"flag"))!=18014428574777344UL)throw new IOException("Second-stage defense detail changed");
  }
  return true;
 }
 bool EventMapThirteenthQuestSpotMatches(ulong questInfo,ulong quest,ulong spotInfo,ulong warInfo,int spotId,int warId,int eventId){
  // All three phase details use a different spot from the canonical quest.
  int completed=N(questInfo,"questPhase");int[] costs={5,5,0};ulong[] flags={4194304UL,18014398513676288UL,2UL};
  if(warId!=9206||eventId!=80632||N(quest,"id")!=94162314||N(questInfo,"questId")!=94162314||completed<0||completed>2||N(questInfo,"phaseCount")!=3||N(quest,"spotId")!=920600||spotId!=920624||N(quest,"type")!=1||N(quest,"afterClear")!=1||N(quest,"consumeType")!=1||N(quest,"actConsume")!=5||U(At(quest,"flag"))!=0)return false;
  if(P(questInfo,"<SpotInfo>k__BackingField")!=spotInfo||P(questInfo,"<WarInfo>k__BackingField")!=warInfo)throw new IOException("Thirteenth-act map quest lost its current spot/war owner");
  var phases=List(P(questInfo,"phaseInfoList"),8);var phaseIds=new HashSet<int>();
  foreach(ulong phase in phases){Object(phase,"PhaseInfo");int id=N(phase,"phase");if(N(phase,"questId")!=94162314||id<1||id>3||!phaseIds.Add(id))throw new IOException("Thirteenth-act map quest phase list changed");}
  if(phases.Length!=3)throw new IOException("Thirteenth-act map quest has no complete phase list");
  int matches=0;foreach(ulong detail in Entities(Master("mstQuestPhaseDetail","QuestPhaseDetailMaster"),10000)){
   Object(detail,"QuestPhaseDetailEntity");if(N(detail,"questId")!=94162314)continue;int phase=N(detail,"phase");
   if(phase<1||phase>3||N(detail,"spotId")!=920624||N(detail,"consumeType")!=1||N(detail,"actConsume")!=costs[phase-1]||U(At(detail,"flag"))!=flags[phase-1]||!phaseIds.Remove(phase))throw new IOException("Thirteenth-act map quest phase detail changed");matches++;
  }
  if(matches!=3||phaseIds.Count!=0)throw new IOException("Thirteenth-act map quest phase details missing");return true;
 }
 public sealed class EventMapTutorial {
  public ulong Root,Common,Dialog,Callback,BasePanel,Page;public int EventId,FlagId,Index,PageCount,ImageId;public Widget Button;
  public ulong ActionManager,Owner;public int MissionId;public string ImageAsset,ActionIds;
 }
 public bool EventMissionActionsSettled(ulong manager,int missionId){
  observed.Clear();classes.Clear();offsets.Clear();Object(manager,"MissionActionManager");Live(manager);
  var actions=List(P(manager,"eventMissionActionList"),128);
  foreach(ulong action in actions){Object(action,"EventMissionActionInfo");if(N(action,"missionId")!=missionId||N(action,"missionProgressType")!=5)throw new IOException("Mission action owner changed");}
  bool idle=actions.Length==0&&!Flag(manager,"isVoicePlaying")&&!Flag(manager,"isMasterMissionVoicePlaying")&&!Flag(manager,"isStopMissionNotify");
  VerifySnapshot();return idle;
 }
 bool EventMapPanelOwned(ulong panel,ulong owner){
  var seen=new HashSet<ulong>();
  for(int i=0;i<12&&panel!=0;i++){
   if(!seen.Add(panel))throw new IOException("Cyclic tutorial panel ancestry");
   var type=Object(panel);if(type.Name!="UIPanel"&&type.Name!="UIWidget")throw new IOException("Unsupported tutorial panel ancestry");Live(panel);
   if(panel==owner)return true;panel=P(panel,"mParent");
  }
  return false;
 }
 public EventMapTutorial ReadEventMapTutorial(int warId,int eventId,ulong commonUiClass,bool missionAction=false){
  var reward=ReadEventRewardPanel(warId);if(reward.EventId!=eventId)throw new IOException("Foreign map tutorial reward scene");
  ulong common=Singleton(commonUiClass),dialog=P(common,"tutorialBigDialog");Object(dialog,"TutorialBigDialog");Live(dialog);
  if(Flag(dialog,"IsFading"))throw new IOException("Event map tutorial is not ready");
  if(N(dialog,"baseState")==0){VerifySnapshot();return null;}
  if(N(dialog,"baseState")!=2)throw new IOException("Event map tutorial is not ready");
  if(!missionAction&&(!reward.Tutorial||N(dialog,"eventId")!=eventId||N(dialog,"flagId")!=-1||N(dialog,"eventFlagId")<=0||P(dialog,"closeCallbackFunc")==0))
   throw new IOException("Foreign event map tutorial");
  if(Flag(dialog,"IsFading")||!Flag(dialog,"IsInitialized")||!Flag(dialog,"isButtonEnable"))throw new IOException("Event map tutorial is not ready");
  var result=new EventMapTutorial{Root=reward.Root,Common=common,Dialog=dialog,Callback=P(dialog,"closeCallbackFunc"),EventId=eventId,
   FlagId=N(dialog,"eventFlagId"),Index=N(dialog,"CurrentIndex"),BasePanel=P(dialog,"basePanel")};
  Object(result.BasePanel,"UIPanel");Live(result.BasePanel);
  ulong panelArray=P(dialog,"basePanelList");Object(panelArray,"UIPanel[]");
  if(!Vector(panelArray,checked((int)U(panelArray+24)),32).Contains(result.BasePanel))throw new IOException("Foreign tutorial base panel");
  var pages=List(P(dialog,"ImagePageList"),32);result.PageCount=pages.Length;
  if(result.PageCount<1||result.Index<0||result.Index>=result.PageCount||pages.Distinct().Count()!=pages.Length)throw new IOException("Invalid map tutorial page");
  foreach(var page in pages){Object(page,"GameObject");Live(page);}result.Page=pages[result.Index];
  foreach(string field in new[]{"ImageRoot","NextButton","CloseButton"}){ulong obj=P(dialog,field);Object(obj,"GameObject");Live(obj);}
  if(missionAction){
   if(reward.Tutorial||N(dialog,"eventId")!=0||N(dialog,"flagId")!=-1||result.FlagId!=-1||result.PageCount!=1||result.Index!=0||!Flag(dialog,"loadByAsset"))throw new IOException("Unsupported mission action tutorial");
   ulong manager=P(reward.Root,"eventMissionListViewManager");Object(manager,"EventMissionItemListViewManager");Live(manager);
   result.MissionId=N(manager,"selectEventMissionId");ulong mission=P(manager,"missionToRecieve");Object(mission,"EventMissionEntity");
   if(P(manager,"eventRootComponent")!=reward.Root||N(manager,"currentEventId")!=eventId||N(mission,"id")!=result.MissionId)throw new IOException("Foreign mission tutorial source");
   var received=ReadEventMissionProgressOwned(eventId,result.MissionId);if(received.Status!=5)throw new IOException("Mission tutorial has no received mission");result.Owner=received.Owner;
   Object(result.Callback,"Action");result.ActionManager=P(result.Callback,"m_target");Object(result.ActionManager,"MissionActionManager");Live(result.ActionManager);
   if(!Flag(result.ActionManager,"isStopMissionNotify")||Flag(result.ActionManager,"isGoneTerminal"))throw new IOException("Mission tutorial action is not active");
   var actionIds=new HashSet<int>();
   foreach(ulong action in List(P(result.ActionManager,"eventMissionActionList"),128)){
    Object(action,"EventMissionActionInfo");if(N(action,"missionId")!=result.MissionId||N(action,"missionProgressType")!=5||!actionIds.Add(N(action,"id")))throw new IOException("Foreign mission tutorial action");
   }
   if(actionIds.Count==0)throw new IOException("Mission tutorial has no owned actions");result.ActionIds=string.Join(",",actionIds.OrderBy(x=>x));
   ulong assets=P(dialog,"assetsImageLoadList");Object(assets,"String[]");var names=Vector(assets,checked((int)U(assets+24)),2).Select(String).ToArray();
   if(names.Length!=2||names[0]!="Tutorial/"+names[1]||!System.Text.RegularExpressions.Regex.IsMatch(names[1],@"^tutorial_[1-9][0-9]*$"))throw new IOException("Unsupported mission tutorial asset");
   result.ImageAsset=names[0];result.ImageId=int.Parse(names[1].Substring(9));
  }else{
   ulong ids=P(dialog,"TutorialImageLoadList");Object(ids,"Int32[]");
   if(U(ids+24)!=(ulong)result.PageCount)throw new IOException("Map tutorial image count disagrees");
   result.ImageId=I(ids+32+(ulong)result.Index*4);if(result.ImageId<=0)throw new IOException("Invalid map tutorial image ID");
  }
  var pc=Class(panelClass);var widgets=new List<Widget>();
  foreach(ulong panel in List(U(pc.StaticFields+(ulong)Field(pc,"list")),256)){
   if(!EventMapPanelOwned(panel,result.BasePanel))continue;
   foreach(ulong address in List(P(panel,"widgets"))){var widget=ReadWidget(address,panel);if(widget!=null&&widget.CenterVisible)widgets.Add(widget);}
  }
  bool final=result.Index+1==result.PageCount;string caption=final?"btn_close01":"次へ";
  var buttons=widgets.Where(w=>w.Type==(final?"UISprite":"UILabel")&&w.Text==caption).ToArray();
  if(buttons.Length!=1)throw new IOException("Unsupported map tutorial page button");result.Button=buttons[0];
  if(!final){var backgrounds=widgets.Where(w=>w.Panel==result.Button.Panel&&w.Type=="UISprite"&&w.Text=="btn_bg_01"&&
   Math.Abs(w.X-result.Button.X)<=2&&Math.Abs(w.Y-result.Button.Y)<=2).ToArray();
  if(backgrounds.Length!=1||!backgrounds[0].FullyVisible||!result.Button.FullyVisible||!result.Button.GeometrySupportsInput||
   result.Button.X<=backgrounds[0].Left+2||result.Button.X>=backgrounds[0].Right-2||result.Button.Y<=backgrounds[0].Top+2||result.Button.Y>=backgrounds[0].Bottom-2)
   throw new IOException("Unsupported map tutorial button geometry");}
  // Its sprite extends 2.5px beyond the right edge. The lower interior
  // (y>=58) is visible below Android's top input strip and is checked again
  // by Invoke-FgoMemoryButton before sending.
  else if(!result.Button.GeometrySupportsInput||result.Button.X<1152||result.Button.X>1268||result.Button.Y>96||result.Button.Bottom<60||result.Button.Left<1152||result.Button.Right>1284)
   throw new IOException("Unsupported final map tutorial close geometry");
  var images=widgets.Where(w=>w.Type=="UITexture"&&w.FullyVisible&&w.Width==1024&&w.Height==576&&w.PanelDepth==result.Button.PanelDepth-1).ToArray();
  if(images.Length!=1||P(images[0].Panel,"mParent")!=P(result.Button.Panel,"mParent"))throw new IOException("Foreign map tutorial page image");
  VerifySnapshot();return result;
 }
 public sealed class EventMapSpot {
  public ulong Address,Info,Entity,StateManager,StateMachine,CurrentState,ClickRoot;
  public int SpotId,LayerId,TouchType,DisplayType,QuestCount;public string Name,State;
  public bool Next;public Widget Button;public List<EventQuest> Quests=new();
 }
 public sealed class EventMap {
  public ulong Root,ListRoot,Map,Camera,CameraObject,Fsm,MapInfo,MapEntity,FocusSpot;
  public int WarId,EventId,MapId,LayerId;public string State;
  public bool InputEnabled,ListInputEnabled;public float[] CameraRect;public Widget Viewport;
  public List<EventMapSpot> Spots=new();
 }
 int[] EventMapIntList(ulong list){
  Object(list,"List`1");int count=N(list,"_size");ulong array=P(list,"_items");Object(array,"Int32[]");
  if(count<0||count>2048||U(array+24)>4096||(ulong)count>U(array+24))throw new IOException("Event map integer list limit");
  var values=new int[count];for(int i=0;i<count;i++)values[i]=I(array+32+(ulong)i*4);
  if(values.Any(x=>x<=0)||values.Distinct().Count()!=count)throw new IOException("Invalid available map quest IDs");return values;
 }
 public static void ValidateEventMapAvailableQuests(List<EventQuest> quests,int[] available,int questCount){
  if(available.Any(x=>x<=0)||available.Distinct().Count()!=available.Length)throw new IOException("Invalid available map quest IDs");
  var foundAvailable=new HashSet<int>();
  foreach(var q in quests.Where(q=>q.TouchType==1&&q.DisplayType==1)){
   if(available.Contains(q.QuestId))foundAvailable.Add(q.QuestId);
   // A cleared single-phase repeat remains on the map, but its first-clear
   // badge disappears. It is selected only by the separate mission policy,
   // which also requires current user progress before another sortie.
   else if(q.Type!=5||q.AfterClear!=3||q.Phase!=1||q.PhaseCount!=1)
    throw new IOException("Map quest is not in the available ID list");
  }
  if(!foundAvailable.SetEquals(available)||available.Length!=questCount)throw new IOException("Map available quest count disagrees");
 }
 public static bool EventMapCameraSettled(float[] rect,float[] size,float scale,float[] center,bool moving){
  if(rect==null||rect.Length!=4||size==null||size.Length!=2||center==null||center.Length!=2||
   rect.Concat(size).Concat(center).Any(x=>!float.IsFinite(x))||size[0]!=1024||size[1]!=576||!float.IsFinite(scale)||scale<=0||scale>4||
   rect[2]<=0||rect[2]>4096.1||rect[3]<=0||rect[3]>2304.1)throw new IOException("Event map camera transform disagrees");
  // Targets can precede the rendered rectangle during owned camera motion.
  // Motion never authorizes projection or input; compare exactly after rest.
  if(moving)return false;
  if(Math.Abs(rect[2]-1024*scale)>0.1||Math.Abs(rect[3]-576*scale)>0.1||
   Math.Abs(rect[0]+rect[2]/2-center[0])>0.5||Math.Abs(rect[1]+rect[3]/2-center[1])>0.5)throw new IOException("Event map camera transform disagrees");
  return true;
 }
 public static double[] ProjectEventMap(float[] matrix,float[] panelMatrix,int width,int height,int pivot,float[] rect,double[] viewport){
  // Retain the existing transform checks; only the map camera projection differs.
  Project(matrix,panelMatrix,width,height,pivot);
  if(rect==null||rect.Length!=4||rect.Any(x=>!float.IsFinite(x))||rect[2]<=0||rect[3]<=0||
   viewport==null||viewport.Length!=4||viewport.Any(x=>!double.IsFinite(x))||viewport[2]<=viewport[0]||viewport[3]<=viewport[1]||
   Math.Abs(panelMatrix[12])>0.05||Math.Abs(panelMatrix[13])>0.05)throw new IOException("Unsupported event map projection");
  double cx=matrix[12]+(0.5-(pivot%3)*0.5)*width*matrix[0],cy=matrix[13]+(0.5-(1-pivot/3*0.5))*height*matrix[5];
  double sx=(viewport[2]-viewport[0])/rect[2],sy=(viewport[3]-viewport[1])/rect[3];
  double x=viewport[0]+(cx-rect[0])*sx,y=viewport[1]+(rect[1]+rect[3]-cy)*sy;
  double hw=width*matrix[0]*sx/2,hh=height*matrix[5]*sy/2;
  return new[]{x,y,x-hw,y-hh,x+hw,y+hh};
 }
 Widget ReadEventMapSpotWidget(ulong address,EventMap map){
  Object(address,"UISprite");Live(address);ulong panel=P(address,"panel");
  if(panel!=map.Viewport.Panel)throw new IOException("Foreign event map spot panel");
  if(!Flag(address,"mIsVisibleByAlpha")||!Flag(address,"mIsVisibleByPanel")||!Flag(address,"mIsInFront")||Float(At(address,"finalAlpha"))<0.98f)return null;
  if(N(panel,"mClipping")!=0)throw new IOException("Unsupported event map spot clipping");
  int width=N(address,"mWidth"),height=N(address,"mHeight");
  var bounds=ProjectEventMap(Floats(At(address,"mLocalToPanel"),16),Floats(At(panel,"worldToLocal"),16),width,height,N(address,"mPivot"),map.CameraRect,
   new[]{map.Viewport.Left,map.Viewport.Top,map.Viewport.Right,map.Viewport.Bottom});
  return new Widget{Address=address,Panel=panel,Type="UISprite",Text=String(P(address,"mSpriteName")),Width=width,Height=height,
   PanelDepth=N(panel,"mDepth"),Depth=N(address,"mDepth"),X=bounds[0],Y=bounds[1],Left=bounds[2],Top=bounds[3],Right=bounds[4],Bottom=bounds[5],
   CenterVisible=bounds[0]>=12&&bounds[0]<=1268&&bounds[1]>=58&&bounds[1]<=708,
   FullyVisible=bounds[2]>=map.Viewport.Left+2&&bounds[4]<=map.Viewport.Right-2&&bounds[3]>=map.Viewport.Top+2&&bounds[5]<=map.Viewport.Bottom-2};
 }
 public EventTerminal ReadEventMapNavigationTerminal(){
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();
  if(scene.SceneChanging)throw new IOException("Scene is changing");
  if(scene.Scene=="TerminalSceneComponent"&&scene.SceneState=="Idle"){
   ulong map=P(scene.SceneRoot,"mTerminalMap");
   if(map!=0){Object(map,"ScrTerminalMap");Live(map);if(P(map,"terminalScene")!=scene.SceneRoot)throw new IOException("Foreign map navigation scene");if(N(map,"currentWarId")>=8000)return ReadEventMapQuestList();}
  }
  return ReadEventTerminal();
 }
 public EventMap ReadEventMap(int expectedWarId)=>ReadEventMapCore(expectedWarId,false);
 // Event80639 marks its map as raid-capable even when displaying ordinary
 // quest spots. This separate entry accepts only that event's idle 2D map;
 // active movement, board games and raid controls remain unsupported.
 public EventMap ReadPointEventMap505()=>ReadEventMapCore(9208,true);
 static void ValidatePointEntryJoinContents(string title,string message,int servantId){
  const string expected="松永久秀は\n『ぐだぐだぷにぷにウォーズ！』の\nイベント期間限定で加入します。\n\nイベントで特定のクエストをクリアすることで\n正式加入となります。";
  if(servantId!=705500||title!="～仮加入状態のサーヴァントについて～"||message!=expected)throw new IOException("Unsupported point-entry temporary join contents");
 }
 void ValidatePointEntryGrantAction(ulong action,ulong list,ulong state){
  Object(action,"ServantRewardAction");Object(list,"ScrTerminalListTop");Object(state,"StateTouchWait");
  int servant=N(action,"mServantId"),kind=N(action,"mSvtType");bool supported=(servant==705500&&kind==1)||((servant==9809910||servant==9809900)&&kind==6);
  if(P(list,"questRewardServantAction")!=action||Flag(state,"isWaitCloseDialog")||!supported||N(action,"servantNum")!=1||!Flag(action,"mIsDoneLoad")||Flag(action,"mIsPlayReq")||Flag(action,"isPlayFinish")||Flag(action,"isSkip")||Flag(action,"mIsCommandCode"))throw new IOException("Unsupported point-map entry grant display");
  ulong callback=P(action,"mEndAct");Object(callback,"Action");ulong target=P(callback,"m_target");Object(target,"<>c__DisplayClass291_0");
  if(P(target,"<>4__this")!=list||P(target,"playEndAction")==0)throw new IOException("Point-map entry grant has a foreign completion callback");
 }
 public MapTemporaryJoinNotice ReadPointMapEntryJoin505(ulong owner,ulong scriptClass){
  var progress=ReadEventProgress(94164001);
  if(progress.Owner!=owner||owner==0||progress.Phase!=2||progress.ClearCount!=1||progress.ChallengeCount!=2||progress.Status!=0)throw new IOException("Point-map join notice has no completed first-main context");
  var scene=ReadSceneOwned();if(scene.SceneChanging||scene.Scene!="TerminalSceneComponent"||scene.SceneState!="Idle")throw new IOException("Point-map join notice scene is not ready");
  ulong root=scene.SceneRoot,list=P(root,"mTerminalList");Object(list,"ScrTerminalListTop");Live(list);
  if(P(list,"mTerminalScene")!=root||N(list,"originQuestId")!=0)throw new IOException("Point-map join notice terminal changed");
  ulong map=P(list,"mTerminalMap");Object(map,"ScrTerminalMap");Live(map);ulong maker=P(map,"targetFsm"),fsm=P(maker,"fsm");Object(maker,"PlayMakerFSM");Object(fsm,"Fsm");
  if(P(map,"terminalScene")!=root||P(fsm,"owner")!=maker||N(map,"currentWarId")!=-1||N(map,"currentMapId")!=-1||String(P(fsm,"activeStateName"))!="State Roring"){VerifySnapshot();return null;}
  ulong action=P(list,"questRewardServantAction");if(action==0){VerifySnapshot();return null;}Object(action,"ServantRewardAction");if(P(action,"m_CachedPtr")==0){VerifySnapshot();return null;}
  return ReadTemporaryJoinNoticeCore(new EventMap{Root=root,ListRoot=list,Map=map,State="State Roring"},0,0,0,705500,scriptClass,"ぐだぐだぷにぷにウォーズ！",true);
 }
 public sealed class PointMapEntryDetail {public MapAcquisitionDetail Detail;public MapClearReward Source;}
 public PointMapEntryDetail ReadPointMapEntryDetail505(ulong owner,ulong commonClass){
  var progress=ReadEventProgress(94164001);
  if(progress.Owner!=owner||owner==0||progress.Phase!=2||progress.ClearCount!=1||progress.ChallengeCount!=2||progress.Status!=0)throw new IOException("Point-map entry detail has no completed first-main context");
  var scene=ReadSceneOwned();if(scene.SceneChanging||scene.Scene!="TerminalSceneComponent"||scene.SceneState!="Idle")throw new IOException("Point-map entry detail scene is not ready");
  ulong root=scene.SceneRoot,list=P(root,"mTerminalList");Object(list,"ScrTerminalListTop");Live(list);
  if(P(list,"mTerminalScene")!=root||N(list,"originQuestId")!=0)throw new IOException("Point-map entry detail terminal changed");
  ulong map=P(list,"mTerminalMap");Object(map,"ScrTerminalMap");Live(map);ulong maker=P(map,"targetFsm"),fsm=P(maker,"fsm");Object(maker,"PlayMakerFSM");Object(fsm,"Fsm");
  if(P(map,"terminalScene")!=root||P(fsm,"owner")!=maker||N(map,"currentWarId")!=-1||N(map,"currentMapId")!=-1||String(P(fsm,"activeStateName"))!="State Roring"){VerifySnapshot();return null;}
  ulong action=P(list,"questRewardServantAction");if(action==0){VerifySnapshot();return null;}Object(action,"ServantRewardAction");if(P(action,"m_CachedPtr")==0){VerifySnapshot();return null;}
  var detail=ReadAcquisitionDetailCore(new EventMap{Root=root,ListRoot=list,Map=map,State="State Roring"},0,0,0,705500,commonClass,94164001);
  if(detail==null){VerifySnapshot();return null;}
  ulong manager,machine,state=MapClearRewardState(action,"ServantRewardAction",out manager,out machine);ulong callback=P(action,"mEndAct"),target=P(callback,"m_target");
  var source=new MapClearReward{Root=root,ListRoot=list,Map=map,Fsm=fsm,Action=action,Manager=manager,Machine=machine,State=state,Callback=callback,CallbackTarget=target,ServantId=705500,Kind="point-entry-detail"};
  VerifySnapshot();return new PointMapEntryDetail{Detail=detail,Source=source};
 }
 public bool ReadPointMapEntryDetailClosed505(ulong commonClass,ulong dialog,ulong root,ulong list,ulong map,ulong action,ulong manager,ulong machine,ulong state,ulong callback,ulong target){
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();
  if(scene.SceneChanging){VerifySnapshot();return false;}
  if(scene.Scene!="TerminalSceneComponent"||scene.SceneRoot!=root||P(root,"mTerminalList")!=list||P(list,"mTerminalScene")!=root||P(list,"mTerminalMap")!=map||P(map,"terminalScene")!=root)throw new IOException("Entry detail return owner changed");
  Object(action,"ServantRewardAction");if(P(action,"m_CachedPtr")!=0){VerifySnapshot();return false;}
  if(N(action,"mServantId")!=705500||N(action,"mSvtType")!=1||N(action,"servantNum")!=1||Flag(action,"mIsCommandCode"))throw new IOException("Retired entry detail identity changed");
  ulong currentManager,currentMachine,endState=MapClearRewardState(action,"ServantRewardAction",out currentManager,out currentMachine,true);
  if(currentManager!=manager||currentMachine!=machine||endState==state||N(manager,"m_state")!=7||Object(endState).Name!="StateEnd")throw new IOException("Retired entry detail has no saved end state");
  if(P(action,"mEndAct")!=callback||P(callback,"m_target")!=target||P(target,"<>4__this")!=list)throw new IOException("Retired entry detail callback changed");
  Object(callback,"Action");Object(target,"<>c__DisplayClass291_0");
  ulong touch=P(action,"mScreenTouchInfo"),parent=P(action,"mTouchParent");Object(touch,"ScreenTouchInformationComponent");Object(parent,"GameObject");ulong overlay=P(touch,"overSp");Object(overlay,"UISprite");
  if(new[]{touch,parent,overlay}.Any(a=>P(a,"m_CachedPtr")!=0)){VerifySnapshot();return false;}
  ulong common=Singleton(commonClass),current=P(common,"servantStatusDialog");
  if(current!=0&&current!=dialog)throw new IOException("Point-entry detail was replaced after return");
  bool closed=current==0||P(dialog,"m_CachedPtr")==0;VerifySnapshot();return closed;
 }
 public bool ReadPointMapEntryJoinClosed505(ulong root,ulong list,ulong map,ulong action,ulong script,ulong dialog){
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();
  if(scene.SceneChanging){VerifySnapshot();return false;}
  if(scene.Scene!="TerminalSceneComponent"||scene.SceneRoot!=root||P(root,"mTerminalList")!=list||P(list,"mTerminalScene")!=root||P(list,"mTerminalMap")!=map||P(map,"terminalScene")!=root)throw new IOException("Point-entry join return owner changed");
  Object(action,"ServantRewardAction");Object(script,"ScriptManager");Object(dialog,"ScriptNotificationDialog");
  if(N(action,"mServantId")!=705500||N(action,"mSvtType")!=1||N(action,"servantNum")!=1)throw new IOException("Point-entry join reward changed after close");
  ulong current=P(script,"notificationDialog");if(current!=0&&current!=dialog)throw new IOException("Point-entry join notification was replaced");
  bool closed=N(dialog,"baseState")==0;
  if(closed){ulong label=P(dialog,"closeLabel");if(label!=0&&P(label,"m_CachedPtr")!=0&&ReadWidget(label,P(label,"panel"))!=null)closed=false;}
  VerifySnapshot();return closed;
 }
 // A deferred acquisition can keep the terminal's event map uninitialized.
 // This is an already-issued grant display, not a quest-start or claim API.
 public MapClearReward ReadPointMapEntryGrant505(ulong owner,ulong commonClass){
  var progress=ReadEventProgress(94164001);
  if(progress.Owner!=owner||owner==0||progress.Phase!=2||progress.ClearCount!=1||progress.ChallengeCount!=2||progress.Status!=0)throw new IOException("Point-map entry grant has no completed first-main context");
  var scene=ReadSceneOwned();if(scene.SceneChanging||scene.Scene!="TerminalSceneComponent"||scene.SceneState!="Idle")throw new IOException("Point-map entry grant scene is not ready");
  ulong root=scene.SceneRoot,list=P(root,"mTerminalList");Object(list,"ScrTerminalListTop");Live(list);
  if(P(list,"mTerminalScene")!=root||N(list,"originQuestId")!=0)throw new IOException("Point-map entry grant terminal changed");
  ulong map=P(list,"mTerminalMap");Object(map,"ScrTerminalMap");Live(map);
  ulong maker=P(map,"targetFsm"),fsm=P(maker,"fsm");Object(maker,"PlayMakerFSM");Object(fsm,"Fsm");
  if(P(map,"terminalScene")!=root||P(fsm,"owner")!=maker||N(map,"currentWarId")!=-1||N(map,"currentMapId")!=-1||String(P(fsm,"activeStateName"))!="State Roring"){VerifySnapshot();return null;}
  ulong action=P(list,"questRewardServantAction"),manager,machine;if(action==0){VerifySnapshot();return null;}
  Object(action,"ServantRewardAction");if(P(action,"m_CachedPtr")==0){VerifySnapshot();return null;}
  ulong state=MapClearRewardState(action,"ServantRewardAction",out manager,out machine);
  if(Object(state).Name!="StateTouchWait"||N(manager,"m_state")!=3){VerifySnapshot();return null;}
  ValidatePointEntryGrantAction(action,list,state);
  ulong callback=P(action,"mEndAct");Object(callback,"Action");ulong target=P(callback,"m_target");Object(target,"<>c__DisplayClass291_0");
  if(P(target,"<>4__this")!=list||P(target,"playEndAction")==0)throw new IOException("Point-map entry grant has a foreign completion callback");
  ulong common=Singleton(commonClass);
  foreach(string field in new[]{"servantStatusDialog","servantStatusDialogFront","servantEquipStatusDialog","servantCoinConfirmDialog"})if(P(common,field)!=0)throw new IOException("Another dialog occupies the entry grant frame");
  ulong tutorial=P(common,"tutorialBigDialog");if(tutorial!=0&&Flag(tutorial,"isButtonEnable"))throw new IOException("A tutorial occupies the entry grant frame");
  ulong parent=P(action,"mTouchParent"),touch=P(action,"mScreenTouchInfo");Object(parent,"GameObject");Live(parent);Object(touch,"ScreenTouchInformationComponent");Live(touch);
  ulong overlay=P(touch,"overSp");Object(overlay,"UISprite");Live(overlay);
  if(String(P(overlay,"mSpriteName"))!="img_txt_touchscreen"||Flag(touch,"isOnClick"))throw new IOException("Entry grant touch is not awaiting input");
  ulong panel=P(overlay,"panel");Object(panel,"UIPanel");Live(panel);if(N(panel,"mClipping")!=0)throw new IOException("Entry grant touch is clipped");
  var camera=Floats(At(panel,"worldToLocal"),16);int width=N(overlay,"mWidth"),height=N(overlay,"mHeight"),pivot=N(overlay,"mPivot");
  var structural=observed;float[] first,second;try{observed=new();first=Floats(At(overlay,"mLocalToPanel"),16);observed=new();second=Floats(At(overlay,"mLocalToPanel"),16);}finally{observed=structural;}
  var b=ProjectEventMapRewardTouch(first,second,camera,width,height,pivot);
  var point=new Widget{Address=overlay,Panel=panel,PanelDepth=N(panel,"mDepth"),Type="OwnedEntryGrantTouch",Text="img_txt_touchscreen",X=b[0],Y=b[1],Left=b[2],Top=b[3],Right=b[4],Bottom=b[5],CenterVisible=true,FullyVisible=b[2]>=0&&b[3]>=0&&b[4]<=1280&&b[5]<=720};
  VerifySnapshot();return new MapClearReward{Kind="point-entry-grant",Root=root,ListRoot=list,Map=map,Fsm=fsm,ServantId=N(action,"mServantId"),Action=action,Manager=manager,Machine=machine,State=state,Callback=callback,CallbackTarget=target,Touch=touch,Overlay=overlay,TouchParent=parent,TouchPoint=point,Panel=panel};
 }
 public string ReadPointMapEntryGrantAdvanced505(ulong root,ulong list,ulong map,ulong action,ulong manager,ulong machine,ulong oldState,ulong callback,ulong target){
  return ReadPointMapEntryGrantAdvanced505(root,list,map,action,manager,machine,oldState,callback,target,705500);
 }
 public string ReadPointMapEntryGrantAdvanced505(ulong root,ulong list,ulong map,ulong action,ulong manager,ulong machine,ulong oldState,ulong callback,ulong target,int servantId){
  bool type6=servantId==9809910||servantId==9809900;
  if(servantId!=705500&&!type6)throw new IOException("Unsupported entry grant identity");
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();
  if(scene.SceneChanging){VerifySnapshot();return null;}
  bool rewardDestination=type6&&scene.Scene=="EventRewardRootComponent";
  if((!rewardDestination&&(scene.Scene!="TerminalSceneComponent"||scene.SceneRoot!=root))||P(root,"mTerminalList")!=list||P(list,"mTerminalScene")!=root||P(list,"mTerminalMap")!=map||P(map,"terminalScene")!=root)throw new IOException("Entry grant return owner changed");
  ulong slot=P(list,"questRewardServantAction");
  Object(action,"ServantRewardAction");
  if(N(action,"mServantId")!=servantId||N(action,"mSvtType")!=(servantId==705500?1:6)||N(action,"servantNum")!=1||Flag(action,"mIsCommandCode"))throw new IOException("Entry grant identity changed after touch");
  ulong currentManager,currentMachine,state=MapClearRewardState(action,"ServantRewardAction",out currentManager,out currentMachine,P(action,"m_CachedPtr")==0);
  if(currentManager!=manager||currentMachine!=machine)throw new IOException("Entry grant state machine changed after touch");
  string name=Object(state).Name;int index=N(manager,"m_state");
  ulong end=P(action,"mEndAct");if(end!=0&&(end!=callback||P(end,"m_target")!=target||P(target,"<>4__this")!=list))throw new IOException("Entry grant callback changed after touch");
  // The exact type6 entry display resets to None before destroying itself.
  // Require retirement of its entire surface and the owned, ready event map.
  if(type6&&index==0&&name=="StateNone"){
   if(slot!=action||end!=callback)throw new IOException("Entry type6 grant has no saved retired source");
   if(P(action,"m_CachedPtr")!=0){VerifySnapshot();return null;}
   Object(callback,"Action");Object(target,"<>c__DisplayClass291_0");
   ulong touch=P(action,"mScreenTouchInfo"),parent=P(action,"mTouchParent");Object(touch,"ScreenTouchInformationComponent");Object(parent,"GameObject");ulong overlay=P(touch,"overSp");Object(overlay,"UISprite");
   if(new[]{touch,parent,overlay}.Any(a=>P(a,"m_CachedPtr")!=0)){VerifySnapshot();return null;}
   if(rewardDestination){
    VerifySnapshot();var reward=ReadEventRewardPanel(9208);
    if(reward.Root!=scene.SceneRoot||reward.EventId!=80639)throw new IOException("Entry type6 grant returned to a foreign reward panel");
    VerifySnapshot();return "owned-entry-type6-retired-None-and-owned-reward";
   }
   int currentWar=N(map,"currentWarId"),currentMap=N(map,"currentMapId");
   if(currentWar==-1&&currentMap==-1){VerifySnapshot();return servantId==9809900?"owned-raid-finale-grant-retired-at-terminal":null;}
   if(currentWar!=9208||(currentMap!=9208&&!(servantId==9809900&&currentMap==9209)))throw new IOException("Entry type6 grant returned to a foreign map");
   VerifySnapshot();var destination=ReadPointEventMap505();
   if(destination.Root!=root||destination.ListRoot!=list||destination.Map!=map)throw new IOException("Entry type6 grant returned to another map");
   if(!destination.InputEnabled&&!destination.ListInputEnabled){VerifySnapshot();return null;}
   VerifySnapshot();return "owned-entry-type6-retired-None-and-ready-map";
  }
  if(rewardDestination)throw new IOException("Entry reward panel appeared before grant completion");
  if(slot!=0&&slot!=action){
   if(P(action,"m_CachedPtr")!=0||index!=7||name!="StateEnd"||end!=callback)throw new IOException("Entry grant source was replaced before completion");
   ulong touch=P(action,"mScreenTouchInfo"),parent=P(action,"mTouchParent");Object(touch,"ScreenTouchInformationComponent");Object(parent,"GameObject");ulong overlay=P(touch,"overSp");Object(overlay,"UISprite");
   if(new[]{touch,parent,overlay}.Any(a=>P(a,"m_CachedPtr")!=0))throw new IOException("Replaced entry grant touch is still active");
  }
  if(state==oldState){VerifySnapshot();return null;}
  if((index==4&&name=="StateTalk")||(index==5&&name=="StateDetail")||(index==7&&name=="StateEnd")){VerifySnapshot();return "owned-entry-grant-advanced-"+name;}
  throw new IOException("Entry grant advanced to an unsupported state");
 }
 void ValidatePointEventMapIdle(ulong map,EventMap snapshot){
  if(snapshot.WarId!=9208||snapshot.EventId!=80639||(snapshot.MapId!=9208&&snapshot.MapId!=9209)||
   !Flag(map,"isRaidMap")||P(map,"<EventBoardGameObj>k__BackingField")!=0)throw new IOException("Unsupported point-event map profile");
  ulong spotMove=P(map,"eventSpotMoveManager"),gimmickMove=P(map,"eventMapGimmickMoveManager");
  Object(spotMove,"EventSpotMoveManager");Object(gimmickMove,"EventMapGimmickMoveManager");
  if(List(P(spotMove,"eventSpotMoveDataList"),256).Length!=0||List(P(gimmickMove,"eventMapGimmickMoveDataList"),256).Length!=0)
   throw new IOException("Point-event map movement is active; no spot input allowed");
 }
 internal static bool PointSecondMapFreeSpotMatches(EventQuest q,int mapId,int original,int actual){
  if(mapId!=9209||q.WarId!=9208||q.Type!=5||q.AfterClear!=3||q.ConsumeType!=1||q.Cost!=40||q.Flags!=549755813888UL||q.PhaseCount!=1||q.Phase<0||q.Phase>1||q.TouchType!=1||q.DisplayType!=1)return false;
  int oldSpot,newSpot;string name;
  switch(q.QuestId){
   case 94164100:oldSpot=920700;newSpot=920717;name="だるまを買いにいこう";break;
   case 94164103:oldSpot=920700;newSpot=920717;name="癒やしの温泉女神様";break;
   case 94164101:oldSpot=920701;newSpot=920718;name="こんにゃくとネギ";break;
   case 94164102:oldSpot=920701;newSpot=920718;name="槍をスキーに連れていけ";break;
   case 94164104:oldSpot=920701;newSpot=920718;name="青城の白いドラゴン";break;
   case 94164105:oldSpot=920702;newSpot=920719;name="運動会の組分け会議";break;
   default:return false;
  }
  return original==oldSpot&&actual==newSpot&&q.Name=="【GUNMA巡り】"+name;
 }
 bool PointEventPhaseSpotMatches(ulong info,ulong quest,ulong spot,ulong war,int spotId,int warId,int eventId){
  int id=N(quest,"id"),count=N(info,"phaseCount");
  if(warId!=9208||eventId!=80639||count<1||count>16)return false;
  // Build505's detail master has typed List storage and no _lookup field.
  // Read the bounded live source, including every phase of this exact quest.
  var details=Entities(Master("mstQuestPhaseDetail","QuestPhaseDetailMaster"),10000).Where(d=>N(d,"questId")==id).OrderBy(d=>N(d,"phase")).ToArray();
  return ValidatePointEventPhaseSpotSource(info,quest,spot,war,spotId,warId,eventId,details);
 }
 bool ValidatePointEventPhaseSpotSource(ulong info,ulong quest,ulong spot,ulong war,int spotId,int warId,int eventId,ulong[] details){
  Object(info,"QuestInfo");Object(quest,"QuestEntity");Object(spot,"SpotInfo");Object(war,"WarInfo");
  int id=N(quest,"id"),completed=N(info,"questPhase"),count=N(info,"phaseCount");ulong questFlags=U(At(quest,"flag"));bool storyOnly=questFlags==2&&N(quest,"actConsume")==0;
  if(warId!=9208||eventId!=80639||N(info,"questId")!=id||id<=0||completed<0||completed>=count||count<1||count>16||details.Length!=count||
   N(quest,"type")!=1||N(quest,"afterClear")!=1||N(quest,"consumeType")!=1||N(quest,"actConsume")<0||N(quest,"actConsume")>5||
   ((questFlags&~562949953421312UL)!=0&&!storyOnly))return false;
  if(P(info,"<SpotInfo>k__BackingField")!=spot||P(info,"<WarInfo>k__BackingField")!=war||N(spot,"spotId")!=spotId||N(war,"warId")!=warId||!List(P(spot,"questInfoList"),256).Contains(info))throw new IOException("Point-event phase lost its current spot/war owner");
  var phases=List(P(info,"phaseInfoList"),16);var ids=new HashSet<int>();
  foreach(ulong p in phases){Object(p,"PhaseInfo");int phase=N(p,"phase");if(N(p,"questId")!=id||phase<1||phase>count||!ids.Add(phase))throw new IOException("Point-event phase list changed");}
  if(phases.Length!=count)throw new IOException("Point-event phase list is incomplete");
  // Seventh-main's already completed first battle carries an additional
  // phase flag. Recognize only this observed historical phase, never an
  // unplayed battle or a general additional-flag mask.
  bool completedSeventh=id==94164007&&completed==1&&count==2&&questFlags==562949953421312UL&&N(quest,"actConsume")==5&&N(quest,"spotId")==920703&&spotId==920704&&String(P(quest,"name"))=="第７話 禁門チキンレース"&&
   N(details[0],"actConsume")==5&&U(At(details[0],"flag"))==18577348462903296UL&&N(details[0],"spotId")==920703&&N(details[1],"actConsume")==0&&U(At(details[1],"flag"))==2&&N(details[1],"spotId")==920704;
  for(int p=1;p<=count;p++){
   ulong detail=details[p-1];Object(detail,"QuestPhaseDetailEntity");
   if(N(detail,"questId")!=id||N(detail,"phase")!=p||N(detail,"consumeType")!=1||N(detail,"actConsume")<0||N(detail,"actConsume")>5||
    ((U(At(detail,"flag"))&~(562949953421312UL|2UL))!=0&&!(completedSeventh&&p==1))||N(detail,"spotId")<=0)throw new IOException("Point-event phase detail changed");
   if(storyOnly&&(N(detail,"actConsume")!=0||U(At(detail,"flag"))!=2))throw new IOException("Point-event story-only phase profile changed");
  }
  return N(details[0],"spotId")==N(quest,"spotId")&&N(details[completed],"spotId")==spotId;
 }
 internal static bool PointCompletedRaidFocusMatches(EventMap map,EventMapSpot spot){
  if(map.WarId!=9208||map.EventId!=80639||map.MapId!=9209||spot.SpotId!=920715||spot.LayerId!=map.LayerId||
   spot.State!="StateMapMain"||spot.TouchType!=0||spot.DisplayType!=0||spot.Button!=null)return false;
  var main=spot.Quests.Where(q=>q.Type==1).ToArray();
  return main.Length==1&&main[0].QuestId==94164604&&main[0].WarId==9208&&main[0].Name=="青水キメラの群れ ぷに滅戦"&&
   main[0].Phase==1&&main[0].PhaseCount==1&&main[0].TouchType==0&&main[0].DisplayType==0&&
   main[0].AfterClear==1&&main[0].Flags==562949953421312UL;
 }
 EventMap ReadEventMapCore(int expectedWarId,bool pointEvent){
  // Read only this map's owned board. A closed board can retain recycled
  // unlock widgets; the map reader returns its header before touching rows.
  EventTerminal terminal=ReadEventMapQuestList();var t=terminal.Terminal;
  if(expectedWarId<8000||terminal.WarId!=expectedWarId||terminal.EventId<=0)throw new IOException("Event map belongs to another event");
  ulong map=P(t.ListRoot,"mTerminalMap");Object(map,"ScrTerminalMap");Live(map);
  if(P(map,"terminalScene")!=t.Root||N(map,"currentWarId")!=expectedWarId)throw new IOException("Foreign event map scene");
  var result=new EventMap{Root=t.Root,ListRoot=t.ListRoot,Map=map,WarId=terminal.WarId,EventId=terminal.EventId,MapId=N(map,"currentMapId"),LayerId=N(map,"currentMapLayerId"),ListInputEnabled=t.InputEnabled};
  ulong maker=P(map,"targetFsm");Object(maker,"PlayMakerFSM");Live(maker);result.Fsm=P(maker,"fsm");Object(result.Fsm,"Fsm");
  if(P(result.Fsm,"owner")!=maker)throw new IOException("Foreign event map FSM");result.State=String(P(result.Fsm,"activeStateName"));
  // During map reload/animation the war's mapInfoList can legitimately be
  // empty. Validate only the owned header until spot input is enabled.
  if(result.State!="Map Touch Enable"||t.SceneState!="Idle"||t.InputEnabled){VerifySnapshot();return result;}
  result.MapInfo=P(map,"mMapInfo");Object(result.MapInfo,"MapInfo");result.MapEntity=P(map,"mMapEnt");Object(result.MapEntity,"MapEntity");
  ulong war=P(map,"mWarInfo");Object(war,"WarInfo");ulong warEntity=P(map,"mWarEnt");Object(warEntity,"WarEntity");
  if(N(war,"warId")!=result.WarId||P(war,"mine")!=warEntity||N(warEntity,"id")!=result.WarId||N(warEntity,"eventId")!=result.EventId||
   N(result.MapInfo,"warId")!=result.WarId||N(result.MapInfo,"mapId")!=result.MapId||N(result.MapEntity,"id")!=result.MapId||N(result.MapEntity,"warId")!=result.WarId||
   !List(P(war,"mapInfoList"),256).Contains(result.MapInfo))throw new IOException("Event map data ownership disagrees");
  Object(P(map,"<eventMapManagerInterface>k__BackingField"),"EventMapManagerIdle");
  if(pointEvent)ValidatePointEventMapIdle(map,result);
  else if(Flag(map,"isRaidMap")||P(map,"<EventBoardGameObj>k__BackingField")!=0||P(map,"eventSpotMoveManager")!=0||P(map,"eventMapGimmickMoveManager")!=0)
   throw new IOException("Special event map mechanics are not supported by ordinary map navigation");
  result.Camera=P(map,"mapCamera");Object(result.Camera,"MapCamera");Live(result.Camera);
  ulong scroll=P(result.Camera,"mScrl"),zoom=P(result.Camera,"mZoom");Object(scroll,"MapScroll");Object(zoom,"MapZoom");
  result.CameraObject=P(result.Camera,"mCamera");Object(result.CameraObject,"Camera");Live(result.CameraObject);
  // MapTouchDetector is a managed controller, not a Unity Object. Bind it
  // through both camera controllers rather than requiring a native pointer.
  ulong detector=P(result.Camera,"touchDetector");Object(detector,"MapTouchDetector");
  if(P(scroll,"mMapCamera")!=result.Camera||P(zoom,"mMapCamera")!=result.Camera||P(scroll,"mCamera")!=result.CameraObject||P(zoom,"mCamera")!=result.CameraObject||
   P(scroll,"touchDetector")!=detector||P(zoom,"touchDetector")!=detector)throw new IOException("Foreign event map camera controller");
  result.CameraRect=Floats(At(result.Camera,"mCameraRect"),4);var size=Floats(At(result.Camera,"<windowSize>k__BackingField"),2);var center=Floats(At(scroll,"mTgt"),2);
  float scale=Float(At(zoom,"mTgt"));
  float zoomSpeed=Float(At(zoom,"mSpd")),autoDuration=Float(At(scroll,"mAutoMvDuration"));var scrollSpeed=Floats(At(scroll,"mSpd"),2);var inertia=Floats(At(scroll,"mInertiaSpd"),2);
  if(!float.IsFinite(zoomSpeed)||!float.IsFinite(autoDuration))throw new IOException("Event map camera transform disagrees");
  bool cameraMoving=Flag(zoom,"mIsAutoZoom")||Math.Abs(zoomSpeed)>=0.001||scrollSpeed.Any(x=>Math.Abs(x)>=0.001)||inertia.Any(x=>Math.Abs(x)>=0.001)||Math.Abs(autoDuration)>=0.001;
  if(!EventMapCameraSettled(result.CameraRect,size,scale,center,cameraMoving)){VerifySnapshot();return result;}
  ulong background=P(result.Camera,"mMapBg");Object(background,"UITexture");Live(background);
  var backgroundWidget=ReadWidget(background,P(background,"panel"));
  if(backgroundWidget==null||!backgroundWidget.GeometrySupportsInput||backgroundWidget.Width!=N(result.MapEntity,"mapImageW")||backgroundWidget.Height!=N(result.MapEntity,"mapImageH")||
   backgroundWidget.Width!=N(map,"<currentMapImageW>k__BackingField")||backgroundWidget.Height!=N(map,"<currentMapImageH>k__BackingField"))throw new IOException("Unsupported event map viewport");
  // The background covers the entire world map, larger than the camera's
  // visible slice. Its panel binds the viewport, not its projected bounds.
  // The 1024x576 logical window is the registered 1280x720 game viewport.
  result.Viewport=new Widget{Address=background,Panel=backgroundWidget.Panel,PanelDepth=backgroundWidget.PanelDepth,Type="MapCameraViewport",Width=1024,Height=576,
   X=640,Y=360,Left=0,Top=0,Right=1280,Bottom=720,CenterVisible=true,FullyVisible=true};
  result.FocusSpot=P(map,"mFocusSpot");
  result.InputEnabled=result.State=="Map Touch Enable"&&t.SceneState=="Idle"&&!t.InputEnabled&&Flag(result.Camera,"mIsInitDone")&&Flag(result.Camera,"<IsTouchEnable>k__BackingField")&&
   !Flag(map,"beginTouch")&&!Flag(map,"touchGesture")&&!Flag(map,"isFadingSpotmask")&&N(map,"webViewLoadingBlockRefCount")==0&&
   !cameraMoving;
  var infoList=List(P(result.MapInfo,"spotInfoList"),2048);var seen=new HashSet<int>();
  foreach(ulong address in List(P(map,"spotList"),2048)){
   Object(address,"SrcSpotBasePrefab");Live(address);ulong info=P(address,"mMapCtrl_SpotInfo");Object(info,"SpotInfo");ulong entity=P(info,"mine");Object(entity,"SpotEntity");
   var spot=new EventMapSpot{Address=address,Info=info,Entity=entity,SpotId=N(address,"miSpotID"),LayerId=N(address,"currentLayerId"),Name=String(P(address,"mSpotNameStr")),
    TouchType=N(info,"touchType"),DisplayType=N(info,"dispType"),QuestCount=N(info,"questCount"),Next=Flag(info,"<IsNext>k__BackingField")};
   if(!seen.Add(spot.SpotId)||!infoList.Contains(info)||N(info,"spotId")!=spot.SpotId||N(entity,"id")!=spot.SpotId||N(entity,"warId")!=result.WarId||N(entity,"mapId")!=result.MapId||
    String(P(entity,"name"))!=spot.Name||N(address,"miQuestCount")!=spot.QuestCount||String(P(address,"msSmfNameForBtnClick"))!="smfSpotBtn_Click")throw new IOException("Event map spot ownership disagrees");
   spot.ClickRoot=P(address,"mcRootGobjP");Object(spot.ClickRoot,"GameObject");Live(spot.ClickRoot);
   spot.StateManager=P(address,"mFSM");Object(spot.StateManager,"CStateManager`1");spot.StateMachine=P(spot.StateManager,"m_fsm");Object(spot.StateMachine,"CFSM`1");
   if(P(spot.StateMachine,"that")!=address)throw new IOException("Foreign event map spot FSM");
   spot.CurrentState=P(spot.StateMachine,"m_current");int stateIndex=N(spot.StateManager,"m_state");ulong states=P(spot.StateManager,"m_state_table");
   var stateTable=Vector(states,checked((int)U(states+24)),32);
   if(stateIndex<0||stateIndex>=stateTable.Length||stateTable[stateIndex]!=spot.CurrentState)throw new IOException("Event map spot state changed");
   spot.State=spot.CurrentState==0?null:Object(spot.CurrentState).Name;
   int[] available=EventMapIntList(P(info,"availableQuestIdList"));var questIds=new HashSet<int>();
   foreach(ulong qInfo in List(P(info,"questInfoList"),256)){
    Object(qInfo,"QuestInfo");ulong qEntity=P(qInfo,"questEnt");Object(qEntity,"QuestEntity");
    var q=new EventQuest{QuestId=N(qInfo,"questId"),WarId=N(qInfo,"warId"),Name=String(P(qEntity,"name")),Phase=N(qInfo,"questPhase"),PhaseCount=N(qInfo,"phaseCount"),
     Type=N(qEntity,"type"),AfterClear=N(qEntity,"afterClear"),TouchType=N(qInfo,"touchType"),DisplayType=N(qInfo,"dispType"),Chapter=N(qEntity,"chapterId"),Priority=N(qEntity,"priority"),
     ConsumeType=N(qEntity,"consumeType"),Cost=N(qEntity,"actConsume"),Flags=U(At(qEntity,"flag")),Row=new QuestRow{Info=qInfo,Entity=qEntity}};
    q.Row.QuestId=q.QuestId;q.Row.WarId=q.WarId;q.Row.Name=q.Name;
    if(q.QuestId<=0||!questIds.Add(q.QuestId)||q.QuestId!=N(qEntity,"id")||q.WarId!=result.WarId||
     (((q.TouchType==1&&q.DisplayType==1)||(q.TouchType==0&&q.DisplayType==2))&&!EventMapQuestSpotMatches(qInfo,qEntity,info,war,spot.SpotId,result.WarId,result.EventId)&&
      !(pointEvent&&PointEventPhaseSpotMatches(qInfo,qEntity,info,war,spot.SpotId,result.WarId,result.EventId))&&
      !(pointEvent&&result.EventId==80639&&P(qInfo,"<SpotInfo>k__BackingField")==info&&P(qInfo,"<WarInfo>k__BackingField")==war&&PointSecondMapFreeSpotMatches(q,result.MapId,N(qEntity,"spotId"),spot.SpotId)))||q.Phase<0||q.PhaseCount<1||q.PhaseCount>100||q.Phase>q.PhaseCount||q.Cost<0)
     throw new IOException($"Foreign or invalid event map quest: quest={q.QuestId}, war={q.WarId}, spot={spot.SpotId}/{N(qEntity,"spotId")}, phase={q.Phase}/{q.PhaseCount}, cost={q.Cost}");
    spot.Quests.Add(q);
   }
   ValidateEventMapAvailableQuests(spot.Quests,available,spot.QuestCount);
   if(spot.TouchType==1&&spot.DisplayType==1&&spot.LayerId==result.LayerId&&spot.State=="StateMapMain"){
    if(Flag(address,"<IsMapModel>k__BackingField")||P(address,"<MapModelCamera>k__BackingField")!=0)throw new IOException("3D event map spots are not supported by 2D map navigation");
    spot.Button=ReadEventMapSpotWidget(P(address,"mcSpotSprite"),result);
   }
   result.Spots.Add(spot);
  }
  if(result.FocusSpot!=0){
   // The selected spot remains cached after returning from event rewards.
   // It is not by itself an active camera move; bind it to this map's idle spot.
   var focused=result.Spots.SingleOrDefault(s=>s.Address==result.FocusSpot);
   if(focused==null)throw new IOException("Foreign focused event map spot");
   bool currentFocus=focused.State=="StateMapMain"&&focused.LayerId==result.LayerId&&focused.TouchType==1&&focused.DisplayType==1;
   // The completed finale spot remains cached while the game unveils the next main.
   result.InputEnabled &= currentFocus||(pointEvent&&PointCompletedRaidFocusMatches(result,focused));
  }
  VerifySnapshot();return result;
 }
}


