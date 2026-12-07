using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
public sealed partial class FgoFlowReader {
 public sealed class MissionServantReward {
  public ulong Root,Manager,Mission,Action,Fsm,Machine,State,Callback,Closure,Continuation,ContinuationOwner,GiftArray,Gift,Grant,GrantId,Owner,Touch,Overlay,Panel,TouchParent;
  public int EventId,MissionId,ServantId;public Widget Point;
 }
 public MissionServantReward ReadEventMissionServantReward(int warId,int eventId,int missionId,ulong commonClass){
  var progress=ReadEventMissionProgress(eventId,missionId);var reward=ReadEventRewardPanel(warId);var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.SceneRoot!=reward.Root||reward.EventId!=eventId||!Flag(reward.Root,"isMission")||progress.Status!=5)throw new IOException("Mission effect has no received owner");
  if(scene.SceneState!="ShowEffect"){VerifySnapshot();return null;}
  if(warId!=9206||eventId!=80632||missionId!=80632091)throw new IOException("Unsupported mission servant reward profile");
  ulong manager=P(reward.Root,"eventMissionListViewManager");Object(manager,"EventMissionItemListViewManager");Live(manager);ulong mission=P(manager,"missionToRecieve");Object(mission,"EventMissionEntity");
  if(P(manager,"eventRootComponent")!=reward.Root||N(manager,"currentEventId")!=eventId||N(manager,"selectEventMissionId")!=missionId||N(mission,"id")!=missionId||N(mission,"missionTargetId")!=eventId||N(mission,"rewardType")!=1||N(mission,"giftId")!=52022)throw new IOException("Foreign mission effect source");
  ulong action=P(manager,"svtRewardComp"),fsm,machine,state=MapClearRewardState(action,"ServantRewardAction",out fsm,out machine);
  if(N(fsm,"m_state")!=3||Object(state).Name!="StateTouchWait"||Flag(state,"isWaitCloseDialog")||N(action,"mServantId")!=106001||N(action,"mSvtType")!=12||N(action,"servantNum")!=1||!Flag(action,"mIsDoneLoad")||Flag(action,"mIsPlayReq")||Flag(action,"mIsCommandCode"))throw new IOException("Mission servant effect is not the supported touch wait");
  if(P(Singleton(commonClass),"missionRewardGetDlgComp")!=0)throw new IOException("Another mission result covers the effect");
  ulong callback=P(action,"mEndAct"),closure=P(callback,"m_target");Object(closure,"<>c__DisplayClass84_0");if(P(closure,"<>4__this")!=manager)throw new IOException("Foreign mission effect callback owner");ValidateMissionRewardDelegate(callback,closure,"<SvtEffCaller>b__0");
  ulong continuation=P(closure,"callback"),owner=P(continuation,"m_target");Object(owner,"<>c__DisplayClass82_0");ValidateMissionRewardDelegate(continuation,owner,"<StartRewardGetEffect>b__2");
  if(P(owner,"<>4__this")!=manager||N(owner,"giftType")!=1||N(owner,"idx")!=0||Flag(owner,"isDoEffect")||Flag(owner,"isNew"))throw new IOException("Foreign mission effect continuation");
  ulong gifts=P(owner,"gifts");Object(gifts,"GiftEntity[]");var giftList=Vector(gifts,checked((int)U(gifts+24)),8);if(giftList.Length!=1)throw new IOException("Unsupported mission effect gifts");ulong gift=giftList[0];Object(gift,"GiftEntity");
  if(N(gift,"id")!=N(mission,"giftId")||N(gift,"type")!=1||N(gift,"objectId")!=106001||N(gift,"num")!=1||N(gift,"limitCount")!=0||N(gift,"lv")!=1)throw new IOException("Mission effect gift disagrees with its source");
  ulong array=P(manager,"getSvtList");Object(array,"GetSvts[]");var gets=Vector(array,checked((int)U(array+24)),8);if(gets.Length!=1)throw new IOException("Unsupported mission effect grant count");Object(gets[0],"GetSvts");ulong grantId=P(gets[0],"userSvtId"),grant=P(action,"userSvtEntity");Object(grant,"UserServantEntity");
  if(grantId==0||grantId!=P(owner,"userSvtID")||Flag(gets[0],"isNew")||Flag(gets[0],"isGetEffect")||N(gets[0],"presentDialogMessageId")!=0||IoriPartyProtectedLong(grant,"id")!=grantId||IoriPartyProtectedLong(grant,"userId")!=progress.Owner||IoriPartyProtectedServantId(grant)!=106001||Entities(Master("userSvt","UserServantMaster"),20000).Count(a=>a==grant)!=1)throw new IOException("Mission effect grant is not owned by this user");
  ulong parent=P(action,"mTouchParent");Object(parent,"GameObject");Live(parent);ulong touch=P(action,"mScreenTouchInfo");Object(touch,"ScreenTouchInformationComponent");Live(touch);ulong overlay=P(touch,"overSp");Object(overlay,"UISprite");Live(overlay);ulong panel=P(overlay,"panel");Object(panel,"UIPanel");Live(panel);
  if(Flag(touch,"isOnClick")||String(P(overlay,"mSpriteName"))!="img_txt_touchscreen"||N(panel,"mClipping")!=0)throw new IOException("Mission effect touch is unavailable");
  var camera=Floats(At(panel,"worldToLocal"),16);int width=N(overlay,"mWidth"),height=N(overlay,"mHeight"),pivot=N(overlay,"mPivot");var structural=observed;float[] first,second;try{observed=new();first=Floats(At(overlay,"mLocalToPanel"),16);observed=new();second=Floats(At(overlay,"mLocalToPanel"),16);}finally{observed=structural;}
  var b=ProjectEventMapRewardTouch(first,second,camera,width,height,pivot);var point=new Widget{Address=overlay,Panel=panel,PanelDepth=N(panel,"mDepth"),Type="OwnedMissionRewardTouch",Text="img_txt_touchscreen",X=b[0],Y=b[1],Left=b[2],Top=b[3],Right=b[4],Bottom=b[5],CenterVisible=true,FullyVisible=b[2]>=0&&b[3]>=0&&b[4]<=1280&&b[5]<=720};
  VerifySnapshot();return new MissionServantReward{Root=reward.Root,Manager=manager,Mission=mission,Action=action,Fsm=fsm,Machine=machine,State=state,Callback=callback,Closure=closure,Continuation=continuation,ContinuationOwner=owner,GiftArray=gifts,Gift=gift,Grant=grant,GrantId=grantId,Owner=progress.Owner,Touch=touch,Overlay=overlay,Panel=panel,TouchParent=parent,EventId=eventId,MissionId=missionId,ServantId=106001,Point=point};
 }
 public bool ReadEventMissionServantRewardClosed(int warId,int eventId,int missionId,ulong root,ulong manager,ulong action,ulong commonClass){
  var p=ReadEventMissionProgress(eventId,missionId);var reward=ReadEventRewardPanel(warId);var scene=ReadSceneOwned();
  if(p.Status!=5||reward.EventId!=eventId||reward.Root!=root||scene.SceneRoot!=root||scene.SceneChanging||P(root,"eventMissionListViewManager")!=manager)throw new IOException("Mission effect returned to another owner");
  Object(manager,"EventMissionItemListViewManager");Live(manager);if(P(manager,"eventRootComponent")!=root||N(manager,"currentEventId")!=eventId)throw new IOException("Mission effect manager changed");
  if(scene.SceneState!="Wait_Action"){VerifySnapshot();return false;}
  ulong slot=P(manager,"svtRewardComp");if(slot!=0){if(slot!=action)throw new IOException("Mission effect was replaced");Object(action,"ServantRewardAction");if(P(action,"m_CachedPtr")!=0){VerifySnapshot();return false;}}
  ulong common=Singleton(commonClass);foreach(string field in new[]{"servantStatusDialog","servantStatusDialogFront","servantEquipStatusDialog","servantCoinConfirmDialog"})if(P(common,field)!=0){VerifySnapshot();return false;}
  var rows=ReadEventMissions(warId,eventId);if(rows.Count==0||rows.Any(r=>r.Root!=root||r.Manager!=manager))throw new IOException("Mission effect has no owned idle list");VerifySnapshot();return true;
 }
 void ValidateMissionRewardDelegate(ulong action,ulong target,string name){
  Object(action,"Action");ulong method=P(action,"method");
  if(P(action,"m_target")!=target||P(action,"method_code")!=target||P(action,"delegates")!=0||U(method+32)!=Object(target).Address||R(method+82,1)[0]!=0||P(action,"method_ptr")!=U(method)||P(action,"invoke_impl")!=U(method)||!R(U(method+24),name.Length+1).SequenceEqual(System.Text.Encoding.ASCII.GetBytes(name+"\0")))throw new IOException("Foreign mission reward delegate");
 }
 public sealed class DefenseReleaseNotice {
  public ulong Root,ListRoot,Map,Common,Dialog,Click,Continuation,Closure,Entity,Simple,Chain,Open,MasterScope,Master,TerminalScope,Owner;public string Message;public Widget Button;
 }
 void ValidateDefenseNoticeDelegate(ulong action,ulong target,string type,string name,int arity,string declaring=null){
  Object(action,type);ulong method=P(action,"method");
  var targetType=Object(target);bool declared=declaring==null&&U(method+32)==targetType.Address;
  if(declaring!=null){for(int depth=0;depth<16&&targetType.Parent!=0;depth++){targetType=Class(targetType.Parent);if(targetType.Address==U(method+32)&&targetType.Name==declaring){declared=true;break;}}}
  if(P(action,"m_target")!=target||P(action,"method_code")!=target||P(action,"delegates")!=0||!declared||R(method+82,1)[0]!=arity||P(action,"method_ptr")!=U(method)||P(action,"invoke_impl")!=U(method)||!R(U(method+24),name.Length+1).SequenceEqual(System.Text.Encoding.ASCII.GetBytes(name+"\0")))throw new IOException("Foreign defense tutorial delegate: "+name);
 }
 public DefenseReleaseNotice ReadDefenseReleaseNotice(int warId,int eventId,ulong commonClass){return ReadDefenseNoticeProfile(warId,eventId,commonClass,0);}
 public DefenseReleaseNotice ReadDefenseCompletionNotice(int warId,int eventId,ulong commonClass){return ReadDefenseNoticeProfile(warId,eventId,commonClass,1);}
 public DefenseReleaseNotice ReadDefenseLaterReleaseNotice(int warId,int eventId,ulong commonClass){return ReadDefenseNoticeProfile(warId,eventId,commonClass,2);}
 public DefenseReleaseNotice ReadDefenseBothGroupsNotice(int warId,int eventId,ulong commonClass){return ReadDefenseNoticeProfile(warId,eventId,commonClass,3);}
 public DefenseReleaseNotice ReadTerritoryReleaseNotice(int warId,int eventId,ulong commonClass){return ReadDefenseNoticeProfile(warId,eventId,commonClass,4);}
 DefenseReleaseNotice ReadDefenseNoticeProfile(int warId,int eventId,ulong commonClass,int profile){
  if(profile<0||profile>4)throw new IOException("Unsupported defense tutorial variant");bool completed=profile==1,later=profile==2,both=profile==3,territory=profile==4;
  if(warId!=9206||eventId!=80632)throw new IOException("Unsupported defense release event");
  var terminal=ReadEventMapQuestList();var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.Scene!="TerminalSceneComponent"||scene.SceneState!="Idle"||terminal.WarId!=warId||terminal.EventId!=eventId||terminal.Terminal.Root!=scene.SceneRoot)throw new IOException("Defense tutorial has no owned event terminal");
  ulong root=scene.SceneRoot,list=terminal.Terminal.ListRoot,map=P(list,"mTerminalMap"),common=Singleton(commonClass),dialog=P(common,"notifiDialog");Object(dialog,"NotificationDialog");Live(dialog);
  if(N(dialog,"baseState")==0){VerifySnapshot();return null;}
  if(N(dialog,"baseState")!=2||!Flag(dialog,"isButtonEnable"))throw new IOException("Defense release notice is not ready");
  ulong click=P(dialog,"clickFunc");ValidateDefenseNoticeDelegate(click,common,"ClickDelegate","SelectNotificationDialog",1);
  ulong continuation=P(common,"closeNotificationCallback"),closure=P(continuation,"m_target");Object(closure,"<>c__DisplayClass32_0");ValidateDefenseNoticeDelegate(continuation,closure,"Action","<TextTutorialChain>b__9",0);
  ulong entity=P(closure,"<>4__this");Object(entity,"EventTutorialEntity");
  if(N(closure,"idx")!=0||N(entity,"eventId")!=eventId||N(entity,"flagType")!=(territory?70:both?73:later?69:completed?72:68)||N(entity,"num")!=1||N(entity,"priority")!=0||N(entity,"openType")!=1||N(entity,"condType")!=(both?50:completed?32:1)||N(entity,"condValue")!=(completed?2:0)||N(entity,"condValue2")!=0||N(entity,"condValue3")!=0||N(entity,"flag")!=0)throw new IOException("Unsupported defense tutorial profile");
  ulong ids=P(entity,"condIds"),targets=P(entity,"targetIds"),images=P(entity,"imageIds"),texts=P(entity,"textJson");Object(ids,"Int32[]");Object(targets,"String[]");Object(images,"Int32[]");Object(texts,"TextTuto[]");
  if(U(ids+24)!=1||I(ids+32)!=(territory?94162309:both?94162308:later?94162404:completed?94162301:94162307)||U(targets+24)!=1||String(Vector(targets,1,1)[0])!="[9206]"||U(images+24)!=0||U(texts+24)!=1)throw new IOException("Defense tutorial condition or target changed");
  string expected=both?"「浅草」の迎撃戦クエスト1つと、\n「川崎大師」と「六郷大橋」のどちらかの\n迎撃戦クエスト1つをクリアしたことにより\n新たなメインクエストが開放されました。\n\n※残りの迎撃戦クエストはメインクエストを\n進めても消滅しません。\nいつでも挑戦が可能です。":later?"「浅草」「川崎大師」「六郷大橋」に\n新たな迎撃戦クエストが開放されました。\n\n「浅草」には迎撃戦クエストが2つあり、\nそのうちどちらか1つと、\n「川崎大師」と「六郷大橋」の\nどちらか1つをクリアすることで\n新たなメインクエストが開放されます。":completed?"迎撃戦クエストを2つクリアしたことにより\n新たなメインクエストが開放されました。\n\n※残りの迎撃戦クエストはメインクエストを\n進めても消滅しません。\nいつでも挑戦が可能です。":"「御徒町」「鳥越神社」「日本橋」「増上寺」に\n迎撃戦クエストが開放されました。\n\nいずれかの迎撃戦クエストを2つクリアすることで\n新たなメインクエストが開放されます。";
  if(territory)expected="「赤坂」「日本橋」「水道橋」「等々力」「寛永寺」に\n霊地争奪戦クエストが開放されました。\nさらに「小石川」に\n新たな異傳クエストが開放されました。\n\n全ての霊地争奪戦クエストと異傳クエストを\nクリアすることで新たなメインクエストが開放されます。";
  ulong text=Vector(texts,1,1)[0];Object(text,"TextTuto");if(P(text,"title")!=0||String(P(text,"text"))!=expected)throw new IOException("Defense tutorial source text changed");
  ulong callback=P(closure,"callback"),simple=P(callback,"m_target");Object(simple,"SimpleChainableAction");ValidateDefenseNoticeDelegate(callback,simple,"Action","End",0,"ChainableActionBase");
  ulong next=P(simple,"nextAction"),chain=P(next,"m_target");Object(chain,"ActionChain");ValidateDefenseNoticeDelegate(next,chain,"Action","DoNext",0,"ActionChainBase`1");
  if(!Flag(simple,"<IsExecuted>k__BackingField")||CurrentTerminalRewardChild(chain)!=simple)throw new IOException("Defense tutorial is not the current executed action");
  ulong transition=P(closure,"transitionQuest"),open=P(transition,"m_target");Object(open,"<>c__DisplayClass26_0");ValidateDefenseNoticeDelegate(transition,open,"Action`1","<OpenTutorial>b__4",1);
  ValidateDefenseNoticeDelegate(P(simple,"sysChainAction"),open,"Action`1","<OpenTutorial>b__1",1);
  if(P(open,"<>4__this")!=entity||Flag(open,"isNoRequestTutorialFlag")||P(open,"<>9__4")!=transition)throw new IOException("Defense tutorial continuation changed");
  ulong outer=P(open,"callback"),masterScope=P(outer,"m_target");Object(masterScope,"<>c__DisplayClass11_0");ValidateDefenseNoticeDelegate(outer,masterScope,"Action","<checkTutorial>b__1",0);
  ulong master=P(masterScope,"<>4__this");Object(master,"EventTutorialMaster");if(N(masterScope,"eventId")!=eventId||N(masterScope,"openKind")!=1||N(masterScope,"qId")!=warId||N(masterScope,"bPhase")!=0||N(masterScope,"bWave")!=0||N(masterScope,"bTurn")!=0)throw new IOException("Defense tutorial master scope changed");
  ulong after=P(masterScope,"callbackAfter"),terminalScope=P(after,"m_target");Object(terminalScope,"<>c__DisplayClass274_0");ValidateDefenseNoticeDelegate(after,terminalScope,"Action","<PlayEventTutorial>b__0",0);
  if(P(terminalScope,"<>4__this")!=root)throw new IOException("Defense tutorial belongs to another terminal");ValidateDefenseNoticeDelegate(P(terminalScope,"callbackAfter"),map,"Action","<OnEveryActionEnd>b__383_2",0);
  ulong label=P(dialog,"okBtnLabel");Object(label,"UILabel");Live(label);ulong panel=P(label,"panel");Object(panel,"UIPanel");Live(panel);var button=ReadWidget(label,panel);var bodies=new List<string>();
  foreach(string field in new[]{"messageLabel","noTitleMessageLabel"}){ulong a=P(dialog,field);Object(a,"UILabel");Live(a);if(P(a,"panel")!=panel)throw new IOException("Foreign defense notice panel");var w=ReadWidget(a,panel);if(w!=null&&w.CenterVisible&&!string.IsNullOrWhiteSpace(w.Text))bodies.Add(w.Text);}
  if(button==null||button.Text!="閉じる"||!button.FullyVisible||!button.GeometrySupportsInput||bodies.Count!=1||bodies[0]!=expected)throw new IOException("Defense notice text or control changed");
  var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Defense tutorial user ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId");if(owner==0)throw new IOException("Defense tutorial user missing");
  VerifySnapshot();return new DefenseReleaseNotice{Root=root,ListRoot=list,Map=map,Common=common,Dialog=dialog,Click=click,Continuation=continuation,Closure=closure,Entity=entity,Simple=simple,Chain=chain,Open=open,MasterScope=masterScope,Master=master,TerminalScope=terminalScope,Owner=owner,Message=expected,Button=button};
 }
 public bool DefenseBothGroupsNoticeClosed(int warId,int eventId,ulong commonClass,ulong root,ulong list,ulong map,ulong dialog){return DefenseReleaseNoticeClosed(warId,eventId,commonClass,root,list,map,dialog);}
 public bool TerritoryReleaseNoticeClosed(int warId,int eventId,ulong commonClass,ulong root,ulong list,ulong map,ulong dialog){return DefenseReleaseNoticeClosed(warId,eventId,commonClass,root,list,map,dialog);}
 public bool DefenseLaterReleaseNoticeClosed(int warId,int eventId,ulong commonClass,ulong root,ulong list,ulong map,ulong dialog){return DefenseReleaseNoticeClosed(warId,eventId,commonClass,root,list,map,dialog);}
 public bool DefenseCompletionNoticeClosed(int warId,int eventId,ulong commonClass,ulong root,ulong list,ulong map,ulong dialog){return DefenseReleaseNoticeClosed(warId,eventId,commonClass,root,list,map,dialog);}
 public bool DefenseReleaseNoticeClosed(int warId,int eventId,ulong commonClass,ulong root,ulong list,ulong map,ulong dialog){
  if(warId!=9206||eventId!=80632)throw new IOException("Unsupported defense notice return event");
  var terminal=ReadEventMapQuestList();var scene=ReadSceneOwned();if(terminal.WarId!=warId||terminal.EventId!=eventId||terminal.Terminal.Root!=root||terminal.Terminal.ListRoot!=list||scene.SceneRoot!=root||P(list,"mTerminalMap")!=map||P(Singleton(commonClass),"notifiDialog")!=dialog)throw new IOException("Defense notice returned to another owner");
  Object(dialog,"NotificationDialog");Live(dialog);bool closed=!scene.SceneChanging&&scene.SceneState=="Idle"&&N(dialog,"baseState")==0;VerifySnapshot();return closed;
 }
 public sealed class Mission96Substitution {
  public ulong Root,Manager,Common,Dialog,Click,Continuation,Closure,Row,Entity,Owner,UserEntity;public int MissionId,EventId;public string Message;public Widget Button;
 }
 public Mission96Substitution ReadMission96SubstitutionNotice(int warId,int eventId,ulong commonClass){
  if(warId!=9206||eventId!=80632)throw new IOException("Unsupported substitution mission event");
  var progress=ReadEventMissionProgress(eventId,80632096);var reward=ReadEventRewardPanel(warId);var scene=ReadSceneOwned();
  ulong common=Singleton(commonClass),dialog=P(common,"notifiDialog");Object(dialog,"NotificationDialog");Live(dialog);
  if(N(dialog,"baseState")==0){VerifySnapshot();return null;}
  if(N(dialog,"baseState")!=2||!Flag(dialog,"isButtonEnable"))throw new IOException("Mission96 substitution notice is not ready");
  if(progress.Status!=4||reward.EventId!=eventId||scene.SceneRoot!=reward.Root||scene.SceneChanging||scene.SceneState!="Wait_Action"||!Flag(reward.Root,"isMission"))throw new IOException("Substitution notice has no unreceived mission context");
  ulong manager=P(reward.Root,"eventMissionListViewManager");Object(manager,"EventMissionItemListViewManager");Live(manager);
  if(P(manager,"eventRootComponent")!=reward.Root||N(manager,"currentEventId")!=eventId||N(manager,"selectEventMissionId")!=80632096)throw new IOException("Foreign substitution mission manager");
  ulong click=P(dialog,"clickFunc");Object(click,"ClickDelegate");ulong method=P(click,"method");const string clickName="SelectNotificationDialog";
  if(P(click,"m_target")!=common||P(click,"method_code")!=common||P(click,"delegates")!=0||P(click,"method_ptr")!=U(method)||P(click,"invoke_impl")!=U(method)||U(method+32)!=Object(common).Address||R(method+82,1)[0]!=1||!R(U(method+24),clickName.Length+1).SequenceEqual(System.Text.Encoding.ASCII.GetBytes(clickName+"\0")))throw new IOException("Foreign substitution notification callback");
  ulong continuation=P(common,"closeNotificationCallback");Object(continuation,"Action");ulong closure=P(continuation,"m_target");Object(closure,"<>c__DisplayClass47_0");ValidateMissionRewardDelegate(continuation,closure,"<OnClickListView>b__0");
  ulong row=P(closure,"selectItem");Object(row,"EventMissionItemListViewItem");ulong entity=P(row,"eventMissionEnt");Object(entity,"EventMissionEntity");
  ulong canonical=MissionDictionaryValue(P(Master("mstEventMission","EventMissionMaster"),"_lookup"),null,"80632096","EventMissionEntity");
  if(P(closure,"<>4__this")!=manager||!List(P(manager,"itemList"),512).Contains(row)||entity!=canonical||N(row,"currentMissionId")!=80632096||N(row,"currentEventId")!=eventId||N(row,"dispNo")!=96||N(row,"progStatus")!=3||N(row,"targetNum")!=30||N(row,"progNum")!=30||N(entity,"id")!=80632096||N(entity,"missionTargetId")!=eventId||N(entity,"dispNo")!=96)throw new IOException("Substitution callback has no exact No96 row");
  const string expected="【復刻版:盈月剣風帖】は\n復刻イベントです。\n\n過去の【盈月剣風帖】で\n『コマンドコード「窮地のお供」』\nを入手している場合、本イベントでは\n『マナプリズム 100個』\nに置き換わります。";
  ulong label=P(dialog,"okBtnLabel");Object(label,"UILabel");Live(label);ulong panel=P(label,"panel");Object(panel,"UIPanel");Live(panel);var button=ReadWidget(label,panel);
  var bodies=new List<string>();foreach(string field in new[]{"messageLabel","noTitleMessageLabel"}){ulong a=P(dialog,field);Object(a,"UILabel");Live(a);if(P(a,"panel")!=panel)throw new IOException("Foreign substitution message panel");var w=ReadWidget(a,panel);if(w!=null&&w.CenterVisible&&!string.IsNullOrWhiteSpace(w.Text))bodies.Add(w.Text);}
  if(button==null||button.Text!="閉じる"||!button.FullyVisible||!button.GeometrySupportsInput||bodies.Count!=1||bodies[0]!=expected)throw new IOException("Substitution notice text/control changed");
  VerifySnapshot();return new Mission96Substitution{Root=reward.Root,Manager=manager,Common=common,Dialog=dialog,Click=click,Continuation=continuation,Closure=closure,Row=row,Entity=entity,Owner=progress.Owner,UserEntity=progress.Entity,MissionId=80632096,EventId=eventId,Message=expected,Button=button};
 }
 public bool Mission96SubstitutionEnded(int warId,int eventId,ulong commonClass,ulong root,ulong manager,ulong dialog,ulong entity,ulong owner,ulong userEntity){
  if(warId!=9206||eventId!=80632||owner==0||userEntity==0)throw new IOException("Unsupported saved substitution completion");
  // The receipt replaces UserEventMissionEntity. Resolve its unique logical
  // identity again; never dereference the saved, retired pre-receipt entity.
  var progress=ReadEventMissionProgress(eventId,80632096);if(progress.Owner!=owner||progress.Id!=80632096||progress.EventId!=eventId||progress.Entity==0)throw new IOException("Substitution mission user changed");
  var reward=ReadEventRewardPanel(warId);var scene=ReadSceneOwned();if(reward.Root!=root||reward.EventId!=eventId||scene.SceneRoot!=root||P(root,"eventMissionListViewManager")!=manager)throw new IOException("Substitution returned to another mission owner");
  Object(manager,"EventMissionItemListViewManager");Live(manager);if(P(manager,"eventRootComponent")!=root||N(manager,"currentEventId")!=eventId||N(manager,"selectEventMissionId")!=80632096)throw new IOException("Substitution mission manager changed");
  if(progress.Status!=5||scene.SceneChanging||(scene.SceneState!="Wait_Action"&&scene.SceneState!="ShowEffect")){VerifySnapshot();return false;}
  if(P(manager,"missionToRecieve")!=entity)throw new IOException("Substitution received another mission");Object(entity,"EventMissionEntity");if(N(entity,"id")!=80632096||N(entity,"missionTargetId")!=eventId)throw new IOException("Substitution mission entity changed");
  if(P(Singleton(commonClass),"notifiDialog")!=dialog)throw new IOException("Substitution notice owner changed");Object(dialog,"NotificationDialog");Live(dialog);
  bool closed=N(dialog,"baseState")==0;
  if(closed&&scene.SceneState=="ShowEffect"){
   var result=ReadEventMissionResult(warId,eventId,80632096,commonClass);
   closed=result!=null&&result.Root==root&&result.Manager==manager&&result.Owner==owner&&result.Id==80632096&&result.Message=="『マナプリズム×100』を\n　入手しました。";
  }
  VerifySnapshot();return closed;
 }
}




