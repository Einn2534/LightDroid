using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
public sealed partial class FgoFlowReader {
 public EventQuest ReadEventMachineMissionMapGate(){
  var terminal=ReadEventMapQuestList();if(terminal.WarId!=9206||terminal.EventId!=80632)throw new IOException("Foreign machine gate event");ulong map=P(terminal.Terminal.ListRoot,"mTerminalMap");Object(map,"ScrTerminalMap");Live(map);
  ulong info=P(map,"mMapInfo"),war=P(map,"mWarInfo");Object(info,"MapInfo");Object(war,"WarInfo");
  if(N(map,"currentMapId")!=9206||N(info,"warId")!=9206||N(info,"mapId")!=9206||N(war,"warId")!=9206||P(war,"mine")!=P(map,"mWarEnt")||!List(P(war,"mapInfoList"),256).Contains(info))throw new IOException("Foreign machine gate map");
  ulong spot=0,quest=0;foreach(ulong s in List(P(info,"spotInfoList"),2048)){Object(s,"SpotInfo");if(N(s,"spotId")!=920603)continue;if(spot!=0)throw new IOException("Duplicate machine gate spot");spot=s;}
  Object(spot,"SpotInfo");ulong se=P(spot,"mine");Object(se,"SpotEntity");if(N(se,"id")!=920603||N(se,"warId")!=9206||N(se,"mapId")!=9206)throw new IOException("Foreign machine gate spot entity");
  foreach(ulong q in List(P(spot,"questInfoList"),256)){Object(q,"QuestInfo");if(N(q,"questId")!=94162402)continue;if(quest!=0)throw new IOException("Duplicate machine gate quest");quest=q;}
  Object(quest,"QuestInfo");ulong entity=P(quest,"questEnt"),canonical=MissionDictionaryValue(P(Master("mstQuest","QuestMaster"),"_lookup"),null,"94162402","QuestEntity");
  if(entity!=canonical||N(quest,"warId")!=9206||N(quest,"questPhase")!=0||N(quest,"phaseCount")!=1||N(quest,"touchType")!=0||N(quest,"dispType")!=2||P(quest,"<SpotInfo>k__BackingField")!=spot||P(quest,"<WarInfo>k__BackingField")!=war||N(quest,"<QuestReleaseType>k__BackingField")!=24||N(quest,"<QuestReleaseTargetID>k__BackingField")!=80632005||N(quest,"<QuestReleaseValue>k__BackingField")!=0||N(entity,"type")!=1||N(entity,"afterClear")!=1||N(entity,"spotId")!=920603||N(entity,"consumeType")!=1||N(entity,"actConsume")!=5||U(At(entity,"flag"))!=0)throw new IOException("Machine gate release is not the canonical No5 condition");
  var result=new EventQuest{QuestId=94162402,WarId=9206,Phase=0,PhaseCount=1,Type=1,AfterClear=1,TouchType=0,DisplayType=2,ConsumeType=1,Cost=5,Name=String(P(entity,"name")),RequiredMissionId=N(quest,"<QuestReleaseTargetID>k__BackingField"),Row=new QuestRow{Info=quest,Entity=entity,QuestId=94162402,WarId=9206}};
  VerifySnapshot();return result;
 }
 public RequiredMissionObjective ReadEventMachineMissionObjective(int warId,int eventId){
  observed.Clear();classes.Clear();offsets.Clear();if(warId!=9206||eventId!=80632)throw new IOException("Unsupported machine mission event");
  ulong conditions=MissionDictionaryValue(P(Master("mstEventMissionCondition","EventMissionConditionMaster"),"missionIdToEventMissionConditionEntityListDictionary"),80632005,null,"List`1");var rows=List(conditions,8);if(rows.Length!=3)throw new IOException("Machine mission condition count changed");
  ulong condition=0;var seen=new HashSet<int>();foreach(ulong row in rows){Object(row,"EventMissionConditionEntity");int id=N(row,"id");if(!seen.Add(id)||N(row,"missionId")!=80632005||N(row,"missionTargetId")!=eventId||N(row,"condGroup")!=1||N(row,"flag")!=0)throw new IOException("Foreign machine mission condition");
   if(id==80632010){if(N(row,"missionProgressType")!=2||N(row,"condType")!=12||N(row,"targetNum")!=1792141200)throw new IOException("Machine mission opening date changed");MissionTargets(row,"targetIds",0);}
   else if(id==80632011){if(N(row,"missionProgressType")!=3||N(row,"condType")!=1||N(row,"targetNum")!=1)throw new IOException("Machine mission release quest changed");MissionTargets(row,"targetIds",94163001);}
   else if(id==80632012){if(N(row,"missionProgressType")!=4||N(row,"condType")!=22||N(row,"targetNum")!=30)throw new IOException("Machine mission objective changed");MissionTargets(row,"targetIds",80632031);condition=row;}
   else throw new IOException("Unknown machine mission condition");
  }
  if(condition==0)throw new IOException("Machine mission objective missing");ulong detail=ReadRequiredMissionDetail(Master("mstEventMissionConditionDetail","EventMissionCondDetailMaster"),80632031);
  if(N(detail,"id")!=80632031||N(detail,"missionTargetId")!=eventId||N(detail,"missionCondType")!=2||N(detail,"logicType")!=1||N(detail,"conditionLinkType")!=2)throw new IOException("Machine mission detail changed");MissionTargets(detail,"targetIds",2781);MissionTargets(detail,"targetEventIds",eventId);MissionTargets(detail,"addTargetIds");MissionTargets(detail,"targetQuestIndividualities");
  ulong qm=Master("mstQuest","QuestMaster"),quest=MissionDictionaryValue(P(qm,"_lookup"),null,"94162803","QuestEntity"),gate=MissionDictionaryValue(P(qm,"_lookup"),null,"94162402","QuestEntity");
  if(N(quest,"id")!=94162803||N(quest,"spotId")!=920601||N(quest,"type")!=5||N(quest,"afterClear")!=3||N(quest,"consumeType")!=1||N(quest,"actConsume")!=40||(U(At(quest,"flag"))&16396)!=0||N(gate,"id")!=94162402||N(gate,"type")!=1||N(gate,"afterClear")!=1||N(gate,"spotId")!=920603)throw new IOException("Machine mission quest source changed");
  ulong spot=MissionDictionaryValue(P(Master("mstSpot","SpotMaster"),"_lookup"),null,"920601","SpotEntity");if(N(spot,"id")!=920601||N(spot,"warId")!=warId||N(spot,"mapId")!=9206||String(P(spot,"name"))!="吉原")throw new IOException("Machine mission spot source changed");
  var enemies=new SortedDictionary<int,string>();bool excluded=false;foreach(ulong enemy in Entities(Master("viewEnemy","ViewEnemyMaster"),6000)){Object(enemy,"ViewEnemyEntity");if(N(enemy,"questId")!=94162803)continue;int id=N(enemy,"enemyId"),svt=N(enemy,"svtId");var ids=MissionIntArray(enemy,"missionIds");if(id==1){if(excluded||svt!=9941800||N(enemy,"impossibleKill")!=0||ids.Contains(80632005))throw new IOException("Machine mission excluded enemy changed");excluded=true;continue;}if(id<2||id>3||enemies.ContainsKey(id)||N(enemy,"impossibleKill")!=0||!ids.Contains(80632005)||svt!=9941790)throw new IOException("Machine mission enemy preview disagrees");enemies[id]=svt+"/"+string.Join(",",ids);}
  if(!excluded||enemies.Count!=2)throw new IOException("Machine mission has no complete supported enemy preview");
  var users=Entities(Master("userGame","UserGameMaster"),2);if(users.Length!=1)throw new IOException("Machine mission user ambiguous");Object(users[0],"UserGameEntity");ulong owner=P(users[0],"userId");if(owner==0)throw new IOException("Machine mission user missing");
  var result=new RequiredMissionObjective{Owner=owner,WarId=warId,EventId=eventId,MissionId=80632005,ConditionId=80632012,DetailId=80632031,QuestId=94162803,SpotId=920601,Target=30,Count=-1,Condition=condition,Detail=detail,QuestEntity=quest,SpotEntity=spot,GateQuestId=94162402,GateEntity=gate,EnemySourceSignature=string.Join(";",enemies.Select(e=>e.Key+"/"+e.Value))};
  foreach(ulong user in Entities(Master("userEventMissionConditionDetail","UserEventMissionCondDetailMaster"),10000)){Object(user,"UserEventMissionCondDetailEntity");if(P(user,"userId")!=owner)throw new IOException("Foreign machine mission counter owner");if(N(user,"missionTargetId")!=eventId||N(user,"conditionDetailId")!=80632031)continue;if(result.CounterPresent)throw new IOException("Duplicate machine mission counter");var field=Object(user).Fields.Single(f=>f.Name=="progressNum");if(R(field.Type+10,1)[0]!=10)throw new IOException("Unsupported machine mission counter scalar");long n=BitConverter.ToInt64(R(At(user,"progressNum"),8),0);if(n<0||n>int.MaxValue)throw new IOException("Invalid machine mission counter");result.Count=(int)n;result.CounterPresent=true;result.UserCounter=user;}
  if(!result.CounterPresent)throw new IOException("Machine mission counter missing");VerifySnapshot();return result;
 }
}


