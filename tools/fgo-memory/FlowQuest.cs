using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

public sealed partial class FgoFlowReader {
 public sealed class BattleQuest {public string Name;public int QuestId;public ulong Environment,Data,SceneRoot;}
 public sealed class BattleSupportEquip {public int Slot,Id,Level;}
 public sealed class BattleSupport {public BattleQuest Quest;public ulong Actor;public int ServantId;public List<BattleSupportEquip> Equipment=new();}
 public BattleSupport ReadBattleSupport(ulong[] candidates){
  var quest=ReadBattleQuest(candidates);var followers=new List<ulong>();
  foreach(ulong a in List(P(quest.Data,"player_datalist"),16)){
   Object(a,"BattleServantData");if(P(a,"<FieldEnvData>k__BackingField")!=quest.Environment)throw new IOException("Foreign party member");
   int type=N(a,"followerType");if(type==1||type==2)followers.Add(a);else if(type!=0)throw new IOException("Unsupported follower type");
  }
  if(followers.Count!=1)throw new IOException("Battle support is missing or ambiguous");
  ulong actor=followers[0],id=At(actor,"svtId");var result=new BattleSupport{Quest=quest,Actor=actor,ServantId=I(id)^I(id+4)};
  if(result.ServantId<=0)throw new IOException("Invalid battle support servant");
  ulong array=P(actor,"equipList");Object(array,"BattleUserServantData[]");int slot=0;
  foreach(ulong item in Vector(array,checked((int)U(array+24)),3)){
   slot++;if(item==0)continue;Object(item,"BattleUserServantData");ulong at=At(item,"svtId");int equipId=I(at)^I(at+4),level=N(item,"lv");
   if(equipId<=0||level<1||level>200)throw new IOException("Invalid support equipment");
   result.Equipment.Add(new BattleSupportEquip{Slot=slot,Id=equipId,Level=level});
  }
  VerifySnapshot();return result;
 }
 public BattleQuest ReadBattleQuest(ulong[] candidates){
  observed.Clear();classes.Clear();offsets.Clear();ulong owner=Singleton(sceneClass),scene=P(owner,"targetRoot");
  if(Flag(owner,"isBusySceneChange"))throw new IOException("Battle scene is changing");Object(scene,"BattleRootComponent");Live(scene);
  var matches=new List<BattleQuest>();
  foreach(ulong env in candidates.Distinct()){
   var structural=observed;observed=new();
   try{
    Object(env,"BattleFieldEnvironmentData");ulong data=P(env,"<Data>k__BackingField"),logic=P(env,"<Logic>k__BackingField"),perf=P(env,"<Perf>k__BackingField");
    Object(data,"BattleData");Object(logic,"BattleLogic");Object(perf,"BattlePerformance");Live(data);Live(logic);Live(perf);
    if(P(data,"<FieldEnvData>k__BackingField")!=env||P(logic,"data")!=data||P(perf,"data")!=data)throw new IOException("Foreign battle owner");
    ulong q=P(data,"quest_ent");Object(q,"QuestEntity");VerifySnapshot();
    matches.Add(new BattleQuest{Name=String(P(q,"name")),QuestId=N(q,"id"),Environment=env,Data=data,SceneRoot=scene});
    foreach(var kv in observed)structural[kv.Key]=kv.Value;
   }catch(Exception ex) when(ex.GetBaseException() is IOException){}
   finally{observed=structural;}
  }
  if(matches.Count!=1)throw new IOException("Current battle quest is missing or ambiguous");VerifySnapshot();return matches[0];
 }
 public int ReadPartyQuest(){
  observed.Clear();classes.Clear();offsets.Clear();ulong owner=Singleton(sceneClass);
  if(Flag(owner,"isBusySceneChange"))throw new IOException("Scene is changing");
  ulong root=P(owner,"targetRoot");Object(root,"PartyOrganizationRootComponent");Live(root);
  ulong info=P(root,"battleSetupInfo");Object(info,"BattleSetupInfo");
  int id=N(info,"questId");if(id<=0||N(info,"questPhase")!=1)throw new IOException("Unsupported prepared quest");
  VerifySnapshot();return id;
 }
 public sealed class QuestRow {
  public ulong Row,Info,Entity,View;public int QuestId,WarId;public string Name;public Widget Button;
 }
 public sealed class TerminalSnapshot {
  public string Status="matched",Source="host-memory",Fsm,SceneState,GrandName,GrandBanner;
  public ulong Root,ListRoot,Manager,GrandRoot;public int State,InputState,GrandWarId,GrandClassState,FolderWarId;
  public int GrandCategoryWarId;public GrandEntranceRow GrandEntrance;
  public bool InputEnabled;public Viewport Viewport;public List<QuestRow> Quests=new();
 }
 public sealed class GrandEntranceRow {
  public ulong Row,Info,Area,View,Draw;public int WarId,BoardType;public Widget Button;
 }
 public sealed class GrandClassRow {public int Index,WarId;public ulong Board,Info;public string Name;public Widget Button;}
 public sealed class GrandClassSnapshot {
  public ulong Root,Manager,GrandRoot;public int State,InputState,GrandWarId,CurrentIndex;
  public string Fsm="WaitInput",SceneState;public bool InputEnabled;public Viewport Viewport;
  public List<GrandClassRow> Classes=new();
 }
 public GrandClassSnapshot ReadGrandClasses(){
  var terminal=ReadTerminal();
  if(terminal.SceneState!="Idle"||terminal.GrandRoot==0||terminal.GrandClassState!=2||terminal.Quests.Count!=0)throw new IOException("Grand class selector is not open");
  ulong controller=P(terminal.GrandRoot,"classSelectController");Object(controller,"GrandQuestClassSelectController");Live(controller);
  if(P(controller,"rootComponent")!=terminal.GrandRoot)throw new IOException("Foreign grand class selector");
  var result=new GrandClassSnapshot{Root=terminal.Root,Manager=controller,GrandRoot=terminal.GrandRoot,GrandWarId=terminal.GrandWarId,SceneState=terminal.SceneState,State=N(controller,"currentState"),InputState=N(controller,"currentState"),CurrentIndex=N(controller,"currentMoveIdx")};
  result.InputEnabled=result.State==2&&!Flag(controller,"isDragging")&&!Flag(controller,"isTouchBoard")&&!Flag(controller,"onClickMove");
  result.Viewport=ReadScrollViewport(controller,P(controller,"folderBoardScrollView"));
  int index=0;foreach(ulong board in List(P(controller,"folderBoardList"),32)){
   Object(board,"GrandQuestFolderBoardComponent");Live(board);ulong info=P(board,"boardInfo");Object(info,"GrandQuestFolderBoardItem");
   var row=new GrandClassRow{Index=index++,Board=board,Info=info,Name=String(P(info,"<Name>k__BackingField")),WarId=N(info,"<WarId>k__BackingField")};
   if(row.WarId<=0||string.IsNullOrWhiteSpace(row.Name))throw new IOException("Invalid grand class identity");
   ulong label=P(board,"nameLabelBottom");Object(label,"UILabel");
   string expected=row.Name.Split('\n').Last();if(String(P(label,"mText"))!=expected)throw new IOException("Grand class label disagrees with source");
   ulong panel=P(label,"panel");if(panel!=0)row.Button=ReadWidget(label,panel);
   result.Classes.Add(row);
  }
  if(result.Classes.Count<2||result.CurrentIndex<0||result.CurrentIndex>=result.Classes.Count||result.Classes.Select(r=>r.WarId).Distinct().Count()!=result.Classes.Count||result.Classes.Select(r=>r.Name).Distinct().Count()!=result.Classes.Count)throw new IOException("Grand class list is missing or ambiguous");
  VerifySnapshot();return result;
 }
 internal static bool HiddenEventQuestLabel(string text,int warId,int touchType,int displayType,int questType,int afterClear){
  if(warId<8000||touchType!=0||displayType!=2)return false;
  return text=="フリークエスト"&&(questType==2||questType==5)&&afterClear==3||
   text=="メインクエスト"&&(questType==1||questType==5)&&(afterClear==1||afterClear==5);
 }
 internal static bool HiddenPointEventQuestLabel(string text,string name,int warId,int touchType,int displayType,int questType,int afterClear){
  if(warId!=9208||touchType!=0||displayType!=2||questType!=1||afterClear!=1||string.IsNullOrEmpty(name))return false;
  int space=name.IndexOf(' ');if(space<=0)return false;string chapter=name.Substring(0,space);
  return System.Text.RegularExpressions.Regex.IsMatch(chapter,@"^第[１-９][０-９]?話$")&&text=="メインクエスト "+chapter;
 }
 internal static bool HiddenPointEventUnnamedMainLabel(string text,string name,int questId,int warId,int touchType,int displayType,int questType,int afterClear,int phase,int count,ulong flags){
  // This unreleased chapter's canonical title is an empty string. It is a
  // read-only locked row, never a selectable quest or a title substitution
  // for arbitrary unnamed rows.
  bool chapter=(questId==94164006&&count==2&&text=="メインクエスト 第６話")||(questId==94164009&&count==1&&text=="メインクエスト 第９話");
  return chapter&&warId==9208&&touchType==0&&displayType==2&&questType==1&&afterClear==1&&phase==0&&flags==2&&name=="";
 }
 public TerminalSnapshot ReadTerminal(bool allowHiddenEventLabels=false){
  observed.Clear();classes.Clear();offsets.Clear();ulong owner=Singleton(sceneClass);
  if(Flag(owner,"isBusySceneChange"))throw new IOException("Scene is changing");
  ulong root=P(owner,"targetRoot");Object(root,"TerminalSceneComponent");Live(root);
  ulong maker=P(root,"myFSM"),fsm=P(maker,"fsm");Object(maker,"PlayMakerFSM");Object(fsm,"Fsm");
  if(P(fsm,"owner")!=maker)throw new IOException("Foreign terminal FSM");
  var result=new TerminalSnapshot{Root=root,SceneState=String(P(fsm,"activeStateName"))};
  result.ListRoot=P(root,"mTerminalList");Object(result.ListRoot,"ScrTerminalListTop");Live(result.ListRoot);
  if(P(result.ListRoot,"mTerminalScene")!=root)throw new IOException("Foreign terminal list");
  ulong folder=P(result.ListRoot,"showingFolderWar");
  if(folder!=0){Object(folder,"CaldeaFolderInfo");result.FolderWarId=N(folder,"warId");if(result.FolderWarId<=0)throw new IOException("Invalid terminal folder");}
  result.Manager=P(result.ListRoot,"mQuestBoardListViewManager");Object(result.Manager,"QuestBoardListViewManager");Live(result.Manager);
  if(P(result.Manager,"mTerminalScene")!=root||P(result.Manager,"mTerminalList")!=result.ListRoot)throw new IOException("Foreign quest board");
  ulong questItems=P(result.Manager,"itemList");
  result.InputEnabled=questItems!=0&&Flag(result.Manager,"isInput")&&result.SceneState=="Idle";
  result.Fsm=result.InputEnabled?"WaitInput":result.SceneState;
  // The home list is hidden while the grand-class lobby owns input.
  // Only an enabled list can authorize scrolling or needs a usable viewport.
  if(result.InputEnabled)result.Viewport=ReadViewport(result.Manager);
  foreach(ulong row in questItems==0?Array.Empty<ulong>():List(questItems,2048)){
   Object(row,"QuestBoardListViewItem");ulong info=P(row,"<quest_info>k__BackingField");if(info==0)continue;Object(info,"QuestInfo");
   ulong entity=P(info,"questEnt");if(entity==0)continue;Object(entity,"QuestEntity");
   var q=new QuestRow{Row=row,Info=info,Entity=entity,QuestId=N(info,"questId"),WarId=N(info,"warId"),Name=String(P(entity,"name")),View=P(row,"viewObject")};
   if(q.QuestId!=N(entity,"id"))throw new IOException("Quest identity disagreement");
   if(q.View!=0){
    Object(q.View,"QuestBoardListViewObject");Live(q.View);
    if(P(q.View,"manager")!=result.Manager||P(q.View,"linkItem")!=row)throw new IOException("Recycled quest row");
    ulong draw=P(q.View,"itemDraw");Object(draw,"QuestBoardListViewItemDraw");Live(draw);
    if(P(draw,"mListViewObject")!=q.View)throw new IOException("Foreign quest draw");
    ulong label=P(draw,"mTitleNameLb");Object(label,"UILabel");
    string text=String(P(label,"mText"));
    bool hidden=text!=q.Name&&allowHiddenEventLabels&&(HiddenEventQuestLabel(text,q.WarId,N(info,"touchType"),N(info,"dispType"),N(entity,"type"),N(entity,"afterClear"))||HiddenPointEventQuestLabel(text,q.Name,q.WarId,N(info,"touchType"),N(info,"dispType"),N(entity,"type"),N(entity,"afterClear"))||HiddenPointEventUnnamedMainLabel(text,q.Name,q.QuestId,q.WarId,N(info,"touchType"),N(info,"dispType"),N(entity,"type"),N(entity,"afterClear"),N(info,"questPhase"),N(info,"phaseCount"),U(At(entity,"flag"))));
    if(text!=q.Name&&!hidden)throw new IOException("Quest label disagrees with source");
    ulong panel=P(label,"panel");if(panel!=0&&!hidden)q.Button=ReadWidget(label,panel);
   }
   result.Quests.Add(q);
  }
  result.GrandRoot=P(result.ListRoot,"grandQuestRootComponent");
  if(result.GrandRoot!=0){
   Object(result.GrandRoot,"GrandQuestRootComponent");Live(result.GrandRoot);
   ulong grandScene=P(result.GrandRoot,"mTerminalScene"),grandList=P(result.GrandRoot,"mTerminalListTop");
   // The terminal instantiates this component before the lobby has ever opened.
   // Both owner links are null until initialization; it cannot authorize lobby input.
   if(grandScene==0&&grandList==0){result.GrandRoot=0;}
   else {
   if(grandScene!=root||grandList!=result.ListRoot)throw new IOException("Foreign grand quest root");
   ulong controller=P(result.GrandRoot,"classSelectController");Object(controller,"GrandQuestClassSelectController");Live(controller);
   if(P(controller,"rootComponent")!=result.GrandRoot)throw new IOException("Foreign grand class controller");
   result.GrandClassState=N(controller,"currentState");ulong board=P(controller,"currentFolderBoard");
   if(board!=0){Object(board,"GrandQuestFolderBoardComponent");ulong info=P(board,"boardInfo");Object(info,"GrandQuestFolderBoardItem");result.GrandName=String(P(info,"<Name>k__BackingField"));result.GrandWarId=N(info,"<WarId>k__BackingField");}
   }
  }
  // This semantic sprite key is resolved through the live war master, not a
  // picture match or the banner's saved screen position.
  var wars=Entities(Master("mstWar","WarMaster"),20000).Where(a=>String(P(a,"name"))=="冠位戴冠戦").ToArray();
  if(wars.Length!=1)throw new IOException("Ambiguous grand quest category");
  result.GrandBanner="chaldea_category_"+N(wars[0],"bannerId");
  result.GrandCategoryWarId=N(wars[0],"id");
  // Campaigns replace the drawn sprite without updating WarEntity.bannerId.
  // Resolve the live category row by its war ID, then follow its owned draw.
  // A matching sprite elsewhere in the terminal cannot authorize this entrance.
  if(result.InputEnabled&&result.FolderWarId==0&&result.Quests.Count==0){
   if(result.GrandCategoryWarId<=0)throw new IOException("Invalid grand category war ID");
   foreach(ulong row in List(questItems,2048)){
    Object(row,"QuestBoardListViewItem");ulong info=P(row,"<quest_info>k__BackingField");if(info==0)continue;Object(info,"QuestInfo");
    ulong area=P(info,"<AreaBoardInfo>k__BackingField");if(area==0)continue;Object(area,"AreaBoardInfo");
    if(N(area,"warId")!=result.GrandCategoryWarId)continue;
    if(result.GrandEntrance!=null)throw new IOException("Ambiguous owned grand category row");
    var entry=new GrandEntranceRow{Row=row,Info=info,Area=area,WarId=N(area,"warId"),BoardType=N(area,"questBoardType"),View=P(row,"viewObject")};
    if(entry.BoardType!=8)throw new IOException("Unsupported grand category board type");
    if(entry.View!=0){
     Object(entry.View,"QuestBoardListViewObject");Live(entry.View);
     if(P(entry.View,"manager")!=result.Manager||P(entry.View,"linkItem")!=row)throw new IOException("Recycled grand category row");
     entry.Draw=P(entry.View,"itemDraw");Object(entry.Draw,"QuestBoardListViewItemDraw");Live(entry.Draw);
     if(P(entry.Draw,"mListViewObject")!=entry.View)throw new IOException("Foreign grand category draw");
     ulong sprite=P(entry.Draw,"mcBaseP");Object(sprite,"UISprite");Live(sprite);
     string spriteName=String(P(sprite,"mSpriteName"));
     if(!System.Text.RegularExpressions.Regex.IsMatch(spriteName??"",@"^chaldea_category_[0-9]+$"))throw new IOException("Unsupported owned grand category sprite");
     ulong panel=P(sprite,"panel");
     if(panel!=0){if(panel!=result.Viewport.Panel)throw new IOException("Grand category sprite has a foreign panel");entry.Button=ReadWidget(sprite,panel);}
    }
    result.GrandEntrance=entry;
   }
  }
  VerifySnapshot();return result;
 }
 public sealed class QuestApCost {
  public ulong Root,Manager,Info,Entity;public int QuestId,WarId,Cost;public string Name;
 }
 public QuestApCost ReadGrandQuestApCost(int questId){
  var terminal=ReadTerminal();var rows=terminal.Quests.Where(q=>q.QuestId==questId).ToArray();
  if(rows.Length!=1||terminal.GrandWarId!=rows[0].WarId||terminal.FolderWarId!=rows[0].WarId)throw new IOException("AP recovery quest is not in the current grand folder");
  var row=rows[0];if(row.View==0||row.Button==null)throw new IOException("AP recovery quest row is unavailable");
  ulong draw=P(row.View,"itemDraw"),label=P(draw,"mCostLb1"),icon=P(draw,"mCostApSp");
  Object(label,"UILabel");Object(icon,"UISprite");ulong panel=row.Button.Panel;
  if(P(label,"panel")!=panel||P(icon,"panel")!=panel)throw new IOException("Foreign quest AP cost panel");
  var value=ReadWidget(label,panel);var apIcon=ReadWidget(icon,panel);
  if(value==null||apIcon==null||!value.CenterVisible||!apIcon.CenterVisible||apIcon.Text!="questboard_ap_"+questId||N(row.Entity,"consumeType")!=1)throw new IOException("Quest cost is not verified AP");
  string plain=System.Text.RegularExpressions.Regex.Replace(value.Text??"",@"\[(?:[0-9a-fA-F]{6}|-)\]","");
  if(!int.TryParse(plain,out int cost)||cost<=0)throw new IOException("Invalid quest AP cost");
  var result=new QuestApCost{Root=terminal.Root,Manager=terminal.Manager,Info=row.Info,Entity=row.Entity,QuestId=row.QuestId,WarId=row.WarId,Name=row.Name,Cost=cost};
  VerifySnapshot();return result;
 }
}
