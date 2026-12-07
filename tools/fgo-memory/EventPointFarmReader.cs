using System;using System.IO;using System.Linq;
public sealed partial class FgoFlowReader {
 public sealed class PointFarmCandidate {public int SpotId;public EventQuest Quest;}
 public sealed class PointFarmGateSource {public ulong Root,ListRoot,Map,War,Spot,Info,Entity,Owner;public EventQuest Quest;public EventProgress Progress;public System.Collections.Generic.List<PointFarmCandidate> Candidates=new();}
 EventQuest ValidatePointFarmGateQuest505(ulong info,ulong entity,ulong spot,ulong war){
  return ValidatePointFarmQuestState505(info,entity,spot,war,false);
 }
 EventQuest ValidatePointFarmMainQuest505(ulong info,ulong entity,ulong spot,ulong war){
  return ValidatePointFarmQuestState505(info,entity,spot,war,true);
 }
 EventQuest ValidatePointFarmQuestState505(ulong info,ulong entity,ulong spot,ulong war,bool unlocked){
  Object(info,"QuestInfo");Object(entity,"QuestEntity");Object(spot,"SpotInfo");Object(war,"WarInfo");
  if(N(info,"questId")==94164009)return ValidatePointFarmNinthGate505(info,entity,spot,war);
  string name=String(P(entity,"name"));
  if(N(info,"questId")!=94164006||N(entity,"id")!=94164006||P(info,"questEnt")!=entity||N(info,"warId")!=9208||N(war,"warId")!=9208||N(spot,"spotId")!=920702||P(info,"<SpotInfo>k__BackingField")!=spot||P(info,"<WarInfo>k__BackingField")!=war||
   N(info,"questPhase")!=0||N(info,"phaseCount")!=2||N(info,"touchType")!=(unlocked?1:0)||N(info,"dispType")!=(unlocked?1:2)||N(entity,"type")!=1||N(entity,"afterClear")!=1||N(entity,"spotId")!=920702||N(entity,"consumeType")!=1||N(entity,"actConsume")!=0||U(At(entity,"flag"))!=2||(!unlocked&&name!=""&&name!="第６話 わけありダンジョン")||(unlocked&&name!="第６話 わけありダンジョン")||
   N(info,"<QuestReleaseType>k__BackingField")!=(unlocked?0:85)||N(info,"<QuestReleaseTargetID>k__BackingField")!=(unlocked?0:80639)||N(info,"<QuestReleaseValue>k__BackingField")!=(unlocked?0:75000))throw new IOException("Point farming gate changed or unlocked");
  return new EventQuest{QuestId=94164006,WarId=9208,Name=name,Phase=0,PhaseCount=2,TouchType=unlocked?1:0,DisplayType=unlocked?1:2,Type=1,AfterClear=1,ConsumeType=1,Cost=0,Flags=2,Chapter=N(entity,"chapterId"),Priority=N(entity,"priority"),Row=new QuestRow{Info=info,Entity=entity,QuestId=94164006,WarId=9208,Name=name}};
 }
 EventQuest ValidatePointFarmNinthGate505(ulong info,ulong entity,ulong spot,ulong war){
  int release=N(info,"<QuestReleaseType>k__BackingField"),target=N(info,"<QuestReleaseTargetID>k__BackingField"),value=N(info,"<QuestReleaseValue>k__BackingField");
  if(N(info,"questId")!=94164009||N(entity,"id")!=94164009||P(info,"questEnt")!=entity||N(info,"warId")!=9208||N(war,"warId")!=9208||N(spot,"spotId")!=920722||P(info,"<SpotInfo>k__BackingField")!=spot||P(info,"<WarInfo>k__BackingField")!=war||
   N(info,"questPhase")!=0||N(info,"phaseCount")!=1||N(info,"touchType")!=0||N(info,"dispType")!=2||N(entity,"type")!=1||N(entity,"afterClear")!=1||N(entity,"spotId")!=920722||N(entity,"consumeType")!=1||N(entity,"actConsume")!=0||U(At(entity,"flag"))!=2||String(P(entity,"name"))!=""||
   !((release==85&&target==80639&&value==140000)||(release==12&&target==0&&value==0)))throw new IOException("Unsupported ninth-main locked point gate");
  return new EventQuest{QuestId=94164009,WarId=9208,Name="",Phase=0,PhaseCount=1,TouchType=0,DisplayType=2,Type=1,AfterClear=1,ConsumeType=1,Cost=0,Flags=2,Chapter=N(entity,"chapterId"),Priority=N(entity,"priority"),Row=new QuestRow{Info=info,Entity=entity,QuestId=94164009,WarId=9208,Name=""}};
 }
 void ValidatePointFarmNinthReleases505(ulong[] rows){
  if(rows.Length!=4)throw new IOException("Ninth-main release count changed");var seen=new System.Collections.Generic.HashSet<int>();
  foreach(ulong row in rows){
   Object(row,"QuestReleaseEntity");int type=N(row,"type"),target,amount,priority,message;
   switch(type){case 1:target=94164008;amount=0;priority=12000;message=0;break;case 12:target=0;amount=0;priority=10000;message=94164005;break;case 85:target=80639;amount=140000;priority=11000;message=94164004;break;case 92:target=0;amount=0;priority=5000;message=31;break;default:throw new IOException("Ninth-main release type changed");}
   if(!seen.Add(type)||N(row,"questId")!=94164009||N(row,"targetId")!=target||N(row,"value")!=amount||N(row,"imagePriority")!=priority||N(row,"closedMessageId")!=message)throw new IOException("Ninth-main release source changed");
  }
 }
 void ValidatePointFarmGateReleases505(ulong[] rows){
  if(rows.Length!=4)throw new IOException("Updated point gate release count changed");var seen=new System.Collections.Generic.HashSet<int>();
  foreach(ulong row in rows){
   Object(row,"QuestReleaseEntity");int type=N(row,"type"),target,amount,priority,message;
   switch(type){case 0:target=0;amount=0;priority=5000;message=0;break;case 1:target=94164005;amount=0;priority=12000;message=0;break;case 12:target=0;amount=0;priority=10000;message=94164003;break;case 85:target=80639;amount=75000;priority=11000;message=94164002;break;default:throw new IOException("Updated point gate release type changed");}
   if(!seen.Add(type)||N(row,"questId")!=94164006||N(row,"targetId")!=target||N(row,"value")!=amount||N(row,"imagePriority")!=priority||N(row,"closedMessageId")!=message)throw new IOException("Updated point gate release source changed");
  }
 }
 public PointFarmGateSource ReadPointFarmGate505(ulong owner){return ReadPointFarmSource505(owner,false);}
 public PointFarmGateSource ReadPointFarmMainUnlock505(ulong owner){return ReadPointFarmSource505(owner,true);}
 PointFarmGateSource ReadPointFarmSource505(ulong owner,bool allowUnlocked){
  var t=ReadEventMapQuestList();if(t.WarId!=9208||t.EventId!=80639)throw new IOException("Point farming left its event");
  ulong root=t.Terminal.Root,list=t.Terminal.ListRoot,map=P(list,"mTerminalMap");Object(map,"ScrTerminalMap");Live(map);
  int mapId=N(map,"currentMapId"),gateId=mapId==9208?94164006:94164009;if(mapId!=9208&&mapId!=9209)throw new IOException("Unsupported point-farming map");
  ulong war=P(map,"mWarInfo"),warEntity=P(map,"mWarEnt"),mapInfo=P(map,"mMapInfo"),mapEntity=P(map,"mMapEnt");Object(war,"WarInfo");Object(warEntity,"WarEntity");Object(mapInfo,"MapInfo");Object(mapEntity,"MapEntity");
  if(P(map,"terminalScene")!=root||N(map,"currentWarId")!=9208||N(war,"warId")!=9208||P(war,"mine")!=warEntity||N(warEntity,"id")!=9208||N(warEntity,"eventId")!=80639||N(mapInfo,"warId")!=9208||N(mapInfo,"mapId")!=mapId||N(mapEntity,"id")!=mapId||N(mapEntity,"warId")!=9208||!List(P(war,"mapInfoList"),256).Contains(mapInfo))throw new IOException("Point farming map source changed");
  Object(P(map,"<eventMapManagerInterface>k__BackingField"),"EventMapManagerIdle");ValidatePointEventMapIdle(map,new EventMap{WarId=9208,EventId=80639,MapId=mapId});
  var ownedSpots=List(P(mapInfo,"spotInfoList"),2048);PointFarmGateSource result=null;var candidates=new System.Collections.Generic.List<PointFarmCandidate>();var seen=new System.Collections.Generic.HashSet<int>();
  foreach(ulong controller in List(P(map,"spotList"),2048)){
   Object(controller,"SrcSpotBasePrefab");Live(controller);ulong spot=P(controller,"mMapCtrl_SpotInfo");Object(spot,"SpotInfo");ulong spotEntity=P(spot,"mine");Object(spotEntity,"SpotEntity");
   if(!ownedSpots.Contains(spot)||N(controller,"miSpotID")!=N(spot,"spotId")||N(spotEntity,"id")!=N(spot,"spotId")||N(spotEntity,"mapId")!=mapId||N(spotEntity,"warId")!=9208)throw new IOException("Point farming spot source changed");
   foreach(ulong info in List(P(spot,"questInfoList"),256)){
    Object(info,"QuestInfo");ulong entity=P(info,"questEnt");Object(entity,"QuestEntity");
    if(N(info,"questId")!=N(entity,"id")||N(info,"warId")!=9208||P(info,"<SpotInfo>k__BackingField")!=spot||P(info,"<WarInfo>k__BackingField")!=war)throw new IOException("Foreign point farming map quest");
    if(N(entity,"type")==1&&N(entity,"afterClear")==1&&N(info,"touchType")==1&&N(info,"dispType")==1&&N(info,"questPhase")<N(info,"phaseCount")&&(!allowUnlocked||N(info,"questId")!=gateId))throw new IOException("A main quest unlocked before point farming");
    if(N(controller,"currentLayerId")==N(map,"currentMapLayerId")&&N(spot,"touchType")==1&&N(spot,"dispType")==1&&N(info,"touchType")==1&&N(info,"dispType")==1&&N(entity,"afterClear")==3&&(N(entity,"type")==2||N(entity,"type")==5)){
     var q=new EventQuest{QuestId=N(info,"questId"),WarId=9208,Name=String(P(entity,"name")),Phase=N(info,"questPhase"),PhaseCount=N(info,"phaseCount"),Type=N(entity,"type"),AfterClear=3,TouchType=1,DisplayType=1,Chapter=N(entity,"chapterId"),Priority=N(entity,"priority"),ConsumeType=N(entity,"consumeType"),Cost=N(entity,"actConsume"),Flags=U(At(entity,"flag")),Row=new QuestRow{Info=info,Entity=entity}};
     if(!seen.Add(q.QuestId)||(N(entity,"spotId")!=N(spot,"spotId")&&!PointSecondMapFreeSpotMatches(q,mapId,N(entity,"spotId"),N(spot,"spotId")))||q.Phase<0||q.Phase>q.PhaseCount||q.Cost<0)throw new IOException("Invalid point efficiency planning quest");
     // Planning only. Actual navigation still requires the existing owned,
     // visible spot FSM/widget checks and the current board's input row.
     candidates.Add(new PointFarmCandidate{SpotId=N(spot,"spotId"),Quest=q});
    }
    if(N(info,"questId")!=gateId)continue;if(result!=null)throw new IOException("Ambiguous point farming gate");
    bool unlocked=allowUnlocked&&N(info,"touchType")==1;
    result=new PointFarmGateSource{Root=root,ListRoot=list,Map=map,War=war,Spot=spot,Info=info,Entity=entity,Owner=owner,Quest=unlocked?ValidatePointFarmMainQuest505(info,entity,spot,war):ValidatePointFarmGateQuest505(info,entity,spot,war)};
   }
  }
  if(result==null)throw new IOException("Point farming gate disappeared");
  if(result.Quest.Name!=""||gateId==94164009){
   ulong master=Master("mstQuestRelease","QuestReleaseMaster"),rows=MissionDictionaryValue(P(master,"cachedQuestReleaseEntityDict"),gateId,null,"List`1");
   if(gateId==94164009)ValidatePointFarmNinthReleases505(List(rows,8));else ValidatePointFarmGateReleases505(List(rows,8));
  }
  result.Candidates=candidates;VerifySnapshot();var p=ReadEventProgress(gateId);
  if(owner==0||p.Owner!=owner||p.Phase!=0||p.ClearCount!=0||p.ChallengeCount!=0||p.Status!=0)throw new IOException("Point farming gate progress changed");result.Progress=p;
  return allowUnlocked&&result.Quest.TouchType==0?null:result;
 }
}
