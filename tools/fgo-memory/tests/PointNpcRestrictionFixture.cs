using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
public static class PointNpcRestrictionFixture {
 public static void Run(string scenario){
  var memory=new Dictionary<ulong,byte>();var types=new Dictionary<ulong,FgoGuestMemory.ClassSpec>();ulong next=0x20000;
  void Put(ulong a,byte[] b){for(int i=0;i<b.Length;i++)memory[a+(ulong)i]=b[i];}
  void U(ulong a,ulong v)=>Put(a,BitConverter.GetBytes(v));void I(ulong a,int v)=>Put(a,BitConverter.GetBytes(v));
  byte[] Read(ulong a,int n){var b=new byte[n];for(int i=0;i<n;i++)memory.TryGetValue(a+(ulong)i,out b[i]);return b;}
  FgoGuestMemory.ClassSpec Type(ulong a,string name,params string[] fields){var c=new FgoGuestMemory.ClassSpec{Address=a,Name=name,InstanceSize=32};for(int i=0;i<fields.Length;i++)c.Fields.Add(new FgoGuestMemory.FieldSpec{Name=fields[i],Offset=16+i*8});types[a]=c;return c;}
  var rt=Type(0x10000,"QuestRestrictionInfo","eventId","questId","questPhase","eventDeckNum","servantNumMax","isFixedMyServantPosition","isMyServantOrNpc","isNotTransitionSupportList","isNpcMultipleBattle","isNpcOnlyBattle","isNpcEditablePos","isSupportOnly","isFixedSupportPosition","isAllOutBattle","isDataLostBattle","fixedMyServantPositionRestrictionEntity","servantNumRestrictionEntity","myServantOrNpcRestrictionEntityList","deckNpcInfoList");
  var ruleType=Type(0x11000,"RestrictionEntity","id","type","rangeType","name","targetVals","targetVals2");var ints=Type(0x12000,"Int32[]");var str=Type(0x13000,"String");var list=Type(0x14000,"List`1","_items","_size");var array=Type(0x15000,"RestrictionEntity[]");
  ulong New(FgoGuestMemory.ClassSpec c){ulong a=next;next+=0x1000;U(a,c.Address);return a;}
  ulong At(ulong a,FgoGuestMemory.ClassSpec c,string field)=>a+(ulong)c.Fields.Single(f=>f.Name==field).Offset;
  ulong Numbers(params int[] values){ulong a=New(ints);U(a+24,(ulong)values.Length);for(int i=0;i<values.Length;i++)I(a+32+(ulong)i*4,values[i]);return a;}
  ulong Text(string value){ulong a=New(str);I(a+16,value.Length);Put(a+20,System.Text.Encoding.Unicode.GetBytes(value));return a;}
  ulong Rule(int id,int kind,int range,string name,int[] targets,int[] positions){ulong a=New(ruleType);I(At(a,ruleType,"id"),id);I(At(a,ruleType,"type"),kind);I(At(a,ruleType,"rangeType"),range);U(At(a,ruleType,"name"),Text(name));U(At(a,ruleType,"targetVals"),Numbers(targets));U(At(a,ruleType,"targetVals2"),positions.Length==0?0:Numbers(positions));return a;}
  ulong restriction=New(rt),fixedRule=Rule(94164002,8,0,"松永久秀\nスターティングメンバー出撃必須",new[]{705500},Array.Empty<int>()),countRule=Rule(94164001,10,1,"2騎のみ出撃可能",new[]{2},Array.Empty<int>()),npcRule=Rule(94164003,12,1,"沖田総司〔オルタ〕(セイバー)\nスターティングメンバー出撃必須",new[]{105100},new[]{2});
  foreach(var p in new[]{("eventId",80639),("questId",94164003),("questPhase",1),("eventDeckNum",94164002),("servantNumMax",2)})I(At(restriction,rt,p.Item1),p.Item2);
  foreach(string f in new[]{"isFixedMyServantPosition","isMyServantOrNpc","isNotTransitionSupportList"})Put(At(restriction,rt,f),new byte[]{1});
  U(At(restriction,rt,"fixedMyServantPositionRestrictionEntity"),fixedRule);U(At(restriction,rt,"servantNumRestrictionEntity"),countRule);
  ulong rules=New(list),entries=New(array);U(entries+24,1);U(entries+32,npcRule);U(At(rules,list,"_items"),entries);I(At(rules,list,"_size"),1);U(At(restriction,rt,"myServantOrNpcRestrictionEntityList"),rules);
  if(scenario.StartsWith("flag:"))Put(At(restriction,rt,scenario.Substring(5)),new byte[]{1});
  else if(scenario.StartsWith("missing:"))Put(At(restriction,rt,scenario.Substring(8)),new byte[]{0});
  else switch(scenario){
   case "event":I(At(restriction,rt,"eventId"),80632);break;case "quest":I(At(restriction,rt,"questId"),94164002);break;case "phase":I(At(restriction,rt,"questPhase"),2);break;case "deck":I(At(restriction,rt,"eventDeckNum"),94164003);break;case "party-size":I(At(restriction,rt,"servantNumMax"),6);break;
   case "fixed-servant":U(At(fixedRule,ruleType,"targetVals"),Numbers(105100));break;case "fixed-name":U(At(fixedRule,ruleType,"name"),Text("別の制限"));break;case "fixed-range":I(At(fixedRule,ruleType,"rangeType"),1);break;
   case "npc-servant":U(At(npcRule,ruleType,"targetVals"),Numbers(105101));break;case "npc-position":U(At(npcRule,ruleType,"targetVals2"),Numbers(1));break;case "npc-type":I(At(npcRule,ruleType,"type"),8);break;case "npc-id":I(At(npcRule,ruleType,"id"),94164004);break;
   case "count-target":U(At(countRule,ruleType,"targetVals"),Numbers(3));break;case "count-rule":U(At(restriction,rt,"servantNumRestrictionEntity"),fixedRule);break;case "empty-npc":I(At(rules,list,"_size"),0);break;case "duplicate-npc":I(At(rules,list,"_size"),2);U(entries+24,2);U(entries+40,npcRule);break;
   case "foreign-restriction-type":rt.Name="Other";break;case "foreign-rule-type":ruleType.Name="Other";break;case "foreign-list-type":list.Name="Other";break;
  }
  var reader=new FgoFlowReader(Read,a=>types.TryGetValue(a,out var c)?c:throw new IOException("Unknown NPC fixture type"),0,0,0);
  object Invoke(string method,params object[] args){try{return typeof(FgoFlowReader).GetMethod(method,BindingFlags.Instance|BindingFlags.NonPublic).Invoke(reader,args);}catch(TargetInvocationException e){throw e.InnerException??e;}}
  if(!scenario.StartsWith("slot-")){Invoke("ValidatePointNpcRestriction",restriction);return;}
  var rowType=Type(0x16000,"PartyOrganizationListViewItem","isMyServantOrNpcRestriction","followerClassId","followerGrandGraphId","followerIndex");
  var followerType=Type(0x17000,"FollowerInfo","npcFollowerSvtId","npcInitIdx","userId","eventUserSvtLeaderHash","userSvtLeaderHash");
  var leadersType=Type(0x18000,"ServantLeaderInfo[]");var followersType=Type(0x19000,"FollowerInfo[]");
  var leaderType=Type(0x1a000,"ServantLeaderInfo","userId","npcFlag","classId","supportDeckId","svtId","baseServantEntity");
  var servantType=Type(0x1b000,"ServantEntity","id","baseSvtId");servantType.Fields[1].Offset=32;
  foreach(var f in servantType.Fields)f.Type=0x1c000;U(0x1c000,0x1d000);Put(0x1c00a,new byte[]{0x11});
  ulong row=New(rowType),follower=New(followerType),leader=New(leaderType),definition=New(servantType),deck=New(followersType),eventLeaders=New(leadersType),normalLeaders=New(leadersType);
  void Set(ulong a,FgoGuestMemory.ClassSpec c,string f,ulong v)=>U(At(a,c,f),v);
  Put(At(row,rowType,"isMyServantOrNpcRestriction"),new byte[]{1});Set(follower,followerType,"npcFollowerSvtId",94164005);Set(follower,followerType,"userId",1000);
  Set(restriction,rt,"deckNpcInfoList",deck);U(deck+24,6);U(deck+40,follower);
  foreach(ulong a in new[]{eventLeaders,normalLeaders}){U(a+24,1);U(a+32,leader);}
  Set(follower,followerType,"eventUserSvtLeaderHash",eventLeaders);Set(follower,followerType,"userSvtLeaderHash",normalLeaders);
  Set(leader,leaderType,"userId",1000);Set(leader,leaderType,"npcFlag",1);Set(leader,leaderType,"supportDeckId",1);Set(leader,leaderType,"baseServantEntity",definition);I(At(leader,leaderType,"svtId"),444444);I(At(leader,leaderType,"svtId")+4,444444^105100);
  I(At(definition,servantType,"id"),444444);I(At(definition,servantType,"id")+4,444444^105100);Put(At(definition,servantType,"id")+12,new byte[]{1});
  var member=new FgoFlowReader.PointNpcMember{Row=row,Follower=follower,Base=definition,NpcMasterId=94164005,Position=1,ServantId=105100,IsFollower=true};
  switch(scenario){
   case "slot-position":member.Position=0;break;case "slot-owned":member.Entity=1;break;case "slot-not-follower":member.IsFollower=false;break;case "slot-fixed":member.IsFixNpc=true;break;case "slot-master":member.NpcMasterId++;break;case "slot-servant":member.ServantId++;break;
   case "slot-rule":Put(At(row,rowType,"isMyServantOrNpcRestriction"),new byte[]{0});break;case "slot-class":Set(row,rowType,"followerClassId",8);break;case "slot-grand":Set(row,rowType,"followerGrandGraphId",1);break;case "slot-index":Set(row,rowType,"followerIndex",1);break;
   case "slot-deck-position":U(deck+40,0);U(deck+32,follower);break;case "slot-extra-source":U(deck+32,follower);break;case "slot-deck-size":U(deck+24,1);break;case "slot-foreign-master":Set(follower,followerType,"npcFollowerSvtId",94164006);break;case "slot-foreign-user":Set(follower,followerType,"userId",1001);break;case "slot-init-index":Set(follower,followerType,"npcInitIdx",1);break;
   case "slot-route":U(normalLeaders+32,0);break;case "slot-npc-flag":Set(leader,leaderType,"npcFlag",0);break;case "slot-leader-user":Set(leader,leaderType,"userId",1001);break;case "slot-leader-class":Set(leader,leaderType,"classId",8);break;case "slot-leader-deck":Set(leader,leaderType,"supportDeckId",2);break;case "slot-leader-servant":I(At(leader,leaderType,"svtId")+4,444444^105101);break;case "slot-leader-base":Set(leader,leaderType,"baseServantEntity",definition+8);break;
   case "slot-definition-init":Put(At(definition,servantType,"id")+12,new byte[]{0});break;case "slot-definition-fake":I(At(definition,servantType,"id")+8,1);break;case "slot-definition-type":Put(0x1c00a,new byte[]{0});break;
  }
  int id=(int)Invoke("PointNpcServantDefinitionId",definition);if(id!=105100)throw new IOException("NPC definition differs");
  Invoke("ValidatePointNpcDeckSlot",restriction,member);
 }
}
