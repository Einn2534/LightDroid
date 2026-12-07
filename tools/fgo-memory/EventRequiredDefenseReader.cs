using System;using System.Collections.Generic;using System.IO;using System.Linq;
public sealed partial class FgoFlowReader {
 public sealed class RequiredDefenseQuest {
  public int QuestId,SpotId;public string Name;public ulong QuestEntity,SpotEntity,GroupEntity,PhaseEntity,ReleaseQuest,ReleaseTime;
 }
 public sealed class RequiredDefenseProfile {
  public int WarId=9206,EventId=80632,GroupId=94162301,Target=2,GateQuestId=94162404,PreviousQuestId=94162307;
  public ulong GroupMaster,ReleaseMaster,QuestMaster,PhaseMaster,GateEntity,PreviousEntity;public ulong[] GateReleases;public List<RequiredDefenseQuest> Members=new();
 }
 ulong[] DefenseMasterEntities(ulong master,string entityType,int limit){
  ulong collection=P(master,"list");Object(collection,"ObservableCollection`1");ulong list=P(collection,"items");Object(list,"List`1");int n=N(list,"_size");N(list,"_version");ulong array=P(list,"_items");Object(array,entityType+"[]");ulong capacity=U(array+24);
  if(n<0||n>limit||capacity<(ulong)n||capacity>(ulong)(limit*2))throw new IOException("Unsupported defense source collection size");
  var rows=new ulong[n];for(int offset=0;offset<n;offset+=8192){int count=Math.Min(8192,n-offset);var bytes=R(array+32+(ulong)offset*8,count*8);for(int i=0;i<count;i++)rows[offset+i]=BitConverter.ToUInt64(bytes,i*8);}return rows;
 }
 ulong[] DefenseReleaseRows(ulong master,int questId){
  ulong list=MissionDictionaryValue(P(master,"cachedQuestReleaseEntityDict"),questId,null,"List`1");return List(list,8);
 }
 void CheckDefenseRelease(ulong row,int questId,int type,int target,int value,int priority,int message){
  Object(row,"QuestReleaseEntity");if(N(row,"questId")!=questId||N(row,"type")!=type||N(row,"targetId")!=target||N(row,"value")!=value||N(row,"imagePriority")!=priority||N(row,"closedMessageId")!=message)throw new IOException("Required defense release profile changed");
 }
 public RequiredDefenseProfile ReadFirstDefenseGroupProfile(int warId,int eventId){
  observed.Clear();classes.Clear();offsets.Clear();if(warId!=9206||eventId!=80632)throw new IOException("Unsupported required defense event");
  var result=new RequiredDefenseProfile{GroupMaster=Master("mstQuestGroup","QuestGroupMaster"),ReleaseMaster=Master("mstQuestRelease","QuestReleaseMaster"),QuestMaster=Master("mstQuest","QuestMaster"),PhaseMaster=Master("mstQuestPhaseDetail","QuestPhaseDetailMaster")};
  result.GateEntity=MissionDictionaryValue(P(result.QuestMaster,"_lookup"),null,"94162404","QuestEntity");result.PreviousEntity=MissionDictionaryValue(P(result.QuestMaster,"_lookup"),null,"94162307","QuestEntity");
  if(N(result.GateEntity,"id")!=94162404||N(result.GateEntity,"spotId")!=920610||N(result.GateEntity,"type")!=1||N(result.GateEntity,"afterClear")!=1||N(result.GateEntity,"consumeType")!=1||N(result.GateEntity,"actConsume")!=5||U(At(result.GateEntity,"flag"))!=0||N(result.PreviousEntity,"id")!=94162307||N(result.PreviousEntity,"spotId")!=920600||N(result.PreviousEntity,"type")!=1||N(result.PreviousEntity,"afterClear")!=1)throw new IOException("Required defense gate quest changed");
  var gateRows=DefenseReleaseRows(result.ReleaseMaster,94162404);if(gateRows.Length!=3)throw new IOException("Required defense gate condition count changed");var seen=new HashSet<int>();
  foreach(ulong row in gateRows){int type=N(row,"type");if(!seen.Add(type))throw new IOException("Duplicate defense gate condition");if(type==1)CheckDefenseRelease(row,94162404,1,94162307,0,13000,0);else if(type==12)CheckDefenseRelease(row,94162404,12,0,0,8000,0);else if(type==32)CheckDefenseRelease(row,94162404,32,94162301,2,11000,94162306);else throw new IOException("Unsupported defense gate condition");}result.GateReleases=gateRows;
  var groupRows=new Dictionary<int,ulong>();
  foreach(ulong row in DefenseMasterEntities(result.GroupMaster,"QuestGroupEntity",20000)){
   // Snapshot each typed record as one range, including its class pointer.
   // This preserves full validation without weakening the snapshot limit.
   var raw=R(row,28);var type=Class(BitConverter.ToUInt64(raw,0));if(type.Name!="QuestGroupEntity"||Field(type,"questId")!=16||Field(type,"type")!=20||Field(type,"groupId")!=24)throw new IOException("Unsupported defense group record layout");
   int group=BitConverter.ToInt32(raw,24);if(group!=94162301)continue;int id=BitConverter.ToInt32(raw,16);
   if(BitConverter.ToInt32(raw,20)!=2||id<94162500||id>94162503||!groupRows.TryAdd(id,row))throw new IOException("Required defense group membership changed");
  }
  if(groupRows.Count!=4)throw new IOException("Required defense group is incomplete");
  int[] spots={920607,920608,920609,920603};string[] names={"迎撃戦 御徒町","迎撃戦 鳥越神社","迎撃戦 日本橋","迎撃戦 増上寺"};
  for(int index=0;index<4;index++){
   int id=94162500+index;ulong quest=MissionDictionaryValue(P(result.QuestMaster,"_lookup"),null,id.ToString(),"QuestEntity");ulong spot=MissionDictionaryValue(P(Master("mstSpot","SpotMaster"),"_lookup"),null,spots[index].ToString(),"SpotEntity");
   if(N(quest,"id")!=id||N(quest,"spotId")!=spots[index]||N(quest,"type")!=5||N(quest,"afterClear")!=1||N(quest,"consumeType")!=1||N(quest,"actConsume")!=5||U(At(quest,"flag"))!=0||String(P(quest,"name"))!=names[index]||N(spot,"id")!=spots[index]||N(spot,"warId")!=warId||N(spot,"mapId")!=9206)throw new IOException("Required defense member quest changed");
   var releases=DefenseReleaseRows(result.ReleaseMaster,id);if(releases.Length!=2)throw new IOException("Defense member release count changed");ulong previous=0,time=0;
   foreach(ulong row in releases){int type=N(row,"type");if(type==1&&previous==0){CheckDefenseRelease(row,id,1,94162307,0,10000,0);previous=row;}else if(type==12&&time==0){CheckDefenseRelease(row,id,12,0,0,8000,0);time=row;}else throw new IOException("Defense member release changed");}
   result.Members.Add(new RequiredDefenseQuest{QuestId=id,SpotId=spots[index],Name=names[index],QuestEntity=quest,SpotEntity=spot,GroupEntity=groupRows[id],ReleaseQuest=previous,ReleaseTime=time});
  }
  foreach(ulong row in DefenseMasterEntities(result.PhaseMaster,"QuestPhaseDetailEntity",10000)){
   var raw=R(row,24);var type=Class(BitConverter.ToUInt64(raw,0));if(type.Name!="QuestPhaseDetailEntity"||Field(type,"questId")!=16)throw new IOException("Unsupported defense phase record layout");int id=BitConverter.ToInt32(raw,16);if(id<94162500||id>94162503)continue;var member=result.Members[id-94162500];
   if(member.PhaseEntity!=0||N(row,"phase")!=1||N(row,"spotId")!=member.SpotId||N(row,"consumeType")!=1||N(row,"actConsume")!=5||U(At(row,"flag"))!=18014428574777344UL)throw new IOException("Required defense phase detail changed");member.PhaseEntity=row;
  }
  if(result.Members.Any(m=>m.PhaseEntity==0))throw new IOException("Required defense phase detail missing");VerifySnapshot();return result;
 }
}

