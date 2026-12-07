using System;
using System.IO;
using System.Linq;
public sealed partial class FgoFlowReader {
 public sealed class KingRaidStatus {public ulong Owner,Raid,Total;public int EventId,Day;public long Maximum,Damage,Remaining,DefeatedAt,StartedAt,EndedAt;public string Name;}
 public sealed class KingRaidSource {public ulong Owner,Map,War,Spot;public EventTerminal Terminal;public EventQuest Quest;public KingRaidStatus Raid;}
 public sealed class KingRaidPreparedSupport {public EventPartyRoute Party;public ulong Follower,Leader,User;public int Position,ServantId,Level,SupportDeckId;}
 public Widget ReadKingRaidBattleButton505(ulong env,string kind){
  var id=ReadEventBattleIdentity(new[]{env});if(id.QuestId!=94164234||id.Phase!=1)throw new IOException("Foreign king raid battle control");
  return ReadOwnedEventBattleButton(id,env,kind);
 }
 public Widget ReadEventMasterSkillButton(ulong env,int questId,int phase){
  var id=ReadEventBattleIdentity(new[]{env});
  if(id.QuestId!=questId||id.Phase!=phase)throw new IOException("Foreign event master control");
  return ReadOwnedEventBattleButton(id,env,"master");
 }
 Widget ReadOwnedEventBattleButton(EventSetup id,ulong env,string kind){
  supportedBattleLayout=false;if(uiRootClass==0)throw new IOException("Missing king raid UI root metadata");var rootClass=Class(uiRootClass);if(rootClass.Name!="UIRoot")throw new IOException("Foreign king raid UI root class");
  int constrained=0;foreach(ulong root in List(U(rootClass.StaticFields+(ulong)Field(rootClass,"list")),64)){Object(root,"UIRoot");Live(root);if(N(root,"scalingStyle")!=2)continue;if(N(root,"manualHeight")!=576||N(root,"minimumHeight")!=576||N(root,"maximumHeight")!=576)throw new IOException("Unsupported battle UI root height");constrained++;}
  if(constrained==0)throw new IOException("Missing constrained king raid UI root");supportedBattleLayout=true;
  ulong perf=P(env,"<Perf>k__BackingField");Object(perf,"BattlePerformance");Live(perf);if(P(perf,"data")!=id.Setup)throw new IOException("Foreign king raid performance");
  ulong sprite;
  if(kind=="back"){
   ulong command=P(perf,"commandPerf");Object(command,"BattlePerformanceCommandCard");Live(command);
   if(P(command,"Bdata")!=id.Setup||P(command,"perf")!=perf||!ReadEventCommandReadinessOwned(id,env,perf,command).Ready)throw new IOException("King raid hand cannot return to skills");
   ulong button=P(command,"backTacticalButton");Object(button,"UIButton");Live(button);sprite=P(button,"mSprite");
  }else if(kind=="master"){
   ulong status=P(perf,"statusPerf");Object(status,"BattlePerformanceStatus");Live(status);ulong master=P(status,"masterPerf");Object(master,"BattlePerformanceMaster");Live(master);
   if(P(master,"data")!=id.Setup||P(master,"perf")!=perf)throw new IOException("Foreign king raid master control");sprite=P(master,"skillBtnSp");
  }else throw new IOException("Unknown king raid battle control");
  Object(sprite,"UISprite");Live(sprite);var result=ReadWidget(sprite,P(sprite,"panel"));
  if(result==null||!result.FullyVisible||!result.GeometrySupportsInput||kind=="back"&&result.Text!="btn_battleback"||kind=="master"&&result.Text!="btn_master_skill")throw new IOException("King raid battle control is not visible");
  VerifySnapshot();return result;
 }
 public KingRaidPreparedSupport ReadKingRaidPreparedSupport505(ulong expectedFollower,ulong expectedLeader,ulong expectedUser,string source,int supportDeck){
  if(expectedFollower==0||expectedLeader==0||expectedUser==0||source!="userSvtLeaderHash"&&source!="eventUserSvtLeaderHash"&&source!="userSvtGrandHash")throw new IOException("Unbound king raid selected support");
  var party=ReadEventPartyRoute505(94164234,1);if(party.PartyNumber!=4||party.Restricted||!party.Ready)throw new IOException("King raid does not have ready unrestricted party4");
  var followers=party.Members.Where(x=>x.Position<3&&x.Follower).ToArray();if(followers.Length!=1)throw new IOException("King raid frontline support is ambiguous");
  ulong follower=P(followers[0].Row,"followerInfo");Object(follower,"FollowerInfo");
  if(follower!=expectedFollower||P(follower,"userId")!=expectedUser||N(follower,"npcFollowerSvtId")!=0||Flag(follower,"isMySvtOrNpc")||Flag(follower,"isFixedNpc"))throw new IOException("King raid support owner or NPC status changed");
  ulong array=P(follower,source);Object(array,"ServantLeaderInfo[]");if(U(array+16)!=0)throw new IOException("King raid support array is not a vector");var leaders=Vector(array,checked((int)U(array+24)),512);
  if(leaders.Count(x=>x==expectedLeader)!=1)throw new IOException("Selected king raid support leader is absent");
  ulong leader=expectedLeader;Object(leader,"ServantLeaderInfo");ulong svt=At(leader,"svtId");int id=I(svt)^I(svt+4),level=N(leader,"lv");
  if(P(leader,"userId")!=expectedUser||id!=700600||level!=120||N(leader,"classId")!=7||N(leader,"supportDeckId")!=supportDeck||N(leader,"npcFlag")!=0)throw new IOException("Prepared support is not selected friend Kintoki120");
  ulong definition=P(leader,"baseServantEntity");Object(definition,"ServantEntity");ulong at=At(definition,"id");if((I(at)^I(at+4))!=700600)throw new IOException("King raid support definition changed");
  var result=new KingRaidPreparedSupport{Party=party,Follower=follower,Leader=leader,User=expectedUser,Position=followers[0].Position,ServantId=id,Level=level,SupportDeckId=supportDeck};VerifySnapshot();return result;
 }
 long KingRaidLong(ulong row,string field){
  var c=Object(row);var f=c.Fields.Single(x=>x.Name==field);if(f.Type==0||R(f.Type+10,1)[0]!=10)throw new IOException("Unsupported king raid long field");return unchecked((long)U(At(row,field)));
 }
 public KingRaidStatus ReadKingRaidStatus505(){
  var ninth=ReadEventProgress(94164009);if(ninth.Phase!=1||ninth.ClearCount<1||ninth.Status!=0)throw new IOException("King raid requires the completed ninth main");
  var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("King raid user is ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId");if(owner==0||owner!=ninth.Owner)throw new IOException("King raid progress owner changed");
  var raids=Entities(Master("mstEventRaid","EventRaidMaster"),512).Where(a=>{Object(a,"EventRaidEntity");return N(a,"eventId")==80639&&N(a,"day")==7;}).ToArray();
  var totals=Entities(Master("totalEventRaid","TotalEventRaidMaster"),512).Where(a=>{Object(a,"TotalEventRaidEntity");return N(a,"eventId")==80639&&N(a,"day")==7;}).ToArray();
  if(raids.Length!=1||totals.Length!=1)throw new IOException("King raid master/status is ambiguous");ulong raid=raids[0],total=totals[0];
  string name=String(P(raid,"name"));long maximum=KingRaidLong(raid,"maxHp"),damage=KingRaidLong(total,"totalDamage"),defeated=KingRaidLong(total,"defeatedAt"),start=KingRaidLong(raid,"startedAt"),end=KingRaidLong(raid,"endedAt");
  if(name!="キンメガスラノッブ"||N(raid,"iconId")!=8063907||N(raid,"groupIndex")!=0||N(raid,"subGroupIndex")!=0||N(raid,"flag")!=0||N(raid,"finishQuestId")!=0||maximum<=0||maximum>1000000000||damage<0||damage>maximum||defeated<0||start<=0||end<=start)throw new IOException("Unsupported king raid status profile");
  var result=new KingRaidStatus{Owner=owner,Raid=raid,Total=total,EventId=80639,Day=7,Name=name,Maximum=maximum,Damage=damage,Remaining=maximum-damage,DefeatedAt=defeated,StartedAt=start,EndedAt=end};VerifySnapshot();return result;
 }
 public static void ValidateKingRaidQuest505(EventQuest q){
  if(q.QuestId!=94164234||q.WarId!=9208||q.Name!="キンメガスラノッブ ぷにぷに戦〔ねばねば級〕"||q.Phase<0||q.Phase>1||q.PhaseCount!=1||q.Type!=5||q.AfterClear!=3||q.TouchType!=1||q.DisplayType!=1||q.Flags!=33554444||q.ConsumeType!=1||q.Cost!=40)throw new IOException("Unsupported requested king raid quest");
 }
 public KingRaidSource ReadKingRaidSource505(){
  var status=ReadKingRaidStatus505();var t=ReadEventMapQuestList();if(t.WarId!=9208||t.EventId!=80639||!t.Terminal.InputEnabled||t.Quests.Count!=5)throw new IOException("Requested king raid board is not ready");
  string[] levels={"さらさら","とろとろ","ぬるぬる","ぺたぺた","ねばねば"};
  foreach(var q in t.Quests){int i=q.QuestId-94164230;if(i<0||i>4||q.Name!="キンメガスラノッブ ぷにぷに戦〔"+levels[i]+"級〕"||q.Type!=5||q.AfterClear!=3||q.Flags!=33554444||q.Cost!=40||q.ConsumeType!=1||q.TouchType!=1||q.DisplayType!=1)throw new IOException("Another raid or quest group is on the board");}
  var quest=t.Quests.Single(x=>x.QuestId==94164234);ValidateKingRaidQuest505(quest);
  if(quest.Row.View==0||quest.Row.Button==null||!quest.Row.Button.FullyVisible||!quest.Row.Button.GeometrySupportsInput)throw new IOException("Requested king raid row is not visible");
  ulong map=P(t.Terminal.ListRoot,"mTerminalMap"),war=P(map,"mWarInfo"),spot=P(quest.Row.Info,"<SpotInfo>k__BackingField");Object(map,"ScrTerminalMap");Object(war,"WarInfo");Object(spot,"SpotInfo");
  if(P(map,"terminalScene")!=t.Terminal.Root||N(map,"currentWarId")!=9208||N(map,"currentMapId")!=9209||N(war,"warId")!=9208||P(quest.Row.Info,"<WarInfo>k__BackingField")!=war||!List(P(spot,"questInfoList"),256).Contains(quest.Row.Info))throw new IOException("King raid row lost its current map owner");
  var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1||P(games[0],"userId")!=status.Owner)throw new IOException("King raid board owner changed");
  var result=new KingRaidSource{Owner=status.Owner,Map=map,War=war,Spot=spot,Terminal=t,Quest=quest,Raid=status};VerifySnapshot();return result;
 }
}
