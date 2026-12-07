using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

public sealed partial class FgoBattleReader {
 public static FgoBattleReader CreateResultReader(int pid,FgoGuestMemory.PagingRoot root,FgoGuestMemory.ClassSpec[] schema,List<FgoGuestMemory.ClassSpec> sessionClasses){
  FgoGuestMemory.ClassSpec Describe(ulong address){
   var cached=sessionClasses.SingleOrDefault(x=>x.Address==address);
   try{var current=RestoreFieldNames(FgoGuestMemory.DescribeClass(pid,root,address),schema);
    if(cached==null)sessionClasses.Add(current);return current;
   }catch(IOException ex){
    if(cached==null){
     // Array names are readable while the shared empty namespace string may be paged out.
     var h=FgoGuestMemory.ReadVirtual(pid,root,address,312);
     if(BitConverter.ToUInt16(h,292)==0&&BitConverter.ToUInt32(h,248)==32&&BitConverter.ToUInt64(h,64)!=0&&BitConverter.ToUInt64(h,72)==BitConverter.ToUInt64(h,64)&&BitConverter.ToUInt64(h,120)==address){
      string name=FgoGuestMemory.ReadString(pid,root,BitConverter.ToUInt64(h,16));
      if(name.EndsWith("[]",StringComparison.Ordinal)){var array=new FgoGuestMemory.ClassSpec{Address=address,Name=name,Namespace=null,Parent=BitConverter.ToUInt64(h,88),StaticFields=BitConverter.ToUInt64(h,184),InstanceSize=32};sessionClasses.Add(array);return array;}
     }
     throw new IOException("Uncached result metadata at "+Hex(address)+": "+ex.Message,ex);
    }
    try{return ValidateResultMetadata((a,n)=>FgoGuestMemory.ReadVirtual(pid,root,a,n),a=>FgoGuestMemory.ReadString(pid,root,a),cached);}
    catch(IOException cacheError){throw new IOException("Result metadata "+cached.Name+" at "+Hex(address)+": "+cacheError.Message,cacheError);}
   }
  }
  byte[] ReadResultMemory(ulong a,int n){try{return FgoGuestMemory.ReadVirtual(pid,root,a,n);}catch(IOException ex){throw new IOException("Result value at "+Hex(a)+": "+ex.Message,ex);}}
  return new FgoBattleReader(ReadResultMemory,Describe);
 }
 // IL2CPP class metadata is immutable within this process lifetime. The caller must bind this cache to both process start times.
 public static FgoGuestMemory.ClassSpec ValidateResultMetadata(Func<ulong,int,byte[]> readBytes,Func<ulong,string> readName,FgoGuestMemory.ClassSpec cached){
  var h=readBytes(cached.Address,312);
  bool NameMatches(int offset,string expected){if(expected==null)return true;try{return readName(BitConverter.ToUInt64(h,offset))==expected;}catch(IOException){return true;}}
  bool array=cached.Name.EndsWith("[]",StringComparison.Ordinal)&&cached.InstanceSize==32&&cached.Fields.Count==0;
  bool classLinks=array?BitConverter.ToUInt64(h,64)!=0&&BitConverter.ToUInt64(h,64)==BitConverter.ToUInt64(h,72):BitConverter.ToUInt64(h,64)==cached.Address&&BitConverter.ToUInt64(h,72)==cached.Address;
  if(!classLinks||BitConverter.ToUInt64(h,120)!=cached.Address
   ||BitConverter.ToUInt64(h,88)!=cached.Parent||BitConverter.ToUInt32(h,248)!=cached.InstanceSize||BitConverter.ToUInt16(h,292)!=cached.Fields.Count
   ||BitConverter.ToUInt64(h,184)!=cached.StaticFields||!NameMatches(16,cached.Name)||!NameMatches(24,cached.Namespace))throw new IOException("Result metadata cache identity mismatch");
  ulong fields=BitConverter.ToUInt64(h,128);if(cached.Fields.Count>0&&fields==0)throw new IOException("Result metadata fields missing");
  for(int i=0;i<cached.Fields.Count;i++){
   byte[] f;
   try{f=readBytes(fields+(ulong)i*32,32);}catch(IOException){continue;}
   var expected=cached.Fields[i];
   if(BitConverter.ToUInt64(f,16)!=cached.Address||BitConverter.ToInt32(f,24)!=expected.Offset||BitConverter.ToUInt64(f,0)!=expected.NamePointer||BitConverter.ToUInt64(f,8)!=expected.Type)throw new IOException("Result metadata cached field mismatch");
  }
  return cached;
 }
 public sealed class BondResult {
  public int DisplayIndex,ServantId,ServantLevel,RankBefore,RankAfter,PointsBefore,PointsAfter,BasePoints,AwardedPoints;
  public int? BonusPoints,RemainingPoints;
  public bool RankUp,IsMax,NoBond;
 }
 public sealed class ExperienceResult {
  public int LevelBefore,LevelAfter;
  public long PointsBefore,PointsAfter,ActualGain;
  public bool LevelUp;
 }
 public sealed class DropResult {public int Index,TypeCode,ObjectId;public long Count,OriginalCount;public bool IsNew,IsAdditionalReward;}
 public sealed class ClearResult {
  public string Status="matched",Environment,DataAddress,ResultWindowAddress,ScreenState,Screen,BondsStatus;
  public bool AwaitingTouch;
  public uint BattleId;
  public int BattleResultCode,BaseBondPoints,PhaseClearQp,FirstClearQp,DefaultExperience;
  public long QpBefore,QpAfter,QpGain;
  public ExperienceResult MasterExperience,MysticCodeExperience;
  public List<BondResult> Bonds=new List<BondResult>();
  public List<DropResult> Drops=new List<DropResult>();
 }
 long ResultLong(ulong obj,FgoGuestMemory.ClassSpec cl,string field)=>BitConverter.ToInt64(Read(obj+(ulong)Field(cl,field),8),0);
 DropResult ReadResultDrop(ulong a,FgoGuestMemory.ClassSpec cl,int index){
  var d=new DropResult{Index=index,TypeCode=Integer(a,cl,"type"),ObjectId=Integer(a,cl,"objectId"),IsNew=Flag(a,cl,"isNew"),IsAdditionalReward=Flag(a,cl,"isAddReward")};
  int wideFields=cl.Fields.Count(f=>f.Name=="isLongNum"||f.Name=="longNum"||f.Name=="longOriginalNum");
  if(wideFields!=0&&wideFields!=3)throw new IOException("Incomplete wide drop layout");
  bool wide=wideFields==3&&Flag(a,cl,"isLongNum");
  d.Count=wide?ResultLong(a,cl,"longNum"):Integer(a,cl,"num");
  d.OriginalCount=wide?ResultLong(a,cl,"longOriginalNum"):Integer(a,cl,"originalNum");
  if(d.TypeCode<0||d.ObjectId<0||d.Count<0||d.OriginalCount<0)throw new IOException("Invalid drop values");
  return d;
 }
 // Verified UnityEngine.Object inherited m_CachedPtr for the version-pinned result components.
 ulong ResultNative(ulong obj,FgoGuestMemory.ClassSpec cl){if(cl.InstanceSize<24)throw new IOException("Invalid result component size");return U64(obj+16);}
 string ResultString(ulong address){
  // activeStateName is a metadata-verified String field; use the verified managed string layout.
  if(address==0||U64(address)==0)throw new IOException("Missing result state string");int n=I32(address+16);
  if(n<0||n>512)throw new IOException("Invalid result state string");
  return n==0?"":System.Text.Encoding.Unicode.GetString(Read(address+20,n*2));
 }
 string ResultPhase(ulong window,FgoGuestMemory.ClassSpec cl){
  ulong maker=Pointer(window,cl,"fsm");var mc=Object(maker,"PlayMakerFSM");
  ulong fsm=Pointer(maker,mc,"fsm");var fc=Object(fsm,"Fsm");return ResultString(Pointer(fsm,fc,"activeStateName"));
 }
 ExperienceResult ResultExperience(ulong before,ulong after,string type,bool wide){
  var bc=Object(before,type);var ac=Object(after,type);
  var result=new ExperienceResult{LevelBefore=Integer(before,bc,"lv"),LevelAfter=Integer(after,ac,"lv"),
   PointsBefore=wide?ResultLong(before,bc,"exp"):Integer(before,bc,"exp"),PointsAfter=wide?ResultLong(after,ac,"exp"):Integer(after,ac,"exp")};
  if(result.LevelBefore<1||result.LevelAfter<result.LevelBefore||result.PointsBefore<0||result.PointsAfter<result.PointsBefore)throw new IOException("Invalid result experience");
  result.ActualGain=result.PointsAfter-result.PointsBefore;result.LevelUp=result.LevelAfter>result.LevelBefore;return result;
 }
 public ClearResult ReadClearResult(ulong environment)=>ObserveClearResult(r=>r.ReadClearResultOnce(environment));
 public ClearResult ReadClearResultWindow(ulong window)=>ObserveClearResult(r=>r.ReadClearResultWindowOnce(window));
 ClearResult ObserveClearResult(Func<FgoBattleReader,ClearResult> get){
  // Record every object reference and value used, then check them all again. No answer cache.
  var seen=new Dictionary<(ulong Address,int Count),byte[]>();
  byte[] Observe(ulong address,int count){var value=Read(address,count);var key=(address,count);
   if(seen.TryGetValue(key,out var prior)&&!prior.SequenceEqual(value))throw new IOException("Result changed during read");
   seen[key]=value;return value;
  }
  var snapshotReader=new FgoBattleReader(Observe,describe);
  var result=get(snapshotReader);
  foreach(var item in seen)if(!item.Value.SequenceEqual(Read(item.Key.Address,item.Key.Count)))throw new IOException("Result ownership, screen or values changed during read");
  return result;
 }
 ClearResult ReadClearResultOnce(ulong env){
  var ec=Object(env,"BattleFieldEnvironmentData");ulong data=Pointer(env,ec,"<Data>k__BackingField"),logic=Pointer(env,ec,"<Logic>k__BackingField"),perf=Pointer(env,ec,"<Perf>k__BackingField");
  var dc=Object(data,"BattleData");var lc=Object(logic,"BattleLogic");var pc=Object(perf,"BattlePerformance");
  if(Native(data,dc)==0||Native(logic,lc)==0||Native(perf,pc)==0||Pointer(data,dc,"<FieldEnvData>k__BackingField")!=env||Pointer(logic,lc,"data")!=data||Pointer(perf,pc,"data")!=data)throw new IOException("Result battle owner is no longer live");
  if(Phase(data,dc)!="ShowResult"||!Flag(perf,pc,"isReadyResultWindow"))throw new IOException("Result window is not ready");
  var result=ReadClearResultWindowOnce(Pointer(perf,pc,"resultwindow"));result.Environment=Hex(env);result.DataAddress=Hex(data);return result;
 }
 ClearResult ReadClearResultWindowOnce(ulong window){
  var wc=Object(window,"BattleResultComponent");if(ResultNative(window,wc)==0)throw new IOException("Result window destroyed");
  ulong payload=Pointer(window,wc,"battleResult");var rc=Object(payload,"resultData");
  string state=ResultPhase(window,wc);
  if(state!="TouchWait_Bonds")throw new IOException("This result screen is not yet verified: "+state);
  var result=new ClearResult{ResultWindowAddress=Hex(window),ScreenState=state,Screen="bonds",AwaitingTouch=true,BondsStatus="not-bond-screen",
   BattleId=unchecked((uint)Integer(payload,rc,"battleId")),BattleResultCode=Integer(payload,rc,"battleResult"),BaseBondPoints=Integer(payload,rc,"friendshipExpBase"),PhaseClearQp=Integer(payload,rc,"phaseClearQp"),FirstClearQp=Integer(payload,rc,"firstClearRewardQp")};
  if(result.BaseBondPoints<0||result.PhaseClearQp<0||result.FirstClearQp<0)throw new IOException("Invalid result rewards");
  if(state=="TouchWait_Bonds"){
   ulong bonds=Pointer(window,wc,"bondsResult");var bc=Object(bonds,"BattleResultBondsComponent");
   if(ResultNative(bonds,bc)==0||Pointer(bonds,bc,"parentComp")!=window||Integer(bonds,bc,"baseFriendshipExp")!=result.BaseBondPoints)throw new IOException("Bond result belongs to a different window");
   if(Flag(bonds,bc,"isMultiDeck"))throw new IOException("Multiple-deck bond layout is not supported");
   var icons=References(Pointer(bonds,bc,"collects"),"BattleResultBondsIconComponent[]",6);
   for(int i=0;i<icons.Length;i++){
    var a=icons[i];var ic=Object(a,"BattleResultBondsIconComponent");if(!Flag(a,ic,"isUse"))continue;
    if(ResultNative(a,ic)==0)throw new IOException("Bond icon is no longer live");
    var b=new BondResult{DisplayIndex=i,ServantId=Integer(a,ic,"svtId"),ServantLevel=Integer(a,ic,"svtLv"),RankBefore=Integer(a,ic,"friendshipRank"),RankAfter=Integer(a,ic,"nextFriendShipRank"),PointsBefore=Integer(a,ic,"friendship"),PointsAfter=Integer(a,ic,"nextFriendship"),BasePoints=Integer(a,ic,"baseFriendshipExp"),IsMax=Flag(a,ic,"isMax"),NoBond=Flag(a,ic,"isNoFriendship")};
    if(b.ServantId<=0||b.ServantLevel<1||b.RankBefore<0||b.RankAfter<b.RankBefore||b.RankAfter>100||b.PointsBefore<0||b.PointsAfter<b.PointsBefore||b.BasePoints<0)throw new IOException("Invalid bond values");
    b.AwardedPoints=b.PointsAfter-b.PointsBefore;b.RankUp=b.RankAfter>b.RankBefore;
    // At the bond cap, the applied delta can differ from the offered bonus.
    b.BonusPoints=!b.IsMax&&!b.NoBond&&b.AwardedPoints>=b.BasePoints?b.AwardedPoints-b.BasePoints:(int?)null;
    b.RemainingPoints=b.IsMax||b.NoBond?(int?)null:Integer(a,ic,"remainingFriendship");if(b.RemainingPoints<0)throw new IOException("Invalid remaining bond points");
    result.Bonds.Add(b);
   }
   if(result.Bonds.Count==0)throw new IOException("No populated bond entries");result.BondsStatus="matched";
  }
  ulong exp=Pointer(window,wc,"expResult");var xc=Object(exp,"BattleResultExpComponent");
  if(ResultNative(exp,xc)==0||Pointer(exp,xc,"parentComp")!=window)throw new IOException("Experience result belongs to another window");
  ulong oldGame=Pointer(exp,xc,"oldGame"),newGame=Pointer(exp,xc,"newGame");
  if(!References(Pointer(payload,rc,"oldUserGame"),"UserGameEntity[]",16).Contains(oldGame))throw new IOException("Old master values do not belong to this result");
  if(ResultLong(oldGame,Object(oldGame,"UserGameEntity"),"userId")!=ResultLong(newGame,Object(newGame,"UserGameEntity"),"userId"))throw new IOException("Master identity changed between result values");
  result.MasterExperience=ResultExperience(oldGame,newGame,"UserGameEntity",true);result.DefaultExperience=Integer(exp,xc,"defaultExp");
  result.QpBefore=ResultLong(oldGame,Object(oldGame,"UserGameEntity"),"qp");result.QpAfter=ResultLong(newGame,Object(newGame,"UserGameEntity"),"qp");
  if(result.QpBefore<0||result.QpAfter<result.QpBefore)throw new IOException("Invalid result QP delta");result.QpGain=result.QpAfter-result.QpBefore;
  ulong oldEquip=Pointer(exp,xc,"oldEquip"),newEquip=Pointer(exp,xc,"newEquip");
  if(oldEquip!=0&&newEquip!=0){
   if(!References(Pointer(payload,rc,"oldUserEquip"),"UserEquipEntity[]",16).Contains(oldEquip))throw new IOException("Old Mystic Code values do not belong to this result");
   if(ResultLong(oldEquip,Object(oldEquip,"UserEquipEntity"),"id")!=ResultLong(newEquip,Object(newEquip,"UserEquipEntity"),"id"))throw new IOException("Mystic Code identity changed between result values");
   result.MysticCodeExperience=ResultExperience(oldEquip,newEquip,"UserEquipEntity",false);
  }
  var drops=References(Pointer(payload,rc,"resultDropInfos"),"BattleDropItem[]",1024);
  for(int i=0;i<drops.Length;i++){
   ulong a=drops[i];var cl=Object(a,"BattleDropItem");result.Drops.Add(ReadResultDrop(a,cl,i));
  }
  return result;
 }
}
