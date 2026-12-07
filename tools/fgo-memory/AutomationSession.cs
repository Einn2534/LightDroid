using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

public sealed class FgoAutomationSession : IDisposable {
 readonly FgoGuestMemory.ReadSession memory;
 readonly FgoGuestMemory.ClassSpec[] schema;
 readonly IDisposable metadataOwner;
 readonly Dictionary<ulong,FgoGuestMemory.ClassSpec> known=new Dictionary<ulong,FgoGuestMemory.ClassSpec>(),metadata=new Dictionary<ulong,FgoGuestMemory.ClassSpec>();
 public FgoBattleReader Reader {get;}
 public long VirtualReads=>memory.VirtualReads;
 public int MetadataClasses=>metadata.Count;
 // A PowerShell delegate wraps the provider's IOException in a method/runtime
 // invocation exception. Preserve the I/O failure type so discovery rejects
 // that candidate and can still inspect the other current owners.
 public static FgoGuestMemory.ClassSpec ResolveMetadata(Func<ulong,FgoGuestMemory.ClassSpec> describe,ulong address){
  try{return describe(address);}
  catch(Exception ex) when(ex is not IOException && ex.GetBaseException() is IOException){throw new IOException(ex.GetBaseException().Message,ex);}
 }
 public FgoAutomationSession(int pid,FgoGuestMemory.PagingRoot root,FgoGuestMemory.ClassSpec[] schema,FgoGuestMemory.ClassSpec[] seed){
  this.schema=schema;memory=new FgoGuestMemory.ReadSession(pid,root);
  foreach(var cl in seed)if(cl!=null)known[cl.Address]=cl;
  Reader=new FgoBattleReader(memory.ReadVirtual,Describe);
 }
 public FgoAutomationSession(int pid,FgoGuestMemory.PagingRoot root,Func<ulong,FgoGuestMemory.ClassSpec> describe,IDisposable metadataOwner){
  this.metadataOwner=metadataOwner;memory=new FgoGuestMemory.ReadSession(pid,root);
  FgoGuestMemory.ClassSpec Resolve(ulong address){if(!metadata.TryGetValue(address,out var cl)){cl=ResolveMetadata(describe,address);metadata.Add(address,cl);}return cl;}
  Reader=new FgoBattleReader(memory.ReadVirtual,Resolve);
 }
 FgoGuestMemory.ClassSpec Describe(ulong address){
  if(metadata.TryGetValue(address,out var cached))return cached;
  FgoGuestMemory.ClassSpec cl;
  try{
   cl=FgoGuestMemory.DescribeClass(memory.ReadVirtual,address,true);
   if(cl.Name==null&&known.TryGetValue(address,out var named))cl=FgoBattleReader.ValidateResultMetadata(memory.ReadVirtual,a=>FgoGuestMemory.ReadString(memory.ReadVirtual,a),named);
   // Restore an unreadable empty namespace only when a unique version-pinned shape agrees.
   if(cl.Namespace==null&&cl.Name!=null){var candidates=schema.Where(x=>x.Name==cl.Name&&x.InstanceSize==cl.InstanceSize&&x.Fields.Count==cl.Fields.Count).ToArray();if(candidates.Length==1)cl.Namespace=candidates[0].Namespace;}
   cl=FgoBattleReader.RestoreFieldNames(cl,schema);
  }catch(IOException){
   if(!known.TryGetValue(address,out cached))throw;
   cl=FgoBattleReader.ValidateResultMetadata(memory.ReadVirtual,a=>FgoGuestMemory.ReadString(memory.ReadVirtual,a),cached);
  }
  metadata[address]=cl;return cl;
 }
 public FgoGuestMemory.ClassSpec[] Metadata()=>metadata.Values.ToArray();
 public void Dispose(){memory.Dispose();metadataOwner?.Dispose();}
}

public sealed partial class FgoBattleReader {
 public sealed class CommandInputState {
  public string Environment,DataAddress,CommandAddress,Phase;
  public int Turn,Wave,SelectedCount;
  public bool Ready;
 }
 public CommandInputState ReadCommandInput(ulong env){
  var seen=new Dictionary<(ulong,int),byte[]>();
  byte[] Capture(ulong a,int n){var b=Read(a,n);var key=(a,n);if(seen.TryGetValue(key,out var old)&&!old.SequenceEqual(b))throw new IOException("Command input state changed");seen[key]=b;return b;}
  var value=new FgoBattleReader(Capture,describe).ReadCommandInputOnce(env);
  foreach(var p in seen)if(!p.Value.SequenceEqual(Read(p.Key.Item1,p.Key.Item2)))throw new IOException("Command input state changed during read");return value;
 }
 CommandInputState ReadCommandInputOnce(ulong env){
  var control=ReadControlOnce(env);var ec=Object(env,"BattleFieldEnvironmentData");
  var perf=Pointer(env,ec,"<Perf>k__BackingField");var pc=Object(perf,"BattlePerformance");
  var command=Pointer(perf,pc,"commandPerf");var cc=Object(command,"BattlePerformanceCommandCard");
  var data=Pointer(env,ec,"<Data>k__BackingField");
  if(Pointer(command,cc,"Bdata")!=data)throw new IOException("Command input belongs to another battle");
  var maker=Pointer(command,cc,"commandfsm");var mc=Object(maker,"PlayMakerFSM");
  var fsm=Pointer(maker,mc,"fsm");var fc=Object(fsm,"Fsm");
  if(Pointer(fsm,fc,"owner")!=maker)throw new IOException("Command input FSM owner changed");
  var phase=ManagedString(Pointer(fsm,fc,"activeStateName"));int count=Integer(command,cc,"drawcount");
  if(count<0||count>3)throw new IOException("Unsupported command input count");
  return new CommandInputState{Environment=control.Environment,DataAddress=control.DataAddress,CommandAddress=Hex(command),Turn=control.Turn,Wave=control.Wave,Phase=phase,SelectedCount=count,Ready=control.BattlePhase=="Tactical_Command"&&phase=="SelectCard"};
 }
 public sealed class MasterMenuState {public string Environment,MasterPhase;public int Turn,WindowState;}
 public MasterMenuState ReadMasterMenu(ulong env){
  var control=ReadControl(env);var ec=Object(env,"BattleFieldEnvironmentData");
  var data=Pointer(env,ec,"<Data>k__BackingField");var perf=Pointer(env,ec,"<Perf>k__BackingField");var pc=Object(perf,"BattlePerformance");
  var status=Pointer(perf,pc,"statusPerf");var sc=Object(status,"BattlePerformanceStatus");
  var master=Pointer(status,sc,"masterPerf");var mc=Object(master,"BattlePerformanceMaster");
  if(Native(master,mc)==0||Pointer(master,mc,"data")!=data||Pointer(master,mc,"perf")!=perf)throw new IOException("Master menu owner changed");
  var window=Pointer(master,mc,"win_Skill");var wc=Object(window,"BattleMasterSkillWindowComponent");
  if(Native(window,wc)==0)throw new IOException("Master skill window is destroyed");
  return new MasterMenuState{Environment=control.Environment,Turn=control.Turn,MasterPhase=SkillTargetPhase(master,mc,"myFsm"),WindowState=Integer(window,wc,"state")};
 }
 public sealed class ControlState {
  public string Environment,DataAddress,LogicAddress,PerformanceAddress,BattlePhase,PlayerPhase;
  public int Turn,Wave,TargetWindowState;
 }
 public ControlState ReadControl(ulong env){
  var seen=new Dictionary<(ulong,int),byte[]>();
  byte[] Capture(ulong a,int n){var b=Read(a,n);var key=(a,n);if(seen.TryGetValue(key,out var old)&&!old.SequenceEqual(b))throw new IOException("Control state changed");seen[key]=b;return b;}
  var value=new FgoBattleReader(Capture,describe).ReadControlOnce(env);
  foreach(var p in seen)if(!p.Value.SequenceEqual(Read(p.Key.Item1,p.Key.Item2)))throw new IOException("Control state changed during read");return value;
 }
 ControlState ReadControlOnce(ulong env){
  var ec=Object(env,"BattleFieldEnvironmentData");var data=Pointer(env,ec,"<Data>k__BackingField");var dc=Object(data,"BattleData");var logic=Pointer(env,ec,"<Logic>k__BackingField");var lc=Object(logic,"BattleLogic");var perf=Pointer(env,ec,"<Perf>k__BackingField");var pc=Object(perf,"BattlePerformance");
  if(Native(data,dc)==0||Native(logic,lc)==0||Native(perf,pc)==0||Pointer(data,dc,"<FieldEnvData>k__BackingField")!=env||Pointer(logic,lc,"data")!=data||Pointer(perf,pc,"data")!=data)throw new IOException("Control owner is no longer live");
  var result=new ControlState{Environment=Hex(env),DataAddress=Hex(data),LogicAddress=Hex(logic),PerformanceAddress=Hex(perf),BattlePhase=Phase(data,dc),Turn=Integer(data,dc,"turnCount"),Wave=Integer(data,dc,"wavecount")};
  if(result.BattlePhase=="Faze_Tactical"||result.BattlePhase=="playSkill"||result.BattlePhase=="wait_end"){
   var status=Pointer(perf,pc,"statusPerf");var sc=Object(status,"BattlePerformanceStatus");var player=Pointer(status,sc,"playerPerf");var plc=Object(player,"BattlePerformancePlayer");
   if(Native(status,sc)==0||Native(player,plc)==0||Pointer(status,sc,"data")!=data||Pointer(player,plc,"data")!=data||Pointer(player,plc,"perf")!=perf)throw new IOException("Control player owner changed");
   result.PlayerPhase=SkillTargetPhase(player,plc,"myfsm");var window=Pointer(status,sc,"selectSvtWindow");result.TargetWindowState=Integer(window,Object(window,"BattleSelectServantWindow"),"state");
  }
  return result;
 }
 public sealed class TacticalHandState {
  public ControlState Control;
  public List<Card> Cards=new();
 }
 public TacticalHandState ReadTacticalHand(ulong env){
  var seen=new Dictionary<(ulong,int),byte[]>();
  byte[] Capture(ulong address,int size){
   var bytes=Read(address,size);var key=(address,size);
   if(seen.TryGetValue(key,out var prior)&&!prior.SequenceEqual(bytes))throw new IOException("Tactical hand changed");
   seen[key]=bytes;return bytes;
  }
  var result=new FgoBattleReader(Capture,describe).ReadTacticalHandOnce(env);
  foreach(var entry in seen)
   if(!entry.Value.SequenceEqual(Read(entry.Key.Item1,entry.Key.Item2)))throw new IOException("Tactical hand changed during read");
  return result;
 }
 TacticalHandState ReadTacticalHandOnce(ulong env){
  var control=ReadControlOnce(env);
  if(control.BattlePhase!="Faze_Tactical"||control.PlayerPhase!="Wait_Select"||
     (control.TargetWindowState!=1&&control.TargetWindowState!=2))throw new IOException("Tactical hand requires a ready skill phase");
  var ec=Object(env,"BattleFieldEnvironmentData");
  ulong data=Pointer(env,ec,"<Data>k__BackingField");
  var dc=Object(data,"BattleData");
  ulong hand=Pointer(data,dc,"draw_commandlist");
  var hc=Class(U64(hand));
  ulong[] cards;
  if(hc.Name=="List`1"){
   if(Integer(hand,hc,"_size")!=5)throw new IOException("Tactical hand does not contain five drawn cards");
   cards=References(Pointer(hand,hc,"_items"),"BattleCommandData[]",32).Take(5).ToArray();
  }else{
   cards=References(hand,"BattleCommandData[]",5);
  }
  if(cards.Length!=5||cards.Any(card=>card==0)||cards.Distinct().Count()!=5)throw new IOException("Unsupported tactical hand layout");
  var result=new TacticalHandState{Control=control};
  foreach(ulong card in cards){
   var cc=Object(card,"BattleCommandData");
   int actor=Integer(card,cc,"uniqueId"),servant=Integer(card,cc,"svtId");
   if(actor<=0||servant<=0||Integer(card,cc,"treasureDvc")!=0)throw new IOException("Tactical hand is not a normal command hand");
   result.Cards.Add(new Card{OwnerUniqueId=actor,ServantId=servant,Kind="normal"});
  }
  return result;
 }
 public sealed class SkillAnimationState {
  public ControlState Control;
  public string ActionAddress,SkillInfoAddress,SkipAddress,InputWaitAddress;
  public int SourceUniqueId,SkillId,SkillNumber,Cooldown,SkipState=-1;
  public bool IsMaster,CanTap;
 }
 public SkillAnimationState ReadSkillAnimation(ulong env,bool allowInputWait=false){
  var seen=new Dictionary<(ulong,int),byte[]>();
  byte[] Capture(ulong a,int n){var b=Read(a,n);var key=(a,n);if(seen.TryGetValue(key,out var old)&&!old.SequenceEqual(b))throw new IOException("Skill animation changed");seen[key]=b;return b;}
  var value=new FgoBattleReader(Capture,describe).ReadSkillAnimationOnce(env,allowInputWait);
  foreach(var p in seen)if(!p.Value.SequenceEqual(Read(p.Key.Item1,p.Key.Item2)))throw new IOException("Skill animation changed during read");return value;
 }
 SkillAnimationState ReadSkillAnimationOnce(ulong env,bool allowInputWait){
  var result=new SkillAnimationState{Control=ReadControlOnce(env)};var control=result.Control;
  if((control.BattlePhase!="playSkill"&&control.BattlePhase!="wait_end")||(control.TargetWindowState!=1&&control.TargetWindowState!=2))return result;
  var ec=Object(env,"BattleFieldEnvironmentData");var perf=Pointer(env,ec,"<Perf>k__BackingField");var pc=Object(perf,"BattlePerformance");
  if(Flag(perf,pc,"waitMovieEnd")||Flag(perf,pc,"<IsPlayingMovie>k__BackingField")||Pointer(perf,pc,"playingMoviePlayer")!=0||Pointer(perf,pc,"skillCutInObj")!=0)return result;
  var manager=Pointer(perf,pc,"motionSkipManager");var mc=Object(manager,"BattleMotionSkipManager");
  if(Pointer(manager,mc,"<Perf>k__BackingField")!=perf)throw new IOException("Skill skip manager belongs to another battle");
  var skip=Pointer(manager,mc,"mainMotionSkip");if(skip==0)return result;var sc=Class(U64(skip));if(sc.Name!="SkillMotionSkip")return result;
  if(Pointer(skip,sc,"manager")!=manager)throw new IOException("Skill skip owner changed");
  var input=Pointer(skip,sc,"corInputWait");if(input==0)return result;Object(input,"Coroutine");
  var state=Pointer(skip,sc,"state");var stc=Object(state,"BitValue`1");result.SkipState=Integer(state,stc,"value");
  var action=Pointer(perf,pc,"nowAction");if(action==0)return result;var ac=Object(action,"BattleActionData");
  if(Flag(action,ac,"<IsNotSkillSkip>k__BackingField")||!Flag(action,ac,"isSuccessTargetSelection"))return result;
  var info=Pointer(action,ac,"skillInfo");if(info==0)return result;var ic=Class(U64(info));
  if(ic.Name!="BattleSelfSkillInfoData"&&ic.Name!="BattleMasterSkillInfoData")return result;
  result.IsMaster=ic.Name=="BattleMasterSkillInfoData";
  if(Flag(info,ic,"isPassive"))return result;
  result.SourceUniqueId=result.IsMaster?0:Integer(info,ic,"svtUniqueId");
  if(!result.IsMaster&&(result.SourceUniqueId<=0||Integer(action,ac,"actorId")!=result.SourceUniqueId))throw new IOException("Skill animation caster changed");
  result.SkillId=Integer(info,ic,"_skillId");result.SkillNumber=Integer(info,ic,"index")+1;result.Cooldown=Integer(info,ic,"<chargeTurn>k__BackingField");
  if(result.SkillId<=0||result.SkillNumber<1||result.SkillNumber>3||result.Cooldown<=0)return result;
  result.ActionAddress=Hex(action);result.SkillInfoAddress=Hex(info);result.SkipAddress=Hex(skip);result.InputWaitAddress=Hex(input);
  // wait_end can still contain the current skill's live skip coroutine. Its
  // phase alone is insufficient, and the caller must opt in for this window.
  bool acceptsInput=control.BattlePhase=="playSkill"||
   (allowInputWait&&control.BattlePhase=="wait_end"&&control.PlayerPhase=="State 2");
  result.CanTap=acceptsInput&&result.SkipState==0;
  return result;
 }
}
