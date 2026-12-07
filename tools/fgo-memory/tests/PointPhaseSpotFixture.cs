using System;
using System.Collections.Generic;
using System.IO;
using System.Reflection;
public static class PointPhaseSpotFixture {
 public static bool Run(string scenario){
  var mem=new Dictionary<ulong,byte>();var types=new Dictionary<ulong,FgoGuestMemory.ClassSpec>();
  void Put(ulong a,byte[] bytes){for(int i=0;i<bytes.Length;i++)mem[a+(ulong)i]=bytes[i];}
  void U(ulong a,ulong v)=>Put(a,BitConverter.GetBytes(v));void I(ulong a,int v)=>Put(a,BitConverter.GetBytes(v));
  byte[] Read(ulong a,int n){var b=new byte[n];for(int i=0;i<n;i++)mem.TryGetValue(a+(ulong)i,out b[i]);return b;}
  FgoGuestMemory.ClassSpec Type(ulong a,string name,params string[] fields){var t=new FgoGuestMemory.ClassSpec{Address=a,Name=name,InstanceSize=32};for(int i=0;i<fields.Length;i++)t.Fields.Add(new FgoGuestMemory.FieldSpec{Name=fields[i],Offset=16+i*8});types[a]=t;return t;}
  var it=Type(0x10000,"QuestInfo","questId","questPhase","phaseCount","<SpotInfo>k__BackingField","<WarInfo>k__BackingField","phaseInfoList");
  var qt=Type(0x11000,"QuestEntity","id","type","afterClear","consumeType","actConsume","flag","spotId","name");
  var st=Type(0x12000,"SpotInfo","spotId","questInfoList");var wt=Type(0x13000,"WarInfo","warId");var pt=Type(0x14000,"PhaseInfo","questId","phase");
  var dt=Type(0x15000,"QuestPhaseDetailEntity","questId","phase","consumeType","actConsume","flag","spotId");var lt=Type(0x16000,"List`1","_size","_items");var at=Type(0x17000,"Object[]");
  const ulong info=0x20000,quest=0x21000,spot=0x22000,war=0x23000,p1=0x24000,p2=0x25000,d1=0x26000,d2=0x27000,ql=0x28000,qa=0x29000,pl=0x30000,pa=0x31000;
  foreach(var pair in new[]{(info,it),(quest,qt),(spot,st),(war,wt),(p1,pt),(p2,pt),(d1,dt),(d2,dt),(ql,lt),(pl,lt),(qa,at),(pa,at)})U(pair.Item1,pair.Item2.Address);
  I(info+16,94164001);I(info+24,1);I(info+32,2);U(info+40,spot);U(info+48,war);U(info+56,pl);
  I(quest+16,94164001);I(quest+24,1);I(quest+32,1);I(quest+40,1);I(quest+48,5);U(quest+56,562949953421312);I(quest+64,920700);
  I(spot+16,920701);U(spot+24,ql);I(war+16,9208);I(ql+16,1);U(ql+24,qa);U(qa+24,1);U(qa+32,info);
  I(pl+16,2);U(pl+24,pa);U(pa+24,2);U(pa+32,p1);U(pa+40,p2);I(p1+16,94164001);I(p1+24,1);I(p2+16,94164001);I(p2+24,2);
  I(d1+16,94164001);I(d1+24,1);I(d1+32,1);I(d1+40,0);U(d1+48,2);I(d1+56,920700);
  I(d2+16,94164001);I(d2+24,2);I(d2+32,1);I(d2+40,5);U(d2+48,562949953421312);I(d2+56,920701);
  int warId=9208,eventId=80639,spotId=920701;ulong[] details={d1,d2};
  if(scenario.StartsWith("story-")){
   foreach(ulong a in new[]{info,quest,p1,p2,d1,d2})I(a+16,94164005);
   I(quest+48,0);U(quest+56,2);I(quest+64,920701);I(d1+56,920701);I(d2+56,920702);I(d2+40,0);U(d2+48,2);I(spot+16,920702);spotId=920702;
  }
  if(scenario.StartsWith("seventh-",StringComparison.Ordinal)){
   foreach(ulong a in new[]{info,quest,p1,p2,d1,d2})I(a+16,94164007);
   var text=Type(0x18000,"String");const ulong name=0x32000;U(name,text.Address);string value=scenario=="seventh-name"?"another main":"第７話 禁門チキンレース";I(name+16,value.Length);Put(name+20,System.Text.Encoding.Unicode.GetBytes(value));U(quest+72,name);
   I(quest+64,920703);I(spot+16,920704);spotId=920704;I(d1+40,5);I(d1+56,920703);U(d1+48,18577348462903296UL);I(d2+40,0);I(d2+56,920704);U(d2+48,2);
  }
  switch(scenario){
   case "war":warId++;break;case "event":eventId++;break;case "spot-argument":spotId++;break;
   case "quest-info-id":I(info+16,94164002);break;case "completed-negative":I(info+24,-1);break;case "completed-final":I(info+24,2);break;
   case "count-mismatch":I(info+32,3);break;case "quest-type":I(quest+24,5);break;case "repeatable":I(quest+32,3);break;case "quest-currency":I(quest+40,2);break;case "quest-cost":I(quest+48,40);break;case "quest-raid-flag":U(quest+56,4);break;
   case "info-spot":U(info+40,spot+8);break;case "info-war":U(info+48,war+8);break;case "war-owner":I(war+16,9209);break;case "spot-list":U(qa+32,info+8);break;
   case "phase-count":I(pl+16,1);break;case "phase-quest":I(p2+16,94164002);break;case "phase-duplicate":I(p2+24,1);break;case "phase-range":I(p2+24,3);break;
   case "detail-missing":details=new[]{d1};break;case "detail-quest":I(d2+16,94164002);break;case "detail-phase":I(d2+24,1);break;case "detail-currency":I(d2+32,2);break;case "detail-cost":I(d2+40,40);break;case "detail-raid-flag":U(d2+48,4);break;case "detail-zero-spot":I(d2+56,0);break;
   case "initial-spot":I(d1+56,920702);break;case "destination":I(d2+56,920702);break;
   case "story-cost":I(d2+40,5);break;case "story-base-cost":I(quest+48,5);break;case "story-mixed-quest":U(quest+56,562949953421314);break;case "story-mixed-phase":U(d2+48,562949953421314);break;case "story-plain-phase":U(d2+48,0);break;case "story-raid-phase":U(d2+48,4);break;case "story-destination":I(d2+56,920701);break;
   case "seventh-uncompleted":I(info+24,0);break;case "seventh-future-flag":U(d2+48,18577348462903296UL);break;case "seventh-first-spot":I(d1+56,920702);break;case "seventh-more-flags":U(d1+48,18577348462903300UL);break;case "seventh-first-cost":I(d1+40,0);break;case "seventh-second-cost":I(d2+40,5);break;
  }
  var r=new FgoFlowReader(Read,a=>types.TryGetValue(a,out var t)?t:throw new IOException("Unknown phase fixture type"),0,0,0);
  try{return (bool)typeof(FgoFlowReader).GetMethod("ValidatePointEventPhaseSpotSource",BindingFlags.NonPublic|BindingFlags.Instance).Invoke(r,new object[]{info,quest,spot,war,spotId,warId,eventId,details});}
  catch(TargetInvocationException e){throw e.InnerException??e;}
 }
}
