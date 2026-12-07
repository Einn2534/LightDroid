using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

public sealed partial class FgoBattleReader {
 public sealed class SkillTargetEntry {public int DialogIndex,UniqueId,ServantId,Hp;public string Position;}
 public sealed class SkillTargetState {
  public string Status,Environment,DataAddress,WindowAddress,UseObjectAddress,ExecutionObjectAddress,BattlePhase,PlayerPhase,Title,SourcePosition;
  public int Turn,Wave,WindowState,SkillId,SkillNumber,SourceUniqueId,SourceServantId,Cooldown;
  public bool IsSelected,ExecutionMatchesPending;
  public bool ClosedUncommitted;
  public List<int> SelectedTargetIds=new List<int>();
  public List<int> ExecutedTargetIds=new List<int>();
  public List<SkillTargetEntry> Targets=new List<SkillTargetEntry>();
 }
 public static FgoBattleReader CreateSkillTargetReader(int pid,FgoGuestMemory.PagingRoot root,FgoGuestMemory.ClassSpec[] schema){
  return new FgoBattleReader((a,n)=>FgoGuestMemory.ReadVirtual(pid,root,a,n),a=>RestoreFieldNames(FgoGuestMemory.DescribeClass(pid,root,a,true),schema));
 }
 string SkillTargetPhase(ulong component,FgoGuestMemory.ClassSpec cc,string field){
  var maker=Pointer(component,cc,field);var mc=Object(maker,"PlayMakerFSM");var fsm=Pointer(maker,mc,"fsm");return ManagedString(Pointer(fsm,Object(fsm,"Fsm"),"activeStateName"));
 }
 int SkillTargetServantId(ulong actor,FgoGuestMemory.ClassSpec cl){int offset=Field(cl,"svtId");return I32(actor+(ulong)offset)^I32(actor+(ulong)offset+4);}
 public SkillTargetState ReadSkillTarget(ulong environment){
  var observed=new Dictionary<(ulong,int),byte[]>();
  byte[] Capture(ulong a,int n){var b=Read(a,n);var key=(a,n);if(observed.TryGetValue(key,out var old)&&!old.SequenceEqual(b))throw new IOException("Skill target state changed");observed[key]=b;return b;}
  var value=new FgoBattleReader(Capture,describe).ReadSkillTargetOnce(environment);
  foreach(var p in observed)if(!p.Value.SequenceEqual(Read(p.Key.Item1,p.Key.Item2)))throw new IOException("Skill target context changed during read");return value;
 }
 // The tenth act has exactly Iori and the fixed Yui supporter. Keep the
 // ordinary three-actor reader unchanged and expose this exact profile alone.
 public SkillTargetState ReadTenthIoriSkillTarget(ulong environment)=>ReadTenthIoriSkillState(environment,false);
 public SkillTargetState ReadTenthIoriCancelledSkill(ulong environment)=>ReadTenthIoriSkillState(environment,true);
 SkillTargetState ReadTenthIoriSkillState(ulong environment,bool cancelled){
  var observed=new Dictionary<(ulong,int),byte[]>();
  byte[] Capture(ulong a,int n){var b=Read(a,n);var key=(a,n);if(observed.TryGetValue(key,out var old)&&!old.SequenceEqual(b))throw new IOException("Tenth Iori skill state changed");observed[key]=b;return b;}
  var reader=new FgoBattleReader(Capture,describe);var value=reader.ReadSkillTargetOnce(environment,true);
  if(value.SourceUniqueId!=2||value.SourceServantId!=505400||value.SourcePosition!="center"||value.SkillId!=2317451||value.SkillNumber!=3)throw new IOException("Unsupported tenth Iori pending skill");
  if(cancelled){
   var ec=reader.Object(environment,"BattleFieldEnvironmentData");ulong perf=reader.Pointer(environment,ec,"<Perf>k__BackingField"),logic=reader.Pointer(environment,ec,"<Logic>k__BackingField");
   ulong status=reader.Pointer(perf,reader.Object(perf,"BattlePerformance"),"statusPerf"),player=reader.Pointer(status,reader.Object(status,"BattlePerformanceStatus"),"playerPerf");var pc=reader.Object(player,"BattlePerformancePlayer");
   ulong window=Convert.ToUInt64(value.WindowAddress.Substring(2),16);var wc=reader.Object(window,"BattleSelectServantWindow");ulong callback=reader.Pointer(window,wc,"selectCallBack");
   ulong title=reader.Pointer(window,wc,"title_label");
   ulong use=Convert.ToUInt64(value.UseObjectAddress.Substring(2),16),act=reader.Pointer(player,pc,"actSkillObject");var uc=reader.Class(reader.U64(use));
   if(act==0||reader.U64(act)!=uc.Address||reader.Pointer(player,pc,"tmp_useSkill")!=act||reader.Pointer(act,uc,"skillInfo")!=reader.Pointer(use,uc,"skillInfo"))throw new IOException("Tenth Iori prepared skill changed");
   ulong targets=reader.U64(act+(ulong)uc.Fields[1].Offset);reader.Object(targets,"Int32[]");
   if(reader.U64(targets+24)!=1||reader.I32(targets+32)!=-1||value.Status!="not-open"||value.BattlePhase!="Faze_Tactical"||value.PlayerPhase!="Wait_Select"||value.WindowState!=1||!value.IsSelected||value.Cooldown!=0||value.Turn!=1||value.Wave!=0||!value.SelectedTargetIds.SequenceEqual(new[]{-1})||reader.Pointer(window,wc,"battleData")!=0||reader.Pointer(title,reader.Object(title,"UILabel"),"panel")!=0||reader.Pointer(player,pc,"selectSvtWindow")!=window||reader.Pointer(callback,reader.Object(callback,"SelectServantCallBack"),"m_target")!=player||reader.Pointer(logic,reader.Object(logic,"BattleLogic"),"act_useSkill")!=0)throw new IOException("Tenth Iori pending skill is not closed and uncommitted");
   value.ClosedUncommitted=true;
  }
  foreach(var p in observed)if(!p.Value.SequenceEqual(Read(p.Key.Item1,p.Key.Item2)))throw new IOException("Tenth Iori skill changed during read");return value;
 }
 SkillTargetState ReadSkillTargetOnce(ulong env,bool tenthIori=false){
  var ec=Object(env,"BattleFieldEnvironmentData");var data=Pointer(env,ec,"<Data>k__BackingField");var dc=Object(data,"BattleData");
  var logic=Pointer(env,ec,"<Logic>k__BackingField");var lc=Object(logic,"BattleLogic");var perf=Pointer(env,ec,"<Perf>k__BackingField");var pc=Object(perf,"BattlePerformance");
  if(Native(data,dc)==0||Native(logic,lc)==0||Native(perf,pc)==0||Pointer(data,dc,"<FieldEnvData>k__BackingField")!=env||Pointer(logic,lc,"data")!=data||Pointer(perf,pc,"data")!=data)throw new IOException("Skill target battle owner is not live");
  if(tenthIori){
   var quest=Pointer(data,dc,"questphase_ent");var qc=Object(quest,"QuestPhaseEntity");
   if(Integer(quest,qc,"questId")!=94162310||Integer(quest,qc,"phase")!=4)throw new IOException("Foreign tenth Iori skill quest");
   var deployed=Pointer(data,dc,"p_entryid");Object(deployed,"Int32[]");
   if(U64(deployed+24)!=3||I32(deployed+32)!=1||I32(deployed+36)!=2||I32(deployed+40)!=-1)throw new IOException("Tenth Iori deployment changed");
   var party=Pointer(data,dc,"player_datalist");var partyClass=Object(party,"List`1");var all=References(Pointer(party,partyClass,"_items"),"BattleServantData[]",1024);
   if(Integer(party,partyClass,"_size")!=2||all.Length<2)throw new IOException("Tenth Iori actor count changed");
   for(int i=0;i<2;i++){var ac=Object(all[i],"BattleServantData");if(Integer(all[i],ac,"uniqueId")!=i+1||Pointer(all[i],ac,"<FieldEnvData>k__BackingField")!=env||SkillTargetServantId(all[i],ac)!=(i==0?106000:505400))throw new IOException("Tenth Iori actor identity changed");}
  }
  var status=Pointer(perf,pc,"statusPerf");var sc=Object(status,"BattlePerformanceStatus");
  var player=Pointer(status,sc,"playerPerf");var plc=Object(player,"BattlePerformancePlayer");
  if(Native(status,sc)==0||Native(player,plc)==0||Pointer(status,sc,"data")!=data||Pointer(player,plc,"data")!=data||Pointer(player,plc,"perf")!=perf)throw new IOException("Skill UI belongs to a different battle");
  var window=Pointer(status,sc,"selectSvtWindow");var wc=Object(window,"BattleSelectServantWindow");if(Native(window,wc)==0)throw new IOException("Target window is destroyed");
  var result=new SkillTargetState{Status="not-open",Environment=Hex(env),DataAddress=Hex(data),WindowAddress=Hex(window),Turn=Integer(data,dc,"turnCount"),Wave=Integer(data,dc,"wavecount"),BattlePhase=Phase(data,dc),PlayerPhase=SkillTargetPhase(player,plc,"myfsm"),WindowState=Integer(window,wc,"state"),IsSelected=Flag(window,wc,"isSelected")};
  // The shared target dialog binds its callback to either the servant UI or
  // the master UI. Never reuse the servant's last pending skill for a master.
  var callback=Pointer(window,wc,"selectCallBack");
  ulong callbackOwner=callback==0?0:Pointer(callback,Object(callback,"SelectServantCallBack"),"m_target");
  bool master=callbackOwner!=0&&Class(U64(callbackOwner)).Name=="BattlePerformanceMaster";
  if(master){
   var mc=Object(callbackOwner,"BattlePerformanceMaster");
   if(Pointer(status,sc,"masterPerf")!=callbackOwner||Native(callbackOwner,mc)==0||Pointer(callbackOwner,mc,"data")!=data||Pointer(callbackOwner,mc,"perf")!=perf||Pointer(callbackOwner,mc,"logic")!=logic)throw new IOException("Master target UI belongs to a different battle");
   player=callbackOwner;plc=mc;result.PlayerPhase=SkillTargetPhase(player,plc,"myFsm");
  }
  var use=Pointer(player,plc,"useSkillObject");if(use==0){if(result.WindowState==3)throw new IOException("Open target window has no pending skill");return result;}
  var uc=Class(U64(use));
  // Observed version-498 wrapper: skillInfo reference plus a single-target Int32[] reference.
  // Its type/second field name may be nonresident; require the whole two-field shape and bind skillInfo to the real actor list below.
  if(uc.InstanceSize!=32||uc.Fields.Count!=2||uc.Fields[0].Name!="skillInfo"||uc.Fields[0].Offset!=16||uc.Fields[1].Offset!=24)throw new IOException("Unsupported pending skill layout");
  result.UseObjectAddress=Hex(use);
  var info=Pointer(use,uc,"skillInfo");var ic=Object(info,master?"BattleMasterSkillInfoData":"BattleSelfSkillInfoData");
  result.SourceUniqueId=master?0:Integer(info,ic,"svtUniqueId");result.SkillNumber=Integer(info,ic,"index")+1;result.SkillId=Integer(info,ic,"_skillId");result.Cooldown=Integer(info,ic,"<chargeTurn>k__BackingField");
  if(result.SkillNumber<1||result.SkillNumber>3)throw new IOException("Unsupported skill number");
  var targetIds=U64(use+(ulong)uc.Fields[1].Offset);Object(targetIds,"Int32[]");if(U64(targetIds+24)!=1)throw new IOException("Only one ally target is supported");result.SelectedTargetIds.Add(I32(targetIds+32));
  var entries=Pointer(data,dc,"p_entryid");Object(entries,"Int32[]");if(U64(entries+24)!=3)throw new IOException("Expected three deployed slots");var ids=Enumerable.Range(0,3).Select(i=>I32(entries+32+(ulong)i*4)).ToArray();
  if(ids.Distinct().Count()!=3)throw new IOException("Party deployment is ambiguous");
  ulong skills;
  if(master){result.SourcePosition="master";result.SourceServantId=0;skills=Pointer(data,dc,"masterSkillInfo");}
  else{
  int sourceSlot=Array.IndexOf(ids,result.SourceUniqueId);if(sourceSlot<0)throw new IOException("Pending skill caster is not uniquely deployed");result.SourcePosition=new[]{"left","center","right"}[sourceSlot];
  var list=Pointer(data,dc,"player_datalist");var listClass=Object(list,"List`1");int size=Integer(list,listClass,"_size");var actors=References(Pointer(list,listClass,"_items"),"BattleServantData[]",1024);if(size<(tenthIori?2:3)||size>actors.Length)throw new IOException("Invalid party list");
  var matching=new List<ulong>();for(int i=0;i<size;i++){var a=actors[i];if(a!=0&&Integer(a,Object(a,"BattleServantData"),"uniqueId")==result.SourceUniqueId)matching.Add(a);}
  if(matching.Count!=1)throw new IOException("Pending caster is ambiguous");var source=matching[0];var ac=Object(source,"BattleServantData");
  if(Pointer(source,ac,"<FieldEnvData>k__BackingField")!=env)throw new IOException("Caster belongs to a different battle");result.SourceServantId=SkillTargetServantId(source,ac);
  skills=Pointer(source,ac,"skillInfoList");
  }
  var sl=Object(skills,"List`1");var skillArray=References(Pointer(skills,sl,"_items"),"BattleSkillInfoData[]",256);
  if(Integer(skills,sl,"_size")<result.SkillNumber||skillArray.Length<result.SkillNumber||skillArray[result.SkillNumber-1]!=info)throw new IOException("Pending skill is not the caster's selected slot");
  // The player's wrapper retains [-1] after execution. BattleLogic owns a separate
  // wrapper containing the resolved target; accept it only for this exact skill object.
  if(result.IsSelected&&result.Cooldown>0){
   var executed=Pointer(logic,lc,"act_useSkill");
   if(executed!=0&&U64(executed)==U64(use)&&Pointer(executed,uc,"skillInfo")==info){
    var executedIds=U64(executed+(ulong)uc.Fields[1].Offset);Object(executedIds,"Int32[]");
    if(U64(executedIds+24)!=1)throw new IOException("Executed skill does not have one target");
    result.ExecutedTargetIds.Add(I32(executedIds+32));result.ExecutionObjectAddress=Hex(executed);result.ExecutionMatchesPending=true;
   }
  }
  if(result.WindowState!=3||result.IsSelected)return result;
  bool targetPhase=master?(result.PlayerPhase=="UseSkill"||result.PlayerPhase=="UseSkill 2"):result.PlayerPhase=="useSkill 2";
  if(result.BattlePhase!="Faze_Tactical"||!targetPhase||Pointer(player,plc,master?"skillselectSvtWindow":"selectSvtWindow")!=window||Flag(window,wc,"isOpenClassBoardEffectListDialog"))throw new IOException("Unsupported target selection phase");
  if(callbackOwner!=player)throw new IOException("Target callback belongs to another operation");
  var label=Pointer(window,wc,"title_label");result.Title=ManagedString(Pointer(label,Object(label,"UILabel"),"mText"));if(result.Title!="対象を選択してください")throw new IOException("Unknown target dialog");
  var choices=References(Pointer(window,wc,"svtList"),"BattleServantData[]",3);if(choices.Length!=(tenthIori?2:3))throw new IOException(tenthIori?"Tenth Iori target layout changed":"Target layout must contain three slots");
  for(int i=0;i<choices.Length;i++){
   var a=choices[i];var tc=Object(a,"BattleServantData");int unique=Integer(a,tc,"uniqueId");int slot=Array.IndexOf(ids,unique);
   if(slot<0||Pointer(a,tc,"<FieldEnvData>k__BackingField")!=env||result.Targets.Any(x=>x.UniqueId==unique))throw new IOException("Invalid target candidate identity");
   result.Targets.Add(new SkillTargetEntry{DialogIndex=i,UniqueId=unique,ServantId=SkillTargetServantId(a,tc),Hp=Integer(a,tc,"<hp>k__BackingField"),Position=new[]{"left","center","right"}[slot]});
  }
  result.Status="matched";return result;
 }
}
