using System;using System.Collections.Generic;using System.IO;using System.Reflection;
public static class PointFarmGateFixture {
 public static FgoFlowReader.EventQuest Run(string scenario){
  bool ninth=scenario.StartsWith("ninth-",StringComparison.Ordinal);if(ninth)scenario=scenario.Substring(6);
  var bytes=new Dictionary<ulong,byte>();var types=new Dictionary<ulong,FgoGuestMemory.ClassSpec>();
  void Put(ulong a,byte[] b){for(int i=0;i<b.Length;i++)bytes[a+(ulong)i]=b[i];}void U(ulong a,ulong v)=>Put(a,BitConverter.GetBytes(v));void I(ulong a,int v)=>Put(a,BitConverter.GetBytes(v));
  byte[] Read(ulong a,int n){var b=new byte[n];for(int i=0;i<n;i++)bytes.TryGetValue(a+(ulong)i,out b[i]);return b;}
  FgoGuestMemory.ClassSpec Type(ulong a,string name,params string[] fields){var t=new FgoGuestMemory.ClassSpec{Address=a,Name=name};for(int i=0;i<fields.Length;i++)t.Fields.Add(new FgoGuestMemory.FieldSpec{Name=fields[i],Offset=16+i*8});types[a]=t;return t;}
  var it=Type(0x10000,"QuestInfo","questId","questEnt","warId","<SpotInfo>k__BackingField","<WarInfo>k__BackingField","questPhase","phaseCount","touchType","dispType","<QuestReleaseType>k__BackingField","<QuestReleaseTargetID>k__BackingField","<QuestReleaseValue>k__BackingField");
  var qt=Type(0x11000,"QuestEntity","id","type","afterClear","spotId","consumeType","actConsume","flag","name","chapterId","priority");var st=Type(0x12000,"SpotInfo","spotId");var wt=Type(0x13000,"WarInfo","warId");var text=Type(0x14000,"String");
  const ulong info=0x20000,quest=0x21000,spot=0x22000,war=0x23000,empty=0x24000;
  foreach(var p in new[]{(info,it),(quest,qt),(spot,st),(war,wt),(empty,text)})U(p.Item1,p.Item2.Address);
  I(info+16,94164006);U(info+24,quest);I(info+32,9208);U(info+40,spot);U(info+48,war);I(info+64,2);I(info+80,2);
  I(info+88,85);I(info+96,80639);I(info+104,75000);
  I(quest+16,94164006);I(quest+24,1);I(quest+32,1);I(quest+40,920702);I(quest+48,1);U(quest+64,2);U(quest+72,empty);I(quest+88,1);I(spot+16,920702);I(war+16,9208);
  if(ninth){I(info+16,94164009);I(quest+16,94164009);I(info+64,1);I(quest+40,920722);I(spot+16,920722);I(info+104,140000);}
  switch(scenario){
   case "info-id":I(info+16,94164007);break;case "entity-id":I(quest+16,94164007);break;case "entity-link":U(info+24,quest+8);break;case "war":I(info+32,9209);break;case "war-source":I(war+16,9209);break;case "spot":I(spot+16,920701);break;case "spot-link":U(info+40,spot+8);break;case "war-link":U(info+48,war+8);break;
   case "phase":I(info+56,1);break;case "count":I(info+64,3);break;case "touch":I(info+72,1);break;case "display":I(info+80,1);break;case "type":I(quest+24,5);break;case "after":I(quest+32,3);break;case "source-spot":I(quest+40,920701);break;case "currency":I(quest+48,2);break;case "cost":I(quest+56,40);break;case "flags":U(quest+64,4);break;
   case "updated-name":string updated="第６話 わけありダンジョン";I(empty+16,updated.Length);Put(empty+20,System.Text.Encoding.Unicode.GetBytes(updated));break;
   case "release-type":I(info+88,84);break;case "release-event":I(info+96,80640);break;case "release-value":I(info+104,70000);break;
   case "date":I(info+88,12);I(info+96,0);I(info+104,0);break;
   case "name":I(empty+16,1);Put(empty+20,new byte[]{88,0});break;case "null-name":U(quest+72,0);break;case "info-type":it.Name="Other";break;
  }
  if(scenario.StartsWith("main-",StringComparison.Ordinal)){
   string updated="第６話 わけありダンジョン";I(empty+16,updated.Length);Put(empty+20,System.Text.Encoding.Unicode.GetBytes(updated));I(info+72,1);I(info+80,1);I(info+88,0);I(info+96,0);I(info+104,0);
   switch(scenario){case "main-phase":I(info+56,1);break;case "main-locked":I(info+72,0);I(info+80,2);break;case "main-release":I(info+88,85);break;case "main-empty":I(empty+16,0);break;case "main-war":I(info+32,9209);break;case "main-cost":I(quest+56,5);break;}
  }
  var reader=new FgoFlowReader(Read,a=>types.TryGetValue(a,out var t)?t:throw new IOException("Unknown farm fixture class"),0,0,0);
  try{
   var result=(FgoFlowReader.EventQuest)typeof(FgoFlowReader).GetMethod(scenario.StartsWith("main-",StringComparison.Ordinal)?"ValidatePointFarmMainQuest505":"ValidatePointFarmGateQuest505",BindingFlags.NonPublic|BindingFlags.Instance).Invoke(reader,new object[]{info,quest,spot,war});
   if(scenario.StartsWith("rows-",StringComparison.Ordinal)){
    var rt=Type(0x15000,"QuestReleaseEntity","questId","type","targetId","value","imagePriority","closedMessageId");var rows=new ulong[]{0x30000,0x31000,0x32000,0x33000};
    int[][] values={new[]{0,0,0,5000,0},new[]{1,94164005,0,12000,0},new[]{12,0,0,10000,94164003},new[]{85,80639,75000,11000,94164002}};
    if(ninth)values=new[]{new[]{92,0,0,5000,31},new[]{1,94164008,0,12000,0},new[]{12,0,0,10000,94164005},new[]{85,80639,140000,11000,94164004}};
    for(int i=0;i<4;i++){U(rows[i],rt.Address);I(rows[i]+16,ninth?94164009:94164006);for(int j=0;j<5;j++)I(rows[i]+24+(ulong)j*8,values[i][j]);}
    switch(scenario){case "rows-count":Array.Resize(ref rows,3);break;case "rows-duplicate":rows[3]=rows[2];break;case "rows-quest":I(rows[3]+16,94164007);break;case "rows-type":I(rows[3]+24,86);break;case "rows-event":I(rows[3]+32,80640);break;case "rows-points":I(rows[3]+40,70000);break;case "rows-priority":I(rows[3]+48,10000);break;case "rows-message":I(rows[3]+56,0);break;case "rows-previous":I(rows[1]+32,94164004);break;}
    typeof(FgoFlowReader).GetMethod(ninth?"ValidatePointFarmNinthReleases505":"ValidatePointFarmGateReleases505",BindingFlags.NonPublic|BindingFlags.Instance).Invoke(reader,new object[]{rows});
   }
   return result;
  }catch(TargetInvocationException e){throw e.InnerException??e;}
 }
}
