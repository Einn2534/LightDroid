using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
public sealed partial class FgoFlowReader {
 public sealed class MissionMapReturn {public ulong Root,ListRoot,Map,Title,Control,Owner;public Widget Button;}
 ulong EventMapReturnUser(){var users=Entities(Master("userGame","UserGameMaster"),2);if(users.Length!=1)throw new IOException("Map return user ambiguous");Object(users[0],"UserGameEntity");ulong owner=P(users[0],"userId");if(owner==0)throw new IOException("Map return user missing");return owner;}
 public bool ReadEventMapListReturned(int warId,int eventId,ulong root,ulong list,ulong expectedMap,ulong owner){
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();if(scene.SceneChanging){VerifySnapshot();return false;}
  if(scene.Scene!="TerminalSceneComponent"||scene.SceneRoot!=root||P(root,"mTerminalList")!=list)throw new IOException("List return changed its terminal owner");Object(list,"ScrTerminalListTop");Live(list);ulong mapObject=P(list,"mTerminalMap");Object(mapObject,"ScrTerminalMap");Live(mapObject);
  if(mapObject!=expectedMap||P(list,"mTerminalScene")!=root||P(mapObject,"terminalScene")!=root||N(mapObject,"currentWarId")!=warId||owner==0||EventMapReturnUser()!=owner)throw new IOException("List return changed its map or user");
  ulong board=P(list,"mQuestBoardListViewManager");Object(board,"QuestBoardListViewManager");Live(board);if(P(board,"mTerminalList")!=list||P(board,"mTerminalScene")!=root)throw new IOException("Foreign returning quest board");
  // A shrinking list can temporarily have no viewport. Wait on its owned
  // input/FSM header before asking the strict geometry reader to inspect it.
  ulong maker=P(mapObject,"targetFsm");Object(maker,"PlayMakerFSM");Live(maker);ulong fsm=P(maker,"fsm");Object(fsm,"Fsm");if(P(fsm,"owner")!=maker)throw new IOException("Foreign returning map FSM");
  if(Flag(board,"isInput")||String(P(fsm,"activeStateName"))!="Map Touch Enable"){VerifySnapshot();return false;}
  var map=ReadEventMap(warId);if(map.EventId!=eventId||map.Root!=root||map.ListRoot!=list||map.Map!=expectedMap||owner==0||EventMapReturnUser()!=owner)throw new IOException("List returned to another map or user");bool ready=map.InputEnabled&&!map.ListInputEnabled;VerifySnapshot();return ready;
 }
 public MissionMapReturn ReadEventMissionMapReturn(int warId,int eventId){
  var map=ReadEventMap(warId);if(map.EventId!=eventId||!map.ListInputEnabled||map.State!="Map Touch Disable")throw new IOException("Mission route has no owned quest list");
  ulong title=P(map.ListRoot,"mTitleInfo");Object(title,"TitleInfoControl");Live(title);ulong control=P(title,"backBtnButton");Object(control,"UIButton");Live(control);ulong sprite=P(title,"backBtnBgSprite");Object(sprite,"UISprite");Live(sprite);
  if(P(control,"mWidget")!=sprite||P(control,"mSprite")!=sprite||!Flag(control,"mInitDone")||N(control,"mState")!=0||List(P(control,"onClick"),8).Length!=0)throw new IOException("Mission route return control changed");
  var button=ReadWidget(sprite,P(sprite,"panel"));if(button==null||button.Text!="icon_return_bg"||!button.FullyVisible||!button.CenterVisible||!button.GeometrySupportsInput)throw new IOException("Mission route return is not visible");
  ulong owner=EventMapReturnUser();VerifySnapshot();return new MissionMapReturn{Root=map.Root,ListRoot=map.ListRoot,Map=map.Map,Title=title,Control=control,Owner=owner,Button=button};
 }
 public RequiredMissionObjective ReadEventFemaleMissionObjective(int warId,int eventId){
  observed.Clear();classes.Clear();offsets.Clear();if(warId!=9206||eventId!=80632)throw new IOException("Unsupported female mission event");
  ulong conditions=MissionDictionaryValue(P(Master("mstEventMissionCondition","EventMissionConditionMaster"),"missionIdToEventMissionConditionEntityListDictionary"),80632004,null,"List`1");var rows=List(conditions,8);if(rows.Length!=3)throw new IOException("Female mission condition count changed");
  ulong condition=0;var seen=new HashSet<int>();foreach(ulong row in rows){Object(row,"EventMissionConditionEntity");int id=N(row,"id");if(!seen.Add(id)||N(row,"missionId")!=80632004||N(row,"missionTargetId")!=eventId||N(row,"condGroup")!=1||N(row,"flag")!=0)throw new IOException("Foreign female mission condition");
   if(id==80632007){if(N(row,"missionProgressType")!=2||N(row,"condType")!=12||N(row,"targetNum")!=1792054800)throw new IOException("Female mission opening date changed");MissionTargets(row,"targetIds",0);}
   else if(id==80632008){if(N(row,"missionProgressType")!=3||N(row,"condType")!=1||N(row,"targetNum")!=1)throw new IOException("Female mission release quest changed");MissionTargets(row,"targetIds",94163000);}
   else if(id==80632009){if(N(row,"missionProgressType")!=4||N(row,"condType")!=22||N(row,"targetNum")!=20)throw new IOException("Female mission objective changed");MissionTargets(row,"targetIds",80632002);condition=row;}
   else throw new IOException("Unknown female mission condition");
  }
  if(condition==0)throw new IOException("Female mission objective missing");ulong detail=ReadRequiredMissionDetail(Master("mstEventMissionConditionDetail","EventMissionCondDetailMaster"),80632002);
  if(N(detail,"id")!=80632002||N(detail,"missionTargetId")!=eventId||N(detail,"missionCondType")!=2||N(detail,"logicType")!=1||N(detail,"conditionLinkType")!=2)throw new IOException("Female mission detail changed");MissionTargets(detail,"targetIds",2);MissionTargets(detail,"targetEventIds",eventId);MissionTargets(detail,"addTargetIds");MissionTargets(detail,"targetQuestIndividualities");
  ulong qm=Master("mstQuest","QuestMaster"),quest=MissionDictionaryValue(P(qm,"_lookup"),null,"94162803","QuestEntity"),gate=MissionDictionaryValue(P(qm,"_lookup"),null,"94162305","QuestEntity");
  if(N(quest,"id")!=94162803||N(quest,"spotId")!=920601||N(quest,"type")!=5||N(quest,"afterClear")!=3||N(quest,"consumeType")!=1||N(quest,"actConsume")!=40||(U(At(quest,"flag"))&16396)!=0||N(gate,"id")!=94162305||N(gate,"type")!=1||N(gate,"afterClear")!=1||N(gate,"spotId")!=920602)throw new IOException("Female mission quest source changed");
  ulong spot=MissionDictionaryValue(P(Master("mstSpot","SpotMaster"),"_lookup"),null,"920601","SpotEntity");if(N(spot,"id")!=920601||N(spot,"warId")!=warId||N(spot,"mapId")!=9206||String(P(spot,"name"))!="吉原")throw new IOException("Female mission spot source changed");
  var enemies=new SortedDictionary<int,string>();foreach(ulong enemy in Entities(Master("viewEnemy","ViewEnemyMaster"),6000)){Object(enemy,"ViewEnemyEntity");if(N(enemy,"questId")!=94162803)continue;int id=N(enemy,"enemyId"),svt=N(enemy,"svtId");var ids=MissionIntArray(enemy,"missionIds");if(id<1||id>3||enemies.ContainsKey(id)||N(enemy,"impossibleKill")!=0||!ids.Contains(80632004)||(id==1?svt!=9941800:svt!=9941790))throw new IOException("Female mission enemy preview disagrees");enemies[id]=svt+"/"+string.Join(",",ids);}
  if(enemies.Count!=3)throw new IOException("Female mission has no complete supported enemy preview");
  var users=Entities(Master("userGame","UserGameMaster"),2);if(users.Length!=1)throw new IOException("Female mission user ambiguous");Object(users[0],"UserGameEntity");ulong owner=P(users[0],"userId");if(owner==0)throw new IOException("Female mission user missing");
  var result=new RequiredMissionObjective{Owner=owner,WarId=warId,EventId=eventId,MissionId=80632004,ConditionId=80632009,DetailId=80632002,QuestId=94162803,SpotId=920601,Target=20,Count=-1,Condition=condition,Detail=detail,QuestEntity=quest,SpotEntity=spot,GateQuestId=94162305,GateEntity=gate,EnemySourceSignature=string.Join(";",enemies.Select(e=>e.Key+"/"+e.Value))};
  foreach(ulong user in Entities(Master("userEventMissionConditionDetail","UserEventMissionCondDetailMaster"),10000)){Object(user,"UserEventMissionCondDetailEntity");if(P(user,"userId")!=owner)throw new IOException("Foreign female mission counter owner");if(N(user,"missionTargetId")!=eventId||N(user,"conditionDetailId")!=80632002)continue;if(result.CounterPresent)throw new IOException("Duplicate female mission counter");var field=Object(user).Fields.Single(f=>f.Name=="progressNum");if(R(field.Type+10,1)[0]!=10)throw new IOException("Unsupported female mission counter scalar");long n=BitConverter.ToInt64(R(At(user,"progressNum"),8),0);if(n<0||n>int.MaxValue)throw new IOException("Invalid female mission counter");result.Count=(int)n;result.CounterPresent=true;result.UserCounter=user;}
  if(!result.CounterPresent)throw new IOException("Female mission counter missing");VerifySnapshot();return result;
 }
 public RequiredMissionObjective ReadEventMaleMissionObjective(int warId,int eventId){
  observed.Clear();classes.Clear();offsets.Clear();if(warId!=9206||eventId!=80632)throw new IOException("Unsupported male mission event");
  ulong conditions=MissionDictionaryValue(P(Master("mstEventMissionCondition","EventMissionConditionMaster"),"missionIdToEventMissionConditionEntityListDictionary"),80632006,null,"List`1");var rows=List(conditions,8);if(rows.Length!=3)throw new IOException("Male mission condition count changed");
  ulong condition=0;var seen=new HashSet<int>();foreach(ulong row in rows){Object(row,"EventMissionConditionEntity");int id=N(row,"id");if(!seen.Add(id)||N(row,"missionId")!=80632006||N(row,"missionTargetId")!=eventId||N(row,"condGroup")!=1||N(row,"flag")!=0)throw new IOException("Foreign male mission condition");
   if(id==80632013){if(N(row,"missionProgressType")!=2||N(row,"condType")!=12||N(row,"targetNum")!=1792141200)throw new IOException("Male mission opening date changed");MissionTargets(row,"targetIds",0);}
   else if(id==80632014){if(N(row,"missionProgressType")!=3||N(row,"condType")!=1||N(row,"targetNum")!=1)throw new IOException("Male mission release quest changed");MissionTargets(row,"targetIds",94163004);}
   else if(id==80632015){if(N(row,"missionProgressType")!=4||N(row,"condType")!=22||N(row,"targetNum")!=4)throw new IOException("Male mission objective changed");MissionTargets(row,"targetIds",80632026);condition=row;}
   else throw new IOException("Unknown male mission condition");
  }
  if(condition==0)throw new IOException("Male mission objective missing");ulong detail=ReadRequiredMissionDetail(Master("mstEventMissionConditionDetail","EventMissionCondDetailMaster"),80632026);
  if(N(detail,"id")!=80632026||N(detail,"missionTargetId")!=eventId||N(detail,"missionCondType")!=13||N(detail,"logicType")!=1||N(detail,"conditionLinkType")!=2)throw new IOException("Male servant mission detail changed");MissionTargets(detail,"targetIds",1,1000);MissionTargets(detail,"targetEventIds",eventId);MissionTargets(detail,"addTargetIds");MissionTargets(detail,"targetQuestIndividualities");
  ulong qm=Master("mstQuest","QuestMaster"),quest=MissionDictionaryValue(P(qm,"_lookup"),null,"94162804","QuestEntity"),gate=MissionDictionaryValue(P(qm,"_lookup"),null,"94162307","QuestEntity");
  if(N(quest,"id")!=94162804||N(quest,"spotId")!=920603||N(quest,"type")!=5||N(quest,"afterClear")!=3||N(quest,"consumeType")!=1||N(quest,"actConsume")!=40||(U(At(quest,"flag"))&16396)!=0||N(gate,"id")!=94162307||N(gate,"type")!=1||N(gate,"afterClear")!=1||N(gate,"spotId")!=920600)throw new IOException("Male mission quest source changed");
  ulong spot=MissionDictionaryValue(P(Master("mstSpot","SpotMaster"),"_lookup"),null,"920603","SpotEntity");if(N(spot,"id")!=920603||N(spot,"warId")!=warId||N(spot,"mapId")!=9206||String(P(spot,"name"))!="増上寺")throw new IOException("Male mission spot source changed");
  var enemies=new SortedDictionary<int,string>();int[] servants={502100,9941780,9941770,9941770};foreach(ulong enemy in Entities(Master("viewEnemy","ViewEnemyMaster"),6000)){Object(enemy,"ViewEnemyEntity");if(N(enemy,"questId")!=94162804)continue;int id=N(enemy,"enemyId"),svt=N(enemy,"svtId");var ids=MissionIntArray(enemy,"missionIds");if(id<1||id>4||enemies.ContainsKey(id)||svt!=servants[id-1]||N(enemy,"impossibleKill")!=0||ids.Contains(80632006)!=(id==1))throw new IOException("Male mission eligible servant preview changed");enemies[id]=svt+"/"+string.Join(",",ids);}
  if(enemies.Count!=4)throw new IOException("Male mission enemy preview incomplete");
  var users=Entities(Master("userGame","UserGameMaster"),2);if(users.Length!=1)throw new IOException("Male mission user ambiguous");Object(users[0],"UserGameEntity");ulong owner=P(users[0],"userId");if(owner==0)throw new IOException("Male mission user missing");
  var result=new RequiredMissionObjective{Owner=owner,WarId=warId,EventId=eventId,MissionId=80632006,ConditionId=80632015,DetailId=80632026,QuestId=94162804,SpotId=920603,Target=4,Count=-1,Condition=condition,Detail=detail,QuestEntity=quest,SpotEntity=spot,GateQuestId=94162307,GateEntity=gate,EnemySourceSignature=string.Join(";",enemies.Select(e=>e.Key+"/"+e.Value))};
  foreach(ulong user in Entities(Master("userEventMissionConditionDetail","UserEventMissionCondDetailMaster"),10000)){Object(user,"UserEventMissionCondDetailEntity");if(P(user,"userId")!=owner)throw new IOException("Foreign male mission counter owner");if(N(user,"missionTargetId")!=eventId||N(user,"conditionDetailId")!=80632026)continue;if(result.CounterPresent)throw new IOException("Duplicate male mission counter");var field=Object(user).Fields.Single(f=>f.Name=="progressNum");if(R(field.Type+10,1)[0]!=10)throw new IOException("Unsupported male mission counter scalar");long n=BitConverter.ToInt64(R(At(user,"progressNum"),8),0);if(n<0||n>int.MaxValue)throw new IOException("Invalid male mission counter");result.Count=(int)n;result.CounterPresent=true;result.UserCounter=user;}
  if(!result.CounterPresent)throw new IOException("Male mission counter missing");VerifySnapshot();return result;
 }
}

