using System;
using System.Collections.Generic;
using System.IO;
using System.Reflection;

// Offline memory model for the real SupportReader.Row implementation.
public static class NpcSupportRowFixture {
 public static FgoSupportReader.Candidate Read(string scenario) {
  var memory=new Dictionary<ulong,byte>();var types=new Dictionary<ulong,FgoGuestMemory.ClassSpec>();
  void Put(ulong a,byte[] bytes){for(int i=0;i<bytes.Length;i++)memory[a+(ulong)i]=bytes[i];}
  void U(ulong a,ulong value)=>Put(a,BitConverter.GetBytes(value));
  void I(ulong a,int value)=>Put(a,BitConverter.GetBytes(value));
  byte[] Read(ulong a,int n){var bytes=new byte[n];for(int i=0;i<n;i++)memory.TryGetValue(a+(ulong)i,out bytes[i]);return bytes;}
  ulong nextType=0x10000;
  FgoGuestMemory.ClassSpec Type(string name,params string[] fields){
   var type=new FgoGuestMemory.ClassSpec{Address=nextType,Name=name};nextType+=0x1000;
   for(int i=0;i<fields.Length;i++)type.Fields.Add(new FgoGuestMemory.FieldSpec{Name=fields[i],Offset=16+i*8});types[type.Address]=type;return type;
  }
  ulong At(ulong a,FgoGuestMemory.ClassSpec type,string name)=>a+(ulong)type.Fields.Find(x=>x.Name==name).Offset;
  var itemType=Type("FollowerSelectItemListViewItem","sortIndex","<Option>k__BackingField","<IsRecommendFollower>k__BackingField","followerInfo","servantEntity","index","<IsGrandSupport>k__BackingField","isNpc","hp","atk","supportDeckId","openClassBoardNum","openGrandClassBoardNum","followerIndex","followerClassId","isQuestRestriction","isUniqueSvtRestriction","isUniqueIndividualityRestriction","<IsSlotRestriction>k__BackingField","<IsClassRestriction>k__BackingField","<IsGrandServantRestrictionSupport>k__BackingField","<IsDataLost>k__BackingField","viewObject");
  var followerType=Type("FollowerInfo","userId","userName","userLv","message","npcFollowerSvtId","npcInitIdx","userSvtLeaderHash","eventUserSvtLeaderHash","userSvtGrandHash");
  var servantType=Type("ServantEntity","id","battleName","classId");
  var leaderType=Type("ServantLeaderInfo","userId","svtId","npcFlag","supportDeckId","classId","baseServantEntity","hp","atk","lv","limitCount","dispLimitCount","treasureDeviceId","treasureDeviceLv","skillId1","skillLv1","skillId2","skillLv2","skillId3","skillLv3","appendPassiveSkill","equipTarget1","equipTarget2","equipTarget3");
  var arrayType=Type("ServantLeaderInfo[]");var stringType=Type("String","_stringLength","_firstChar");
  stringType.Fields[1].Offset=20;
  const ulong item=0x30000,follower=0x31000,servant=0x32000,leader=0x33000,array=0x34000,option=0x35000,name=0x36000,otherArray=0x37000,otherLeader=0x38000;
  U(item,itemType.Address);U(follower,followerType.Address);U(servant,servantType.Address);U(leader,leaderType.Address);U(array,arrayType.Address);U(name,stringType.Address);
  I(name+16,3);Put(name+20,System.Text.Encoding.Unicode.GetBytes("NPC"));
  U(At(item,itemType,"<Option>k__BackingField"),option);U(At(item,itemType,"followerInfo"),follower);U(At(item,itemType,"servantEntity"),servant);
  Put(At(item,itemType,"isNpc"),new byte[]{1});I(At(item,itemType,"hp"),13537);I(At(item,itemType,"atk"),12016);I(At(item,itemType,"followerClassId"),7);
  U(At(follower,followerType,"userId"),1000);U(At(follower,followerType,"userName"),name);I(At(follower,followerType,"npcFollowerSvtId"),94164002);
  U(At(follower,followerType,"userSvtLeaderHash"),array);U(At(follower,followerType,"eventUserSvtLeaderHash"),array);U(array+24,1);U(array+32,leader);
  I(At(servant,servantType,"id"),105900);U(At(servant,servantType,"battleName"),name);I(At(servant,servantType,"classId"),10);
  U(At(leader,leaderType,"userId"),1000);I(At(leader,leaderType,"svtId"),105900);I(At(leader,leaderType,"npcFlag"),1);I(At(leader,leaderType,"supportDeckId"),1);
  U(At(leader,leaderType,"baseServantEntity"),servant);I(At(leader,leaderType,"hp"),13537);I(At(leader,leaderType,"atk"),12016);I(At(leader,leaderType,"lv"),90);I(At(leader,leaderType,"treasureDeviceLv"),3);
  int version=0,quest=0,phase=0;
  if(scenario.StartsWith("tenth-")){
   version=scenario=="tenth-wrong-build"?505:506;quest=scenario=="tenth-wrong-quest"?94164011:94164010;phase=scenario=="tenth-wrong-phase"?2:1;
   int servantId=scenario=="tenth-second"?604000:scenario=="tenth-third"?104400:702900;
   int master=scenario=="tenth-second"?94164007:scenario=="tenth-third"?94164006:94164008;
   int servantClass=scenario=="tenth-second"?6:scenario=="tenth-third"?1:7;
   I(At(item,itemType,"followerClassId"),9);I(At(follower,followerType,"npcFollowerSvtId"),master);
   I(At(servant,servantType,"id"),servantId);I(At(leader,leaderType,"svtId"),servantId);
   I(At(servant,servantType,"classId"),servantClass);
   if(scenario=="tenth-wrong-master")I(At(follower,followerType,"npcFollowerSvtId"),94164005);
   if(scenario=="tenth-wrong-class")I(At(servant,servantType,"classId"),10);
  }
  switch(scenario){
   case "all-tab":I(At(item,itemType,"followerClassId"),8);break;
   case "unknown-tab":I(At(item,itemType,"followerClassId"),6);break;
   case "zero-tab":I(At(item,itemType,"followerClassId"),0);break;
   case "negative-tab":I(At(item,itemType,"followerClassId"),-1);break;
   case "npc-grand":Put(At(item,itemType,"<IsGrandSupport>k__BackingField"),new byte[]{1});break;
   case "npc-deck":I(At(item,itemType,"supportDeckId"),1);break;
   case "zero-master":I(At(follower,followerType,"npcFollowerSvtId"),0);break;
   case "negative-master":I(At(follower,followerType,"npcFollowerSvtId"),-1);break;
   case "init-index":I(At(follower,followerType,"npcInitIdx"),1);break;
   case "bad-index":I(At(item,itemType,"followerIndex"),512);break;
   case "recommended":Put(At(item,itemType,"<IsRecommendFollower>k__BackingField"),new byte[]{1});break;
   case "foreign-option":U(At(item,itemType,"<Option>k__BackingField"),option+8);break;
   case "wrong-sort":I(At(item,itemType,"sortIndex"),1);break;
   case "leader-user":U(At(leader,leaderType,"userId"),1001);break;
   case "leader-servant":I(At(leader,leaderType,"svtId"),700500);break;
   case "leader-not-npc":I(At(leader,leaderType,"npcFlag"),0);break;
   case "leader-class":I(At(leader,leaderType,"classId"),7);break;
   case "leader-deck":I(At(leader,leaderType,"supportDeckId"),0);break;
   case "leader-entity":U(At(leader,leaderType,"baseServantEntity"),servant+8);break;
   case "hp-mismatch":I(At(leader,leaderType,"hp"),13538);break;
   case "atk-mismatch":I(At(leader,leaderType,"atk"),12017);break;
   case "invalid-level":I(At(leader,leaderType,"lv"),0);break;
   case "invalid-np":I(At(leader,leaderType,"treasureDeviceLv"),6);break;
   case "invalid-skill":I(At(leader,leaderType,"skillLv1"),11);break;
   case "missing-leader":U(array+32,0);break;
   case "ambiguous-leader":
    Put(otherLeader,Read(leader,256));U(otherArray,arrayType.Address);U(otherArray+24,1);U(otherArray+32,otherLeader);U(At(follower,followerType,"userSvtLeaderHash"),otherArray);break;
   case "normal":
    Put(At(item,itemType,"isNpc"),new byte[]{0});I(At(item,itemType,"supportDeckId"),1);I(At(leader,leaderType,"npcFlag"),0);I(At(leader,leaderType,"classId"),7);break;
  }
  using var reader=new FgoSupportReader(Read,x=>types.TryGetValue(x,out var type)?type:throw new IOException("Unknown fixture type"));
  var bindingType=typeof(FgoSupportReader).GetNestedType("Binding",BindingFlags.NonPublic);
  var binding=Activator.CreateInstance(bindingType);
  bindingType.GetField("VersionCode").SetValue(binding,version);bindingType.GetField("QuestId").SetValue(binding,quest);bindingType.GetField("QuestPhase").SetValue(binding,phase);
  try{return (FgoSupportReader.Candidate)typeof(FgoSupportReader).GetMethod("Row",BindingFlags.NonPublic|BindingFlags.Instance).Invoke(reader,new object[]{binding,option,item,0,false});}
  catch(TargetInvocationException error){throw error.InnerException??error;}
 }
}
