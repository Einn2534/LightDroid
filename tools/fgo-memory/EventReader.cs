using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

public sealed partial class FgoFlowReader {
 public sealed class EventQuest {
  public QuestRow Row; public int QuestId,WarId,Phase,PhaseCount,Type,AfterClear,TouchType,DisplayType,Chapter,Priority,ConsumeType,Cost;
  public ulong Flags; public string Name,UnlockMessage;public int RequiredMissionId;
 }
 public sealed class EventTerminal {
  public TerminalSnapshot Terminal; public int WarId,EventId; public string WarName; public List<EventQuest> Quests=new();
 }
 public sealed class EventRewardPanel {public ulong Root,HelpObject;public int EventId;public bool Tutorial;}
 public sealed class EventTarget {
  public int WarId,EventId,BannerId;public string Name,WarName,Banner;public long StartedAt,EndedAt;
 }
 public EventTarget ReadEventTarget(int warId,int eventId){
  observed.Clear();classes.Clear();offsets.Clear();
  var wars=Entities(Master("mstWar","WarMaster"),20000).Where(a=>N(a,"id")==warId).ToArray();
  var events=Entities(Master("mstEvent","EventMaster"),20000).Where(a=>N(a,"id")==eventId).ToArray();
  if(warId<8000||eventId<=0||wars.Length!=1||events.Length!=1||N(wars[0],"eventId")!=eventId)throw new IOException("Event target master identity disagrees");
  var result=new EventTarget{WarId=warId,EventId=eventId,Name=String(P(events[0],"name")),WarName=String(P(wars[0],"name")),
   BannerId=N(events[0],"bannerId"),StartedAt=unchecked((long)U(At(events[0],"startedAt"))),EndedAt=unchecked((long)U(At(events[0],"endedAt")))};
  if(string.IsNullOrWhiteSpace(result.Name)||result.BannerId<=0||result.StartedAt<=0||result.EndedAt<=result.StartedAt)throw new IOException("Invalid event target master data");
  result.Banner="event_war_"+result.BannerId;VerifySnapshot();return result;
 }
 public EventRewardPanel ReadEventRewardPanel(int warId){
  observed.Clear();classes.Clear();offsets.Clear();
  ulong scene=Singleton(sceneClass);if(Flag(scene,"isBusySceneChange"))throw new IOException("Event reward scene is changing");
  ulong root=P(scene,"targetRoot");Object(root,"EventRewardRootComponent");Live(root);
  var wars=Entities(Master("mstWar","WarMaster"),20000).Where(a=>N(a,"id")==warId).ToArray();
  int eventId=N(root,"currentEventId");
  if(warId<8000||wars.Length!=1||eventId<=0||N(wars[0],"eventId")!=eventId)throw new IOException("Reward panel belongs to a different event");
  ulong help=P(root,"helpObj");Object(help,"GameObject");Live(help);
  var result=new EventRewardPanel{Root=root,EventId=eventId,HelpObject=help,Tutorial=Flag(root,"isTabTutorial")};VerifySnapshot();return result;
 }
 public EventTerminal ReadEventTerminal(){
  var t=ReadTerminal(true);var result=new EventTerminal{Terminal=t};
  ulong folder=P(t.ListRoot,"showingFolderWar");
  if(folder!=0){Object(folder,"CaldeaFolderInfo");result.WarId=N(folder,"warId");}
  if(result.WarId<=0){
   ulong map=P(t.ListRoot,"mTerminalMap");Object(map,"ScrTerminalMap");Live(map);
   if(P(map,"terminalScene")!=t.Root)throw new IOException("Foreign event map");
   result.WarId=N(map,"currentWarId");
  }
  if(result.WarId>0){
   var wars=Entities(Master("mstWar","WarMaster"),20000).Where(a=>N(a,"id")==result.WarId).ToArray();
   if(wars.Length!=1)throw new IOException("Event war is missing or ambiguous");
   result.WarName=String(P(wars[0],"name"));
   result.EventId=N(wars[0],"eventId");
  }
  foreach(var row in t.Quests){
   if(row.WarId!=result.WarId)throw new IOException("Quest belongs to another event folder");
   var q=new EventQuest{Row=row,QuestId=row.QuestId,WarId=row.WarId,Name=row.Name,
    Phase=N(row.Info,"questPhase"),PhaseCount=N(row.Info,"phaseCount"),Type=N(row.Entity,"type"),AfterClear=N(row.Entity,"afterClear"),
    TouchType=N(row.Info,"touchType"),DisplayType=N(row.Info,"dispType"),Chapter=N(row.Entity,"chapterId"),Priority=N(row.Entity,"priority"),
   Flags=U(At(row.Entity,"flag")),ConsumeType=N(row.Entity,"consumeType"),Cost=N(row.Entity,"actConsume")};
   if(row.View!=0&&row.Button!=null){
    ulong draw=P(row.View,"itemDraw"),board=P(draw,"mcBaseP");Object(board,"UISprite");Live(board);
    ulong panel=P(board,"panel");if(panel!=row.Button.Panel)throw new IOException("Foreign event quest board panel");
    var button=ReadWidget(board,panel);
    if(button!=null)row.Button=button;
   }
   if(q.QuestId<=0||q.Phase<0||q.PhaseCount<1||q.PhaseCount>100||q.Phase>q.PhaseCount||q.Cost<0)throw new IOException("Invalid event quest progress");
   if(q.TouchType==0&&q.DisplayType==2&&(q.Type==1||q.Type==5)&&(q.AfterClear==1||q.AfterClear==5)&&q.Phase<q.PhaseCount)
    q.UnlockMessage=ReadEventUnlockMessage(t,row);
   result.Quests.Add(q);
  }
  VerifySnapshot();return result;
 }
 internal string ReadEventUnlockMessage(TerminalSnapshot terminal,QuestRow row){
  if(row.View==0)return null;
  Object(row.Row,"QuestBoardListViewItem");Object(row.Info,"QuestInfo");Object(row.Entity,"QuestEntity");
  if(P(row.Row,"<quest_info>k__BackingField")!=row.Info||P(row.Info,"questEnt")!=row.Entity||N(row.Info,"questId")!=row.QuestId||N(row.Entity,"id")!=row.QuestId||N(row.Info,"warId")!=row.WarId||P(row.Row,"viewObject")!=row.View)
   throw new IOException("Event unlock row changed");
  Object(row.View,"QuestBoardListViewObject");Live(row.View);
  if(P(row.View,"manager")!=terminal.Manager||P(row.View,"linkItem")!=row.Row)throw new IOException("Recycled event unlock row");
  ulong draw=P(row.View,"itemDraw");Object(draw,"QuestBoardListViewItemDraw");Live(draw);
  if(P(draw,"mListViewObject")!=row.View)throw new IOException("Foreign event unlock draw");
  ulong title=P(draw,"mTitleNameLb"),label=P(draw,"mAdvanceNoticeLb");Object(title,"UILabel");Live(title);Object(label,"UILabel");Live(label);
  ulong panel=P(title,"panel");Object(panel,"UIPanel");Live(panel);
  string titleText=String(P(title,"mText"));
  bool concealed=titleText!=row.Name&&(HiddenEventQuestLabel(titleText,row.WarId,N(row.Info,"touchType"),N(row.Info,"dispType"),N(row.Entity,"type"),N(row.Entity,"afterClear"))||HiddenPointEventQuestLabel(titleText,row.Name,row.WarId,N(row.Info,"touchType"),N(row.Info,"dispType"),N(row.Entity,"type"),N(row.Entity,"afterClear"))||HiddenPointEventUnnamedMainLabel(titleText,row.Name,row.QuestId,row.WarId,N(row.Info,"touchType"),N(row.Info,"dispType"),N(row.Entity,"type"),N(row.Entity,"afterClear"),N(row.Info,"questPhase"),N(row.Info,"phaseCount"),U(At(row.Entity,"flag"))));
  if(titleText!=row.Name&&!concealed||P(label,"panel")!=panel)throw new IOException("Foreign event unlock label");
  // mIsVisibleByPanel is false for clipped rows. Read only their owned text;
  // this proof never exposes a button or authorizes an offscreen tap.
  string message=Flag(label,"mIsVisibleByAlpha")&&Flag(label,"mIsInFront")&&Float(At(label,"finalAlpha"))>=0.98f?String(P(label,"mText")):null;
  VerifySnapshot();return string.IsNullOrWhiteSpace(message)?null:message;
 }
 public sealed class EventProgress {
  public int QuestId,Phase,ClearCount,ChallengeCount,Status; public ulong Owner,Entity;
 }
 public sealed class EventPointReward {
  public ulong Root,Data,Window,Payload,Child;public int QuestId,Phase,EventId,GroupIndex;public uint BattleId;public Widget Button;
 }
 public sealed class EventRepeatConfirmation {
  public ulong Root,Data,Window,Payload,Dialog,DialogWindow;public int QuestId,Phase;public uint BattleId;public Widget Button;
 }
 public sealed class EventPointAcquisition {
  public ulong Root,Data,Window,Payload,Child;public int QuestId,Phase,EventId,GroupIndex;public uint BattleId;
 }
 public sealed class EventCommandReadiness {
  public ulong Root,Environment,Data,Performance,Command,Fsm;public int QuestId,Phase;public string State;public bool Ready;
 }
 public EventCommandReadiness ReadEventCommandReadiness(ulong env){
  var identity=ReadEventBattleIdentity(new[]{env});ulong perf=P(env,"<Perf>k__BackingField");Object(perf,"BattlePerformance");Live(perf);
  if(P(perf,"data")!=identity.Setup)throw new IOException("Foreign event command performance");
  return ReadEventCommandReadinessOwned(identity,env,perf,P(perf,"commandPerf"));
 }
 internal EventCommandReadiness ReadEventCommandReadinessOwned(EventSetup identity,ulong env,ulong perf,ulong command){
  Object(command,"BattlePerformanceCommandCard");Live(command);
  if(P(command,"Bdata")!=identity.Setup||P(command,"perf")!=perf)throw new IOException("Foreign event command card owner");
  ulong maker=P(command,"commandfsm");Object(maker,"PlayMakerFSM");Live(maker);ulong fsm=P(maker,"fsm");Object(fsm,"Fsm");
  if(P(fsm,"owner")!=maker)throw new IOException("Foreign event command card FSM");
  string state=String(P(fsm,"activeStateName"));
  var result=new EventCommandReadiness{Root=identity.Root,Environment=env,Data=identity.Setup,Performance=perf,Command=command,Fsm=fsm,QuestId=identity.QuestId,Phase=identity.Phase,State=state,Ready=state=="SelectCard"&&!Flag(command,"isPlayingMoveCard")};VerifySnapshot();return result;
 }
 public EventPointAcquisition ReadEventPointAcquisition(int warId,int questId,int phase){
  observed.Clear();classes.Clear();offsets.Clear();ulong scene=Singleton(sceneClass);
  if(Flag(scene,"isBusySceneChange"))throw new IOException("Command code reward scene is changing");
  ulong root=P(scene,"targetRoot");Object(root,"BattleRootComponent");Live(root);
  ulong data=P(root,"data");Object(data,"BattleData");Live(data);ulong env=P(data,"<FieldEnvData>k__BackingField");
  var identity=ReadEventBattleIdentity(new[]{env});
  if(identity.Root!=root||identity.Setup!=data||identity.QuestId!=questId||identity.Phase!=phase)throw new IOException("Command code reward belongs to another quest");
  var wars=Entities(Master("mstWar","WarMaster"),20000).Where(a=>N(a,"id")==warId).ToArray();
  if(warId<8000||wars.Length!=1||N(wars[0],"eventId")<=0)throw new IOException("Command code reward event is ambiguous");
  ulong perf=P(env,"<Perf>k__BackingField");Object(perf,"BattlePerformance");Live(perf);
  if(P(perf,"data")!=data)throw new IOException("Foreign command code reward performance");
  return ReadEventPointAcquisitionOwned(identity,P(perf,"resultwindow"),N(wars[0],"eventId"));
 }
 internal EventPointAcquisition ReadEventPointAcquisitionOwned(EventSetup identity,ulong window,int eventId){
  Object(window,"BattleResultComponent");Live(window);ulong maker=P(window,"fsm");Object(maker,"PlayMakerFSM");Live(maker);
  ulong fsm=P(maker,"fsm");Object(fsm,"Fsm");if(P(fsm,"owner")!=maker)throw new IOException("Foreign command code reward FSM");
  if(String(P(fsm,"activeStateName"))!="OpenNew 2"){VerifySnapshot();return null;}
  ulong payload=P(window,"battleResult");Object(payload,"resultData");uint battleId=unchecked((uint)N(payload,"battleId"));
  ulong child=P(window,"eventItemResult");Object(child,"BattleResultEventItemComponent");Live(child);
  if(eventId<=0||battleId==0||P(child,"parentComp")!=window||P(child,"myFsm")!=maker||N(child,"currentEventId")!=eventId)throw new IOException("Foreign event command code reward");
  // Temporary reward IDs have already been cleared after the acquisition
  // animation opens. Bind its live result FSM, event child and reward group.
  int group=N(child,"currentGroupIndex");if(group<0||group>100)throw new IOException("Invalid event acquisition group");
  var result=new EventPointAcquisition{Root=identity.Root,Data=identity.Setup,Window=window,Payload=payload,Child=child,QuestId=identity.QuestId,Phase=identity.Phase,EventId=eventId,GroupIndex=group,BattleId=battleId};VerifySnapshot();return result;
 }
 public EventRepeatConfirmation ReadEventRepeatConfirmation(int questId,int phase){
  observed.Clear();classes.Clear();offsets.Clear();ulong scene=Singleton(sceneClass);
  if(Flag(scene,"isBusySceneChange"))throw new IOException("Repeat confirmation scene is changing");
  ulong root=P(scene,"targetRoot");Object(root,"BattleRootComponent");Live(root);
  ulong data=P(root,"data");Object(data,"BattleData");Live(data);ulong env=P(data,"<FieldEnvData>k__BackingField");
  var identity=ReadEventBattleIdentity(new[]{env});
  if(identity.Root!=root||identity.Setup!=data||identity.QuestId!=questId||identity.Phase!=phase)throw new IOException("Repeat confirmation belongs to another quest");
  ulong perf=P(env,"<Perf>k__BackingField");Object(perf,"BattlePerformance");Live(perf);
  if(P(perf,"data")!=data)throw new IOException("Foreign repeat performance");
  return ReadEventRepeatConfirmationOwned(identity,P(perf,"resultwindow"));
 }
 internal EventRepeatConfirmation ReadEventRepeatConfirmationOwned(EventSetup identity,ulong window){
  Object(window,"BattleResultComponent");Live(window);ulong maker=P(window,"fsm");Object(maker,"PlayMakerFSM");Live(maker);
  ulong fsm=P(maker,"fsm");Object(fsm,"Fsm");if(P(fsm,"owner")!=maker)throw new IOException("Foreign repeat result FSM");
  if(String(P(fsm,"activeStateName"))!="Start_RetryQuestConfirm"){VerifySnapshot();return null;}
  ulong payload=P(window,"battleResult");Object(payload,"resultData");uint battleId=unchecked((uint)N(payload,"battleId"));
  ulong dialog=P(window,"battleRetryConfirmComponent");Object(dialog,"BattleRetryConfirmComponent");Live(dialog);
  if(battleId==0||P(dialog,"battleResultComponent")!=window)throw new IOException("Foreign repeat result dialog");
  ulong dialogRoot=P(dialog,"root");Object(dialogRoot,"GameObject");Live(dialogRoot);
  ulong dw=P(dialog,"window");Object(dw,"BattleWindowComponent");Live(dw);
  if(N(dw,"state")!=3){VerifySnapshot();return null;}
  ulong title=P(dialog,"mainText"),cancel=P(dialog,"cancelLabel"),confirm=P(dialog,"confirmLabel");
  foreach(var label in new[]{title,cancel,confirm}){Object(label,"UILabel");Live(label);}
  ulong panel=P(title,"panel");Object(panel,"UIPanel");Live(panel);
  if(P(cancel,"panel")!=panel||P(confirm,"panel")!=panel)throw new IOException("Foreign repeat dialog panel");
  var heading=ReadWidget(title,panel);var button=ReadWidget(cancel,panel);var repeat=ReadWidget(confirm,panel);
  if(heading==null||button==null||repeat==null||!heading.CenterVisible||!button.CenterVisible||!repeat.CenterVisible){VerifySnapshot();return null;}
  if(heading.Text!="連続して同じクエストに出撃しますか？"||button.Text!="閉じる"||repeat.Text!="連続出撃")throw new IOException("Unknown repeat dialog controls");
  var result=new EventRepeatConfirmation{Root=identity.Root,Data=identity.Setup,Window=window,Payload=payload,Dialog=dialog,DialogWindow=dw,QuestId=identity.QuestId,Phase=identity.Phase,BattleId=battleId,Button=button};
  VerifySnapshot();return result;
 }
 public EventPointReward ReadEventPointReward(int warId,int questId,int phase){
  observed.Clear();classes.Clear();offsets.Clear();ulong scene=Singleton(sceneClass);
  if(Flag(scene,"isBusySceneChange"))throw new IOException("Event points reward scene is changing");
  ulong root=P(scene,"targetRoot");Object(root,"BattleRootComponent");Live(root);
  ulong data=P(root,"data");Object(data,"BattleData");Live(data);ulong env=P(data,"<FieldEnvData>k__BackingField");
  var identity=ReadEventBattleIdentity(new[]{env});
  if(identity.Root!=root||identity.Setup!=data||identity.QuestId!=questId||identity.Phase!=phase)throw new IOException("Points reward belongs to another quest");
  var wars=Entities(Master("mstWar","WarMaster"),20000).Where(a=>N(a,"id")==warId).ToArray();
  if(warId<8000||wars.Length!=1||N(wars[0],"eventId")<=0)throw new IOException("Points reward event is ambiguous");
  ulong perf=P(env,"<Perf>k__BackingField");Object(perf,"BattlePerformance");Live(perf);
  if(P(perf,"data")!=data)throw new IOException("Foreign points reward performance");
  return ReadEventPointRewardOwned(identity,P(perf,"resultwindow"),N(wars[0],"eventId"));
 }
 internal EventPointReward ReadEventPointRewardOwned(EventSetup identity,ulong window,int eventId){
  Object(window,"BattleResultComponent");Live(window);ulong maker=P(window,"fsm");Object(maker,"PlayMakerFSM");Live(maker);
  ulong fsm=P(maker,"fsm");Object(fsm,"Fsm");if(P(fsm,"owner")!=maker)throw new IOException("Foreign points reward FSM");
  if(String(P(fsm,"activeStateName"))!="wait_touchitem 2"){VerifySnapshot();return null;}
  ulong payload=P(window,"battleResult");Object(payload,"resultData");uint battleId=unchecked((uint)N(payload,"battleId"));
  ulong child=P(window,"eventItemResult");Object(child,"BattleResultEventItemComponent");Live(child);
  if(eventId<=0||battleId==0||P(child,"parentComp")!=window||P(child,"myFsm")!=maker||N(child,"currentEventId")!=eventId)throw new IOException("Foreign event points reward");
  ulong itemWindow=P(child,"window");Object(itemWindow,"BattleWindowComponent");Live(itemWindow);
  if(N(itemWindow,"state")!=3){VerifySnapshot();return null;}
  ulong touch=P(child,"touchNextRoot");Object(touch,"GameObject");Live(touch);
  ulong bg=P(child,"bgSp"),title=P(child,"titleAtLabel");Object(bg,"UISprite");Live(bg);Object(title,"UILabel");Live(title);
  ulong panel=P(bg,"panel");Object(panel,"UIPanel");Live(panel);
  if(P(title,"panel")!=panel)throw new IOException("Foreign event points reward panel");
  var background=ReadWidget(bg,panel);var heading=ReadWidget(title,panel);
  if(background==null||heading==null||!heading.CenterVisible||heading.Text!="次のEP報酬まであと"){VerifySnapshot();return null;}
  var next=new List<Widget>();foreach(ulong a in List(P(panel,"widgets"))){
   if(Object(a).Name!="UISprite"||String(P(a,"mSpriteName"))!="btn_txt_next")continue;
   var widget=ReadWidget(a,panel);if(widget!=null&&widget.CenterVisible)next.Add(widget);
  }
  if(next.Count!=1)throw new IOException("Event points next button is missing or ambiguous");
  int group=N(child,"currentGroupIndex");if(group<0||group>100)throw new IOException("Invalid event points reward group");
  var result=new EventPointReward{Root=identity.Root,Data=identity.Setup,Window=window,Payload=payload,Child=child,QuestId=identity.QuestId,Phase=identity.Phase,EventId=eventId,GroupIndex=group,BattleId=battleId,Button=next[0]};
  VerifySnapshot();return result;
 }
 public EventProgress ReadEventProgress(int questId){
  observed.Clear();classes.Clear();offsets.Clear();
  var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Current user is ambiguous");
  Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId");if(owner==0)throw new IOException("Missing event progress owner");
  var result=new EventProgress{QuestId=questId,Owner=owner};
  foreach(ulong a in Entities(Master("userQuest","UserQuestMaster"),30000)){
   Object(a,"UserQuestEntity");if(P(a,"userId")!=owner)throw new IOException("Foreign quest progress owner");
   if(N(a,"questId")!=questId)continue;
   if(result.Entity!=0)throw new IOException("Duplicate quest progress");
   result.Entity=a;result.Phase=N(a,"questPhase");result.ClearCount=N(a,"clearNum");result.ChallengeCount=N(a,"challengeNum");result.Status=N(a,"status");
  }
  if(result.Phase<0||result.Phase>100||result.ClearCount<0||result.ChallengeCount<0)throw new IOException("Invalid user quest progress");
  VerifySnapshot();return result;
 }
 public sealed class EventQuestNotice {
  public ulong Root,ListRoot,CommonUi,Dialog,Callback,Info,MessageEntity;public int QuestId,Phase;public string Message;public Widget Button;
 }
 public EventQuestNotice ReadEventQuestNotice(ulong commonUiClass,int questId,int phase){
  return ReadEventQuestNoticeOwned(ReadEventTerminal(),commonUiClass,questId,phase);
 }
 internal EventQuestNotice ReadEventQuestNoticeOwned(EventTerminal terminal,ulong commonUiClass,int questId,int phase){
  if(terminal.WarId<8000||terminal.EventId<=0)throw new IOException("Quest notice requires a limited-event folder");
  ulong common=Singleton(commonUiClass),dialog=P(common,"commonConfirmDialog");Object(dialog,"CommonConfirmDialog");Live(dialog);
  if(!Flag(dialog,"isButtonEnable")||N(dialog,"baseState")!=2){VerifySnapshot();return null;}
  ulong callback=P(dialog,"clickFunc");Object(callback,"ClickDelegate");
  if(P(callback,"delegates")!=0)throw new IOException("Quest notice callback is multicast");
  ulong closure=P(callback,"m_target");
  if(P(closure,"<>4__this")!=terminal.Terminal.ListRoot||P(closure,"func")!=callback||Flag(closure,"isMovieDialog"))throw new IOException("Foreign quest notice callback");
  ulong decide=P(closure,"allDecideCallback");Object(decide,"Action");
  if(P(decide,"delegates")!=0)throw new IOException("Quest notice continuation is multicast");
  ulong selected=P(decide,"m_target");
  if(P(selected,"<>4__this")!=terminal.Terminal.ListRoot||P(selected,"commomUI")!=common)throw new IOException("Foreign quest notice continuation");
  ulong info=P(selected,"questInfo");Object(info,"QuestInfo");
  var rows=terminal.Quests.Where(q=>q.QuestId==questId&&q.Phase==phase).ToArray();
  if(rows.Length!=1||rows[0].Row.Info!=info||P(info,"questEnt")!=rows[0].Row.Entity||rows[0].TouchType!=1||rows[0].Phase>=rows[0].PhaseCount)throw new IOException("Quest notice belongs to another quest phase");
  ulong label=P(dialog,"buttonDecideLabel"),cancel=P(dialog,"buttonCancelLabel");Object(label,"UILabel");Live(label);Object(cancel,"UILabel");Live(cancel);
  ulong panel=P(label,"panel");Object(panel,"UIPanel");Live(panel);
  var button=ReadWidget(label,panel);var cancelButton=ReadWidget(cancel,panel);
  if(P(cancel,"panel")!=panel||button==null||cancelButton==null||!button.CenterVisible||!cancelButton.CenterVisible||button.Text!="開始"||cancelButton.Text!="キャンセル")throw new IOException("Quest notice controls are unavailable");
  var displayed=new List<string>();
  foreach(string field in new[]{"messageLabel","noTitleMessageLabel"}){
   ulong a=P(dialog,field);Object(a,"UILabel");Live(a);if(P(a,"panel")!=panel)throw new IOException("Foreign quest notice message panel");
   var w=ReadWidget(a,panel);if(w!=null&&w.CenterVisible&&!string.IsNullOrWhiteSpace(w.Text))displayed.Add(w.Text);
  }
  if(displayed.Count!=1)throw new IOException("Quest notice message is ambiguous");
  var messages=new List<ulong>();
  foreach(ulong item in List(P(closure,"questMessages"),32)){
   Object(item,"QuestStartDialogData");ulong entity=P(item,"questMessageEntity");Object(entity,"QuestMessageEntity");
   if(N(entity,"questId")!=questId||N(entity,"phase")!=phase+1)throw new IOException("Foreign quest notice message identity");
   if(String(P(entity,"message"))==displayed[0])messages.Add(entity);
  }
  if(messages.Count!=1)throw new IOException("Quest notice text does not match its owned quest message");
  var result=new EventQuestNotice{Root=terminal.Terminal.Root,ListRoot=terminal.Terminal.ListRoot,CommonUi=common,Dialog=dialog,Callback=callback,Info=info,MessageEntity=messages[0],QuestId=questId,Phase=phase+1,Message=displayed[0],Button=button};
  VerifySnapshot();return result;
 }
 public sealed class EventSetup {public int QuestId,Phase;public ulong Root,Setup;}
 public sealed class EventBattleEndNotice {
  public ulong Root,Environment,Data,Logic,Dialog,Callback;public int QuestId,Phase;public string Message;public Widget Button;
 }
 public EventBattleEndNotice ReadEventBattleEndNotice(ulong commonUiClass,int questId,int phase){
  observed.Clear();classes.Clear();offsets.Clear();ulong root=P(Singleton(sceneClass),"targetRoot");Object(root,"BattleRootComponent");Live(root);
  ulong data=P(root,"data");Object(data,"BattleData");Live(data);ulong env=P(data,"<FieldEnvData>k__BackingField");
  var identity=ReadEventBattleIdentity(new[]{env});
  if(identity.QuestId!=questId||identity.Phase!=phase||identity.Root!=root||identity.Setup!=data||P(root,"data")!=data)throw new IOException("Battle end notice belongs to another quest");
  ulong logic=P(env,"<Logic>k__BackingField");Object(logic,"BattleLogic");Live(logic);
  if(P(root,"logic")!=logic||P(logic,"data")!=data)throw new IOException("Foreign battle end owner");
  return ReadEventBattleEndNoticeOwned(identity,env,logic,commonUiClass);
 }
 internal EventBattleEndNotice ReadEventBattleEndNoticeOwned(EventSetup identity,ulong env,ulong logic,ulong commonUiClass){
  ulong maker=P(identity.Setup,"fsm");Object(maker,"PlayMakerFSM");Live(maker);ulong fsm=P(maker,"fsm");Object(fsm,"Fsm");
  if(P(fsm,"owner")!=maker||String(P(fsm,"activeStateName"))!="CheckContinue")throw new IOException("Battle is not awaiting its end notice");
  ulong dialog=P(Singleton(commonUiClass),"notifiDialog");Object(dialog,"NotificationDialog");Live(dialog);
  if(!Flag(dialog,"isButtonEnable")||N(dialog,"baseState")!=2){VerifySnapshot();return null;}
  ulong callback=P(dialog,"clickFunc");Object(callback,"ClickDelegate");
  if(P(callback,"delegates")!=0)throw new IOException("Battle end callback is multicast");
  ulong closure=P(callback,"m_target");
  if(P(closure,"<>4__this")!=logic||String(P(closure,"endEvent"))!="NG")throw new IOException("Foreign battle end callback");
  ulong label=P(dialog,"okBtnLabel"),title=P(dialog,"titleLabel"),message=P(dialog,"messageLabel");
  foreach(ulong a in new[]{label,title,message}){Object(a,"UILabel");Live(a);}
  ulong panel=P(label,"panel");Object(panel,"UIPanel");Live(panel);
  var button=ReadWidget(label,panel);var heading=ReadWidget(title,panel);var body=ReadWidget(message,panel);
  const string expected="サーヴァントや概念礼装を強化して\nパーティを強くし\nクエストに再チャレンジしましょう";
  if(P(title,"panel")!=panel||P(message,"panel")!=panel||button==null||heading==null||body==null||!button.CenterVisible||!heading.CenterVisible||!body.CenterVisible||button.Text!="閉じる"||heading.Text!="戦闘終了"||body.Text!=expected)throw new IOException("Battle end notice controls are unavailable");
  var result=new EventBattleEndNotice{Root=identity.Root,Environment=env,Data=identity.Setup,Logic=logic,Dialog=dialog,Callback=callback,QuestId=identity.QuestId,Phase=identity.Phase,Message=expected,Button=button};VerifySnapshot();return result;
 }
 public sealed class EventSupportLocator {public ulong Root,Manager;}
 public EventSupportLocator ReadEventSupportLocator(int questId,int phase){
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();
  if(scene.SceneChanging)throw new IOException("Scene is changing");
  if(scene.Scene!="FollowerRootComponent"||scene.SceneState!="WaitShowFriend")
   throw new IOException("Event support selection is no longer open");
  ulong root=scene.SceneRoot,manager=P(root,"operationItemListViewManager");
  if(manager==0){VerifySnapshot();throw new IOException("Event support list is not ready");}
  Object(manager,"FollowerSelectItemListViewManager");Live(manager);
  if(N(root,"state")!=3||Flag(root,"isForceFadeOut")||!Flag(manager,"isInput")||Flag(manager,"isScrollRefresh")){
   VerifySnapshot();throw new IOException("Event support list is not ready");
  }
  ulong callback=P(manager,"callbackFunc");Object(callback,"CallbackFunc");
  if(P(callback,"m_target")!=root||N(manager,"questId")!=questId||N(manager,"questPhase")!=phase)
   throw new IOException("Event support belongs to another quest or phase");
  VerifySnapshot();return new EventSupportLocator{Root=root,Manager=manager};
 }
 public ulong ReadEventBattleEnvironment(){
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.Scene!="BattleRootComponent")throw new IOException("Event battle environment is not ready");
  ulong data=P(scene.SceneRoot,"data");
  if(data==0){VerifySnapshot();throw new IOException("Event battle environment is not ready");}
  Object(data,"BattleData");Live(data);
  ulong environment=P(data,"<FieldEnvData>k__BackingField");
  if(environment==0){VerifySnapshot();throw new IOException("Event battle environment is not ready");}
  Object(environment,"BattleFieldEnvironmentData");
  ulong owner=P(environment,"<Data>k__BackingField");VerifySnapshot();
  if(owner==0)throw new IOException("Event battle environment is not ready");
  if(owner!=data)throw new IOException("Event battle environment belongs to another scene");
  return environment;
 }
 public EventSetup ReadEventBattleIdentity(ulong[] candidates){
  var quest=ReadBattleQuest(candidates);ulong phase=P(quest.Data,"questphase_ent");Object(phase,"QuestPhaseEntity");
  var result=new EventSetup{QuestId=N(phase,"questId"),Phase=N(phase,"phase"),Root=quest.SceneRoot,Setup=quest.Data};
  if(result.QuestId!=quest.QuestId||result.Phase<1||result.Phase>100)throw new IOException("Event battle phase disagrees with its quest");
  VerifySnapshot();return result;
 }
 public EventSetup ReadEventSetup(){
  observed.Clear();classes.Clear();offsets.Clear();ulong scene=Singleton(sceneClass);
  if(Flag(scene,"isBusySceneChange"))throw new IOException("Event party scene is changing");
  ulong root=P(scene,"targetRoot");Object(root,"PartyOrganizationRootComponent");Live(root);
  ulong setup=P(root,"battleSetupInfo");Object(setup,"BattleSetupInfo");
  var result=new EventSetup{QuestId=N(setup,"questId"),Phase=N(setup,"questPhase"),Root=root,Setup=setup};
  if(result.QuestId<=0||result.Phase<1||result.Phase>100)throw new IOException("Invalid event party quest");
  VerifySnapshot();return result;
 }
 public EventSetup ReadEventFormation(){
  var setup=ReadEventSetup();ulong menu=P(setup.Root,"partyOrganizationMenu");Object(menu,"PartyOrganizationMenu");Live(menu);
  if(N(menu,"state")!=2||P(menu,"callbackFunc")==0||P(menu,"setupInfo")!=P(setup.Root,"setupInfo"))throw new IOException("Event formation is not awaiting confirmation");
  ulong button=P(menu,"partyDecideButton");Object(button,"UICommonButton");Live(button);
  if(N(button,"mState")==3)throw new IOException("Event formation decide button is disabled");
  var clicks=List(P(button,"onClick"),8);if(clicks.Length!=1)throw new IOException("Event formation decide callback is ambiguous");
  Object(clicks[0],"EventDelegate");
  if(P(clicks[0],"mTarget")!=menu||String(P(clicks[0],"mMethodName"))!="OnClickDecide")throw new IOException("Foreign event formation decide callback");
  VerifySnapshot();return setup;
 }
 public sealed class EventStory {
  public bool Active,WaitingForText,Choosing;public ulong Manager,Message,Callback,SceneRoot,Dialog,Panel,TouchSurface;public int QuestId,Phase,Index,State,PanelDepth;
 }
 int EventScriptNumber(ulong manager,string field){
  var c=Object(manager,"ScriptManager");var f=c.Fields.Single(x=>x.Name==field);
  // These quest identifiers are static in ScriptManager. The field type's
  // attributes are live IL2CPP metadata, independent of the instance offsets.
  if(c.StaticFields==0||f.Type==0||(BitConverter.ToUInt16(R(f.Type+8,2),0)&0x10)==0)
   throw new IOException("Story quest field is not static: "+field);
  return I(c.StaticFields+(ulong)f.Offset);
 }
 public EventStory ReadEventStory(ulong scriptClass){
  observed.Clear();classes.Clear();offsets.Clear();ulong scene=Singleton(sceneClass);
  if(Flag(scene,"isBusySceneChange"))throw new IOException("Story scene is changing");
  var result=new EventStory{Manager=Singleton(scriptClass),SceneRoot=P(scene,"targetRoot")};
  result.Callback=P(result.Manager,"callbackFunc");if(result.Callback==0){VerifySnapshot();return result;}
  result.Active=true;result.QuestId=EventScriptNumber(result.Manager,"questId");result.Phase=EventScriptNumber(result.Manager,"questPhase");
  result.Index=N(result.Manager,"executeIndex");result.State=N(result.Manager,"state");
  ulong dialog=P(result.Manager,"selectDialog");Object(dialog,"ScriptSelectDialog");Live(dialog);result.Dialog=dialog;result.Choosing=Flag(dialog,"isOpen");
  result.Message=P(result.Manager,"messageManager");Object(result.Message);Live(result.Message);
  Object(result.SceneRoot);Live(result.SceneRoot);
  result.TouchSurface=P(result.Manager,"touchFullScreen");Object(result.TouchSurface,"GameObject");Live(result.TouchSurface);
  result.Panel=P(result.Message,"rootPanel");Object(result.Panel,"UIPanel");Live(result.Panel);result.PanelDepth=N(result.Panel,"mDepth");
  // isBackLog enables the log feature; it is true during an ordinary waiting
  // message. Visible overlays are checked separately before story input.
  result.WaitingForText=!result.Choosing&&Flag(result.Message,"isWaitNextTouchRequest")&&!Flag(result.Message,"isBusy")&&
   !Flag(result.Message,"isForcedDisableTurnPage")&&!Flag(result.Manager,"isCancelInput")&&Float(At(result.Panel,"mAlpha"))>=0.98f;
  if(result.QuestId<=0||result.Phase<0||result.Phase>100||result.Index<0)throw new IOException("Invalid active story identity");
  VerifySnapshot();return result;
 }
 public Widget ReadEventSkipConfirmation(ulong scriptClass){
  var story=ReadEventStory(scriptClass);if(!story.Active)return null;
  ulong dialog=P(story.Manager,"skipConfirmDialog");Object(dialog,"ScriptSkipDialog");Live(dialog);
  if(!Flag(dialog,"isButtonEnable")){VerifySnapshot();return null;}
  if(P(dialog,"clickFunc")==0)throw new IOException("Story skip confirmation callback is unavailable");
  ulong label=P(dialog,"buttonDecideLabel");Object(label,"UILabel");Live(label);
  ulong panel=P(label,"panel");Object(panel,"UIPanel");Live(panel);
  var result=ReadWidget(label,panel);VerifySnapshot();return result;
 }
 public sealed class EventChoice {public int Index;public string Text;public ulong Dialog,Manager,Row,View,Draw;public Widget Button;}
 public List<EventChoice> ReadEventChoices(ulong scriptClass){
  var story=ReadEventStory(scriptClass);if(!story.Active||!story.Choosing)throw new IOException("Story choices are not open");
  ulong manager=P(story.Dialog,"listViewManager");Object(manager,"ScriptSelectListViewManager");Live(manager);
  if(!Flag(manager,"isInput"))throw new IOException("Story choices are not awaiting input");
  if(P(story.Dialog,"callbackFunc")==0||P(manager,"clickFunc")==0)throw new IOException("Story choice callbacks are unavailable");
  var result=new List<EventChoice>();var draws=new HashSet<ulong>();int index=0;
  foreach(ulong row in List(P(manager,"itemList"),16)){
   Object(row);ulong view=P(row,"viewObject");if(view==0)throw new IOException("Story choice view is missing");
   Object(view,"ScriptSelectListViewObject");Live(view);
   if(Flag(view,"isBusy"))throw new IOException("Story choice view is still moving");
   if(P(view,"manager")!=manager||P(view,"linkItem")!=row)throw new IOException("Foreign story choice view");
   ulong draw=P(view,"itemDraw");Object(draw,"ScriptSelectListViewItemDraw");Live(draw);
   // This draw derives directly from MonoBehaviour and has no owner backlink.
   // Bind it through the live view's reciprocal row/manager links, require a
   // unique draw, and revalidate the captured view->draw pointer at the end.
   if(!draws.Add(draw))throw new IOException("Duplicate story choice draw");
   // Live choices route input through the manager. Per-row callbacks and
   // UIMessageButton.onClick can be empty; bind the actual button shared by
   // the view and its draw instead of treating those optional callbacks as ready.
   ulong input=P(view,"messageButton");Object(input,"UIMessageButton");Live(input);
   if(P(draw,"baseButton")!=input)throw new IOException("Foreign story choice button");
   ulong sprite=P(draw,"baseSprite");Object(sprite,"UISprite");ulong panel=P(sprite,"panel");
   if(panel==0)throw new IOException("Story choice panel is missing");Object(panel,"UIPanel");Live(panel);
   var choice=new EventChoice{Index=++index,Text=String(P(draw,"message")),Dialog=story.Dialog,Manager=manager,Row=row,View=view,Draw=draw,Button=ReadWidget(sprite,panel)};
   if(string.IsNullOrWhiteSpace(choice.Text)||choice.Button==null)throw new IOException("Story choice text or geometry is unavailable");
   result.Add(choice);
  }
  if(result.Count<1)throw new IOException("No story choices are available");VerifySnapshot();return result;
 }
}
