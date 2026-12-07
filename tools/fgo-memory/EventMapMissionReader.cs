using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

public sealed partial class FgoFlowReader {
 public sealed class RequiredMissionObjective {
  public ulong Owner,Condition,Detail,QuestEntity,SpotEntity,UserCounter;
  public int WarId,EventId,MissionId,ConditionId,DetailId,QuestId,SpotId,Target,Count,GateQuestId;
  public ulong GateEntity;public string EnemySourceSignature;
  public bool CounterPresent;
 }
 public static int EventMissionStringHash(string key){
  unchecked{uint first=5381,second=5381;for(int i=0;i<key.Length;i+=2){first=((first<<5)+first)^key[i];if(i+1<key.Length)second=((second<<5)+second)^key[i+1];}return (int)((first+second*1566083941)&0x7fffffff);}
 }
 ulong MissionDictionaryValue(ulong dictionary,int? integer,string text,string valueType){
  Object(dictionary,"Dictionary`2");if(P(dictionary,"_comparer")!=0)throw new IOException("Unsupported mission dictionary comparer");
  int count=N(dictionary,"_count"),free=N(dictionary,"_freeCount");N(dictionary,"_version");
  ulong buckets=P(dictionary,"_buckets"),entries=P(dictionary,"_entries");Object(buckets,"Int32[]");ulong bucketCountRaw=U(buckets+24);if(bucketCountRaw<1||bucketCountRaw>131072)throw new IOException("Mission dictionary bucket count is invalid");int bucketCount=(int)bucketCountRaw;
  // The normal vector reader supports reference and Int32 arrays. This
  // dictionary has value-type Entry[]: verify that one exact 24-byte shape.
  ulong arrayClass=U(entries);var h=R(arrayClass,312);ulong element=BitConverter.ToUInt64(h,64);var e=Class(element);
  if(h[42]!=0x1d||h[58]!=0x1d||h[306]!=1||BitConverter.ToUInt32(h,248)!=32||BitConverter.ToUInt32(h,260)!=24||BitConverter.ToUInt16(h,292)!=0||BitConverter.ToUInt64(h,128)!=0||BitConverter.ToUInt64(h,120)!=arrayClass||BitConverter.ToUInt64(h,72)!=element||BitConverter.ToUInt64(h,32)!=element+32||BitConverter.ToUInt64(h,48)!=element+32||e.Name!="Entry"||e.InstanceSize!=40||Field(e,"hashCode")!=16||Field(e,"next")!=20||Field(e,"key")!=24||Field(e,"value")!=32)throw new IOException("Unsupported mission dictionary Entry layout");
  var parent=Class(BitConverter.ToUInt64(h,88));if(parent.Name!="Array"||parent.Namespace!="System")throw new IOException("Foreign mission dictionary array");
  ulong capacityRaw=U(entries+24);if(capacityRaw<1||capacityRaw>131072)throw new IOException("Mission dictionary capacity is invalid");int capacity=(int)capacityRaw;if(count<1||count>capacity||free<0||free>count)throw new IOException("Mission dictionary capacity is invalid");
  int hash=integer.HasValue?integer.Value&0x7fffffff:EventMissionStringHash(text),bucket=hash%bucketCount,index=I(buckets+32+(ulong)bucket*4)-1;
  ulong found=0;var visited=new HashSet<int>();
  while(index!=-1){
   if(index<0||index>=count||!visited.Add(index)||visited.Count>128)throw new IOException("Mission dictionary chain is invalid");
   ulong entry=entries+32+(ulong)index*24;var b=R(entry,24);int entryHash=BitConverter.ToInt32(b,0),next=BitConverter.ToInt32(b,4);
   if(entryHash<0||entryHash%bucketCount!=bucket)throw new IOException("Mission dictionary bucket disagrees");
   bool keyMatches=integer.HasValue?BitConverter.ToInt32(b,8)==integer.Value:String(BitConverter.ToUInt64(b,8))==text;
   if(keyMatches){if(entryHash!=hash||found!=0)throw new IOException("Mission dictionary key is ambiguous");found=BitConverter.ToUInt64(b,16);Object(found,valueType);}
   index=next;
  }
  if(found==0)throw new IOException("Required mission dictionary key is missing");return found;
 }
 int[] MissionIntArray(ulong owner,string field){
  ulong array=P(owner,field);Object(array,"Int32[]");ulong countRaw=U(array+24);if(countRaw>64)throw new IOException("Mission target array is unsupported");int count=(int)countRaw;
  if(count==0)return Array.Empty<int>();var bytes=R(array+32,count*4);return Enumerable.Range(0,count).Select(i=>BitConverter.ToInt32(bytes,i*4)).ToArray();
 }
 void MissionTargets(ulong owner,string field,params int[] expected){if(!MissionIntArray(owner,field).SequenceEqual(expected))throw new IOException("Required mission target links changed: "+field);}
 ulong ReadRequiredMissionDetail(ulong master,int id){
  ulong lookup=P(master,"_lookup");
  if(lookup!=0)return MissionDictionaryValue(lookup,null,id.ToString(System.Globalization.CultureInfo.InvariantCulture),"EventMissionCondDetailEntity");
  // This optional game-side index is not initialized at fresh login.
  // Read its owned, bounded typed source list; never bypass a broken index.
  ulong found=0;
  foreach(ulong row in Entities(master,6000)){
   Object(row,"EventMissionCondDetailEntity");if(N(row,"id")!=id)continue;
   if(found!=0)throw new IOException("Required mission detail source is duplicated");found=row;
  }
  if(found==0)throw new IOException("Required mission detail source is missing");return found;
 }
 public RequiredMissionObjective ReadEventRequiredMissionObjective(int warId,int eventId){
  observed.Clear();classes.Clear();offsets.Clear();if(warId!=9206||eventId!=80632)return null;
  ulong cm=Master("mstEventMissionCondition","EventMissionConditionMaster");
  ulong conditions=MissionDictionaryValue(P(cm,"missionIdToEventMissionConditionEntityListDictionary"),80632003,null,"List`1");var rows=List(conditions,8);
  if(rows.Length!=2)throw new IOException("Required mission condition count changed");ulong condition=0;
  foreach(ulong row in rows){Object(row,"EventMissionConditionEntity");if(N(row,"missionId")!=80632003||N(row,"missionTargetId")!=eventId||N(row,"condGroup")!=1||N(row,"flag")!=0)throw new IOException("Foreign required mission condition");
   if(N(row,"id")==80632005){if(N(row,"missionProgressType")!=3||N(row,"condType")!=1||N(row,"targetNum")!=1)throw new IOException("Required mission release condition changed");MissionTargets(row,"targetIds",94162302);}
   else if(N(row,"id")==80632006){if(condition!=0||N(row,"missionProgressType")!=4||N(row,"condType")!=22||N(row,"targetNum")!=3)throw new IOException("Required mission objective changed");MissionTargets(row,"targetIds",80632001);condition=row;}
   else throw new IOException("Unknown required mission condition");
  }
  if(condition==0)throw new IOException("Required mission objective is missing");
  ulong detail=ReadRequiredMissionDetail(Master("mstEventMissionConditionDetail","EventMissionCondDetailMaster"),80632001);
  if(N(detail,"id")!=80632001||N(detail,"missionTargetId")!=eventId||N(detail,"missionCondType")!=10||N(detail,"logicType")!=1||N(detail,"conditionLinkType")!=2)throw new IOException("Required mission detail changed");
  MissionTargets(detail,"targetIds",94162800,94162801,94162802);MissionTargets(detail,"targetEventIds",eventId);MissionTargets(detail,"addTargetIds");MissionTargets(detail,"targetQuestIndividualities");
  ulong qm=Master("mstQuest","QuestMaster"),quest=0;int i=0;
  foreach(int id in new[]{94162800,94162801,94162802}){ulong q=MissionDictionaryValue(P(qm,"_lookup"),null,id.ToString(System.Globalization.CultureInfo.InvariantCulture),"QuestEntity");
   if(N(q,"id")!=id||N(q,"spotId")!=920600||N(q,"type")!=5||N(q,"afterClear")!=3||N(q,"consumeType")!=1||N(q,"actConsume")!=30+5*i||(U(At(q,"flag"))&16396)!=0)throw new IOException("Required mission quest source changed");if(i++==0)quest=q;
  }
  ulong spot=MissionDictionaryValue(P(Master("mstSpot","SpotMaster"),"_lookup"),null,"920600","SpotEntity");
  if(N(spot,"id")!=920600||N(spot,"warId")!=warId||N(spot,"mapId")!=9206||String(P(spot,"name"))!="浅草")throw new IOException("Required mission spot changed");
  var users=Entities(Master("userGame","UserGameMaster"),2);if(users.Length!=1)throw new IOException("Required mission user is ambiguous");Object(users[0],"UserGameEntity");ulong owner=P(users[0],"userId");if(owner==0)throw new IOException("Required mission user is missing");
  var result=new RequiredMissionObjective{Owner=owner,WarId=warId,EventId=eventId,MissionId=80632003,ConditionId=80632006,DetailId=80632001,QuestId=94162800,SpotId=920600,Target=3,Count=-1,Condition=condition,Detail=detail,QuestEntity=quest,SpotEntity=spot};
  foreach(ulong user in Entities(Master("userEventMissionConditionDetail","UserEventMissionCondDetailMaster"),10000)){
   Object(user,"UserEventMissionCondDetailEntity");if(P(user,"userId")!=owner)throw new IOException("Foreign required mission counter owner");
   if(N(user,"missionTargetId")!=eventId||N(user,"conditionDetailId")!=80632001)continue;
   if(result.CounterPresent)throw new IOException("Required mission counter is duplicated");
   var field=Object(user).Fields.Single(x=>x.Name=="progressNum");byte type=R(field.Type+10,1)[0];long n=type==8?N(user,"progressNum"):type==10?BitConverter.ToInt64(R(At(user,"progressNum"),8),0):throw new IOException("Unsupported mission counter scalar");
   if(n<0||n>int.MaxValue)throw new IOException("Required mission counter is invalid");result.Count=(int)n;result.CounterPresent=true;result.UserCounter=user;
  }
  VerifySnapshot();return result;
 }
}
