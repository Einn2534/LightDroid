using System;using System.Collections.Generic;using System.IO;using System.Linq;
public sealed partial class FgoFlowReader {
 public sealed class LaterDefenseQuest {
  public int QuestId,SpotId,GroupId,GiftId;public string Name;public ulong QuestEntity,SpotEntity,GroupEntity,PhaseEntity,ReleaseQuest,ReleaseTime;
 }
 public sealed class LaterDefenseProfile {
  public int WarId=9206,EventId=80632,GateQuestId=94162308,PreviousQuestId=94162404,MainPreviousQuestId=94162307,Target=2;
  public int[] GroupIds={94162302,94162303};public ulong GroupMaster,ReleaseMaster,QuestMaster,PhaseMaster,GateEntity,PreviousEntity,MainPreviousEntity;
  public ulong[] GateReleases;public List<LaterDefenseQuest> Members=new();
 }
 public LaterDefenseProfile ReadLaterDefenseGroupsProfile(int warId,int eventId){
  observed.Clear();classes.Clear();offsets.Clear();if(warId!=9206||eventId!=80632)throw new IOException("Unsupported later defense event");
  var result=new LaterDefenseProfile{GroupMaster=Master("mstQuestGroup","QuestGroupMaster"),ReleaseMaster=Master("mstQuestRelease","QuestReleaseMaster"),QuestMaster=Master("mstQuest","QuestMaster"),PhaseMaster=Master("mstQuestPhaseDetail","QuestPhaseDetailMaster")};
  result.GateEntity=MissionDictionaryValue(P(result.QuestMaster,"_lookup"),null,"94162308","QuestEntity");result.PreviousEntity=MissionDictionaryValue(P(result.QuestMaster,"_lookup"),null,"94162404","QuestEntity");result.MainPreviousEntity=MissionDictionaryValue(P(result.QuestMaster,"_lookup"),null,"94162307","QuestEntity");
  foreach(var q in new[]{(result.GateEntity,94162308,920613,5),(result.PreviousEntity,94162404,920610,5),(result.MainPreviousEntity,94162307,920600,0)}){
   if(N(q.Item1,"id")!=q.Item2||N(q.Item1,"spotId")!=q.Item3||N(q.Item1,"type")!=1||N(q.Item1,"afterClear")!=1||N(q.Item1,"consumeType")!=1||N(q.Item1,"actConsume")!=q.Item4||U(At(q.Item1,"flag"))!=0)throw new IOException("Later defense prerequisite source changed");
  }
  var gateRows=DefenseReleaseRows(result.ReleaseMaster,94162308);if(gateRows.Length!=4)throw new IOException("Later defense gate condition count changed");var seen=new HashSet<string>();
  foreach(ulong row in gateRows){int type=N(row,"type"),target=N(row,"targetId");if(!seen.Add(type+"/"+target))throw new IOException("Duplicate later defense gate condition");
   if(type==1)CheckDefenseRelease(row,94162308,1,94162307,0,13000,0);else if(type==12)CheckDefenseRelease(row,94162308,12,0,0,8000,0);else if(type==32&&target==94162302)CheckDefenseRelease(row,94162308,32,94162302,1,11000,94162307);else if(type==32&&target==94162303)CheckDefenseRelease(row,94162308,32,94162303,1,12000,94162307);else throw new IOException("Unsupported later defense gate condition");
  }result.GateReleases=gateRows;
  var groupRows=new Dictionary<int,ulong>();
  foreach(ulong row in DefenseMasterEntities(result.GroupMaster,"QuestGroupEntity",20000)){
   var raw=R(row,28);var type=Class(BitConverter.ToUInt64(raw,0));if(type.Name!="QuestGroupEntity"||Field(type,"questId")!=16||Field(type,"type")!=20||Field(type,"groupId")!=24)throw new IOException("Unsupported later defense group layout");
   int group=BitConverter.ToInt32(raw,24);if(group!=94162302&&group!=94162303)continue;int id=BitConverter.ToInt32(raw,16);
   if(BitConverter.ToInt32(raw,20)!=2||id<94162504||id>94162507||group!=(id<94162506?94162302:94162303)||!groupRows.TryAdd(id,row))throw new IOException("Later defense group membership changed");
  }
  if(groupRows.Count!=4)throw new IOException("Later defense groups are incomplete");
  int[] spots={920611,920612,920600,920600};string[] names={"迎撃戦 川崎大師","迎撃戦 六郷大橋","迎撃戦 浅草 二","迎撃戦 浅草 一"};ulong spotMaster=Master("mstSpot","SpotMaster");
  for(int index=0;index<4;index++){
   int id=94162504+index,gift=index<2?25342:20203;ulong quest=MissionDictionaryValue(P(result.QuestMaster,"_lookup"),null,id.ToString(),"QuestEntity"),spot=MissionDictionaryValue(P(spotMaster,"_lookup"),null,spots[index].ToString(),"SpotEntity");
   if(N(quest,"id")!=id||N(quest,"spotId")!=spots[index]||N(quest,"type")!=5||N(quest,"afterClear")!=1||N(quest,"consumeType")!=1||N(quest,"actConsume")!=5||N(quest,"giftId")!=gift||U(At(quest,"flag"))!=0||String(P(quest,"name"))!=names[index]||N(spot,"id")!=spots[index]||N(spot,"warId")!=warId||N(spot,"mapId")!=9206)throw new IOException("Later defense member source changed");
   var releases=DefenseReleaseRows(result.ReleaseMaster,id);if(releases.Length!=2)throw new IOException("Later defense member condition count changed");ulong previous=0,time=0;
   foreach(ulong row in releases){int type=N(row,"type");if(type==1&&previous==0){CheckDefenseRelease(row,id,1,94162404,0,10000,0);previous=row;}else if(type==12&&time==0){CheckDefenseRelease(row,id,12,0,0,8000,0);time=row;}else throw new IOException("Later defense member condition changed");}
   result.Members.Add(new LaterDefenseQuest{QuestId=id,SpotId=spots[index],GroupId=index<2?94162302:94162303,GiftId=gift,Name=names[index],QuestEntity=quest,SpotEntity=spot,GroupEntity=groupRows[id],ReleaseQuest=previous,ReleaseTime=time});
  }
  foreach(ulong row in DefenseMasterEntities(result.PhaseMaster,"QuestPhaseDetailEntity",10000)){
   var raw=R(row,24);var type=Class(BitConverter.ToUInt64(raw,0));if(type.Name!="QuestPhaseDetailEntity"||Field(type,"questId")!=16)throw new IOException("Unsupported later defense phase layout");int id=BitConverter.ToInt32(raw,16);if(id<94162504||id>94162507)continue;var member=result.Members[id-94162504];
   if(member.PhaseEntity!=0||N(row,"phase")!=1||N(row,"spotId")!=member.SpotId||N(row,"consumeType")!=1||N(row,"actConsume")!=5||U(At(row,"flag"))!=18014428574777344UL)throw new IOException("Later defense phase changed");member.PhaseEntity=row;
  }
  if(result.Members.Any(m=>m.PhaseEntity==0))throw new IOException("Later defense phase missing");VerifySnapshot();return result;
 }
}
