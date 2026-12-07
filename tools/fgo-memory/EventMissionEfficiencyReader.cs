using System;using System.Collections.Generic;using System.IO;using System.Linq;
public sealed partial class FgoFlowReader {
 public sealed class MissionEfficiencyQuest {public int QuestId,SpotId,Phase,PhaseCount,Type,AfterClear,TouchType,DisplayType,ConsumeType,Cost,SpotTouch,SpotDisplay;public bool CurrentLayer;public ulong Entity,SpotEntity,Flags;public string Name;public EventProgress Progress;}
 public sealed class MissionEfficiencyEnemy {public int QuestId,EnemyId,ServantId,ImpossibleKill,DisplayType;public int[] MissionIds;}
 public sealed class MissionEfficiencyObjective {public int MissionId,ConditionId,DetailId,Target,Count;public bool CounterPresent;public ulong Condition,Counter;}
 public sealed class MissionEfficiencySource {public ulong Owner,Root,ListRoot,Map,MapInfo;public int WarId,EventId;public List<MissionEfficiencyQuest> Quests=new();public List<MissionEfficiencyEnemy> Enemies=new();public List<MissionEfficiencyObjective> Objectives=new();}
 // Planning data only: no widget or input surface is exposed by this reader.
 public MissionEfficiencySource ReadEventMissionEfficiencySource(int warId,int eventId){
  if(warId!=9206||eventId!=80632)throw new IOException("Unsupported mission efficiency event");
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();if(scene.SceneChanging||scene.Scene!="TerminalSceneComponent"||scene.SceneState!="Idle")throw new IOException("Mission efficiency scene is not stable");
  var result=new MissionEfficiencySource{Root=scene.SceneRoot,WarId=warId,EventId=eventId};result.ListRoot=P(result.Root,"mTerminalList");Object(result.ListRoot,"ScrTerminalListTop");Live(result.ListRoot);
  if(P(result.ListRoot,"mTerminalScene")!=result.Root)throw new IOException("Foreign efficiency terminal list");result.Map=P(result.ListRoot,"mTerminalMap");Object(result.Map,"ScrTerminalMap");Live(result.Map);
  if(P(result.Map,"terminalScene")!=result.Root||N(result.Map,"currentWarId")!=warId||N(result.Map,"currentMapId")!=9206)throw new IOException("Foreign efficiency terminal map");
  ulong manager=P(result.ListRoot,"mQuestBoardListViewManager");Object(manager,"QuestBoardListViewManager");Live(manager);if(P(manager,"mTerminalScene")!=result.Root||P(manager,"mTerminalList")!=result.ListRoot)throw new IOException("Foreign efficiency quest manager");
  ulong maker=P(result.Map,"targetFsm");Object(maker,"PlayMakerFSM");Live(maker);ulong fsm=P(maker,"fsm");Object(fsm,"Fsm");if(P(fsm,"owner")!=maker)throw new IOException("Foreign efficiency map FSM");
  if(!Flag(manager,"isInput")&&String(P(fsm,"activeStateName"))!="Map Touch Enable")throw new IOException("Mission efficiency map is not ready");
  int layerId=N(result.Map,"currentMapLayerId");result.MapInfo=P(result.Map,"mMapInfo");Object(result.MapInfo,"MapInfo");ulong war=P(result.Map,"mWarInfo");Object(war,"WarInfo");ulong warEntity=P(result.Map,"mWarEnt");Object(warEntity,"WarEntity");
  if(layerId<1||N(result.MapInfo,"mapId")!=9206||N(result.MapInfo,"warId")!=warId||N(war,"warId")!=warId||P(war,"mine")!=warEntity||N(warEntity,"id")!=warId||N(warEntity,"eventId")!=eventId||!List(P(war,"mapInfoList"),256).Contains(result.MapInfo))throw new IOException("Foreign mission efficiency map owner");
  var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Mission efficiency user ambiguous");Object(games[0],"UserGameEntity");result.Owner=P(games[0],"userId");if(result.Owner==0)throw new IOException("Missing mission efficiency user");
  var rendered=new Dictionary<ulong,int>();foreach(ulong display in List(P(result.Map,"spotList"),2048)){Object(display,"SrcSpotBasePrefab");Live(display);ulong si=P(display,"mMapCtrl_SpotInfo");Object(si,"SpotInfo");if(!rendered.TryAdd(si,N(display,"currentLayerId")))throw new IOException("Duplicate efficiency spot display");}
  var questIds=new HashSet<int>();
  foreach(ulong spot in List(P(result.MapInfo,"spotInfoList"),2048)){
   Object(spot,"SpotInfo");ulong se=P(spot,"mine");Object(se,"SpotEntity");int spotId=N(spot,"spotId");
   if(N(se,"id")!=spotId||N(se,"warId")!=warId||N(se,"mapId")!=9206)throw new IOException("Foreign efficiency spot");
   foreach(ulong qi in List(P(spot,"questInfoList"),256)){
    Object(qi,"QuestInfo");ulong qe=P(qi,"questEnt");Object(qe,"QuestEntity");int id=N(qi,"questId");
    if(!questIds.Add(id)||N(qe,"id")!=id||N(qi,"warId")!=warId||P(qi,"<SpotInfo>k__BackingField")!=spot||P(qi,"<WarInfo>k__BackingField")!=war)throw new IOException("Foreign efficiency quest");
    // Retain unavailable rows so a report can distinguish locks from inefficiency.
    if(N(qe,"type")!=5)continue;
    var q=new MissionEfficiencyQuest{QuestId=id,SpotId=spotId,Entity=qe,SpotEntity=se,Name=String(P(qe,"name")),Phase=N(qi,"questPhase"),PhaseCount=N(qi,"phaseCount"),Type=N(qe,"type"),AfterClear=N(qe,"afterClear"),TouchType=N(qi,"touchType"),DisplayType=N(qi,"dispType"),ConsumeType=N(qe,"consumeType"),Cost=N(qe,"actConsume"),Flags=U(At(qe,"flag")),SpotTouch=N(spot,"touchType"),SpotDisplay=N(spot,"dispType")};
    q.CurrentLayer=rendered.TryGetValue(spot,out int layer)&&layer==layerId;
    if(N(qe,"spotId")!=spotId||q.Cost<0||q.Phase<0||q.PhaseCount<1||q.PhaseCount>100||q.Phase>q.PhaseCount)throw new IOException("Invalid efficiency quest profile");
    q.Progress=new EventProgress{QuestId=id,Owner=result.Owner};result.Quests.Add(q);
   }
  }
  var wanted=result.Quests.ToDictionary(q=>q.QuestId);var seenProgress=new HashSet<int>();
  foreach(ulong row in DefenseMasterEntities(Master("userQuest","UserQuestMaster"),"UserQuestEntity",30000)){
   var c=Object(row,"UserQuestEntity");int id=N(row,"questId");if(!wanted.TryGetValue(id,out var q))continue;
   if(P(row,"userId")!=result.Owner||!seenProgress.Add(id))throw new IOException("Foreign or duplicate efficiency progress");
   q.Progress.Entity=row;q.Progress.Phase=N(row,"questPhase");q.Progress.ClearCount=N(row,"clearNum");q.Progress.ChallengeCount=N(row,"challengeNum");q.Progress.Status=N(row,"status");
   if(q.Progress.Phase<0||q.Progress.ClearCount<0||q.Progress.ChallengeCount<0)throw new IOException("Invalid efficiency progress");
  }
  var enemyKeys=new HashSet<string>();
  foreach(ulong row in DefenseMasterEntities(Master("viewEnemy","ViewEnemyMaster"),"ViewEnemyEntity",6000)){
   Object(row,"ViewEnemyEntity");int id=N(row,"questId");if(!wanted.ContainsKey(id))continue;
   var e=new MissionEfficiencyEnemy{QuestId=id,EnemyId=N(row,"enemyId"),ServantId=N(row,"svtId"),ImpossibleKill=N(row,"impossibleKill"),DisplayType=N(row,"displayType"),MissionIds=MissionIntArray(row,"missionIds")};
   if(e.EnemyId<1||e.ServantId<1||e.ImpossibleKill<0||e.ImpossibleKill>1||!enemyKeys.Add(id+"/"+e.EnemyId)||e.MissionIds.Distinct().Count()!=e.MissionIds.Length)throw new IOException("Ambiguous efficiency enemy source");result.Enemies.Add(e);
  }
  var counters=new Dictionary<int,(ulong Row,int Count)>();
  foreach(ulong row in DefenseMasterEntities(Master("userEventMissionConditionDetail","UserEventMissionCondDetailMaster"),"UserEventMissionCondDetailEntity",10000)){
   Object(row,"UserEventMissionCondDetailEntity");if(P(row,"userId")!=result.Owner)throw new IOException("Foreign efficiency mission counter");if(N(row,"missionTargetId")!=eventId)continue;
   int id=N(row,"conditionDetailId");var field=Object(row).Fields.Single(f=>f.Name=="progressNum");if(R(field.Type+10,1)[0]!=10)throw new IOException("Unsupported efficiency counter type");long value=BitConverter.ToInt64(R(At(row,"progressNum"),8),0);
   if(value<0||value>int.MaxValue||!counters.TryAdd(id,(row,(int)value)))throw new IOException("Ambiguous efficiency counter");
  }
  // Use the event's exact 100 mission links, not the global condition table.
  var conditions=new List<ulong>();var conditionSet=new HashSet<ulong>();ulong index=P(Master("mstEventMissionCondition","EventMissionConditionMaster"),"missionIdToEventMissionConditionEntityListDictionary");
  for(int number=1;number<=100;number++){
   int mission=80632000+number;ulong list=MissionDictionaryValue(index,mission,null,"List`1");
   foreach(ulong row in List(list,16)){Object(row,"EventMissionConditionEntity");if(N(row,"missionId")!=mission||N(row,"missionTargetId")!=eventId||!conditionSet.Add(row))throw new IOException("Foreign efficiency mission link");conditions.Add(row);}
  }
  foreach(ulong row in conditions){
   if(N(row,"missionProgressType")!=4||N(row,"condType")!=22)continue;
   int[] ids=MissionIntArray(row,"targetIds");if(ids.Length!=1||N(row,"condGroup")!=1||N(row,"flag")!=0)throw new IOException("Complex efficiency mission condition needs explicit support");
   int mission=N(row,"missionId"),target=N(row,"targetNum");if(target<1)throw new IOException("Invalid efficiency mission target");
   var o=new MissionEfficiencyObjective{MissionId=mission,ConditionId=N(row,"id"),DetailId=ids[0],Target=target,Count=-1,Condition=row};
   if(counters.TryGetValue(o.DetailId,out var counter)){o.CounterPresent=true;o.Counter=counter.Row;o.Count=counter.Count;}result.Objectives.Add(o);
  }
  // Multiple clear conditions are not silently collapsed into one objective.
  if(result.Objectives.GroupBy(o=>o.MissionId).Any(g=>g.Count()!=1))throw new IOException("Multiple efficiency mission objectives need explicit support");
  VerifySnapshot();return result;
 }
}
