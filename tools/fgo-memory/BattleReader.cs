using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

// Uses runtime field metadata and the live BattleData player list. No saved HP values or actor addresses.
public sealed partial class FgoBattleReader {
 readonly Func<ulong,int,byte[]> read;
 readonly Func<ulong,FgoGuestMemory.ClassSpec> describe;
 readonly Dictionary<ulong,FgoGuestMemory.ClassSpec> classes=new Dictionary<ulong,FgoGuestMemory.ClassSpec>();
 public FgoBattleReader(int pid,FgoGuestMemory.PagingRoot root):this((address,size)=>FgoGuestMemory.ReadVirtual(pid,root,address,size),address=>FgoGuestMemory.DescribeClass(pid,root,address)){}
 public FgoBattleReader(int pid,FgoGuestMemory.PagingRoot root,FgoGuestMemory.ClassSpec[] schema):this((address,size)=>FgoGuestMemory.ReadVirtual(pid,root,address,size),address=>RestoreFieldNames(FgoGuestMemory.DescribeClass(pid,root,address),schema)){}
 // Only fills unreadable string names, never offsets or values. Caller pins package version.
 public static FgoGuestMemory.ClassSpec RestoreFieldNames(FgoGuestMemory.ClassSpec current,FgoGuestMemory.ClassSpec[] schema){
  var known=schema.SingleOrDefault(x=>x.Name==current.Name&&x.Namespace==current.Namespace);if(known==null)return current;
  if(current.InstanceSize!=known.InstanceSize||current.Fields.Count!=known.Fields.Count)throw new IOException("Runtime schema size mismatch: "+current.Name);
  int anchors=0;
  for(int i=0;i<current.Fields.Count;i++){
   var f=current.Fields[i];var k=known.Fields[i];
   if(f.Offset!=k.Offset||(f.Name!=null&&k.Name!=null&&f.Name!=k.Name))throw new IOException("Runtime schema field mismatch: "+current.Name);
   if(f.Name!=null&&k.Name!=null)anchors++;
  }
  if(anchors<Math.Min(8,known.Fields.Count(x=>x.Name!=null)))throw new IOException("Insufficient readable runtime schema anchors: "+current.Name);
  for(int i=0;i<current.Fields.Count;i++)if(current.Fields[i].Name==null&&current.Fields[i].NameError!=null)current.Fields[i].Name=known.Fields[i].Name;
  return current;
 }
 public FgoBattleReader(Func<ulong,int,byte[]> read,Func<ulong,FgoGuestMemory.ClassSpec> describe){this.read=read;this.describe=describe;}
 public sealed class Member {
  public int Slot,UniqueId,Index,ServantId,Hp,MaxHp,NpRaw;
  public double NpPercent;public string Position,VirtualAddress,HpAddress;
  public List<Skill> Skills=new List<Skill>();
 }
 public sealed class Skill {public int Number,SkillId,Level,Cooldown,SealedTurns;public bool CanExecute;}
 public sealed class EnvironmentCheck {
  public string Address,DataAddress,LogicAddress,Status;public ulong DataClass;
 }
 public sealed class Enemy {
  public int Slot,UniqueId,ServantId,Hp,MaxHp,Charge,MaxCharge,ChargeRemaining;
  public string Name;
 }
 public sealed class Card {
  public string Key,Kind,Type,OwnerPosition;
  public int Index,CommandIndex,OwnerUniqueId,ServantId,TreasureDeviceId;
  public int? CriticalPercent;
  public bool CanSelect,CanSelectInactiveNormal,Selected;
 }
 public sealed class CommandReceipt {public string Environment,BattlePhase;public int Turn,Wave;public List<string> SelectedCards=new List<string>();}
 public sealed class Result {
  public string Status,Reason,EnvironmentAddress,DataAddress;
  public List<Member> Members=new List<Member>();
  public List<Enemy> Enemies=new List<Enemy>();
  public List<EnvironmentCheck> Environments=new List<EnvironmentCheck>();
  public int PlayerCount,Turn,Wave;
  public string BattlePhase;
  public List<Skill> MasterSkills=new List<Skill>();
  public string CardsStatus="not-requested";
  public List<Card> Cards=new List<Card>();
  public List<string> SelectedCards=new List<string>();
  public int CardSelectionLimit;
 }
 byte[] Read(ulong a,int count)=>read(a,count);
 ulong U64(ulong a)=>BitConverter.ToUInt64(Read(a,8),0);
 int I32(ulong a)=>BitConverter.ToInt32(Read(a,4),0);
 byte U8(ulong a)=>Read(a,1)[0];
 static string Hex(ulong a)=>"0x"+a.ToString("X");
 FgoGuestMemory.ClassSpec Class(ulong type){if(!classes.TryGetValue(type,out var c)){c=describe(type);classes[type]=c;}return c;}
 FgoGuestMemory.ClassSpec Object(ulong a,string name){if(a==0)throw new IOException("Missing "+name);var c=Class(U64(a));if(c.Name!=name)throw new IOException("Expected "+name+", found "+c.Name);return c;}
 int Field(FgoGuestMemory.ClassSpec c,string name){
  for(int depth=0;depth<12;depth++){
   var f=c.Fields.SingleOrDefault(x=>x.Name==name);if(f!=null){if(f.Offset<0||f.Offset>65536)throw new IOException("Invalid field offset");return f.Offset;}
   if(c.Parent==0)break;c=Class(c.Parent);
  }
  throw new IOException("Runtime field unavailable: "+name);
 }
 ulong Pointer(ulong obj,FgoGuestMemory.ClassSpec c,string name)=>U64(obj+(ulong)Field(c,name));
 int Integer(ulong obj,FgoGuestMemory.ClassSpec c,string name)=>I32(obj+(ulong)Field(c,name));
 bool Flag(ulong obj,FgoGuestMemory.ClassSpec c,string name)=>U8(obj+(ulong)Field(c,name))!=0;
 ulong Native(ulong obj,FgoGuestMemory.ClassSpec c)=>Pointer(obj,c,"m_CachedPtr");
 string EnemyName(ulong actor,FgoGuestMemory.ClassSpec ac){
  ulong pointer=Pointer(actor,ac,"svtName");if(pointer==0)return null;
  var sc=Object(pointer,"String");int length=Integer(pointer,sc,"_stringLength");
  if(length<0||length>512)throw new IOException("Invalid enemy name length");
  return length==0?null:System.Text.Encoding.Unicode.GetString(Read(pointer+(ulong)Field(sc,"_firstChar"),length*2));
 }
 Action ReadEnemies(ulong data,FgoGuestMemory.ClassSpec dc,ulong env,Result result){
  ulong list=Pointer(data,dc,"enemy_datalist");var lc=Object(list,"List`1");int count=Integer(list,lc,"_size");
  if(count<0||count>1024)throw new IOException("Unexpected enemy list size");
  ulong items=Pointer(list,lc,"_items");Object(items,"BattleServantData[]");ulong capacity=U64(items+24);
  if(capacity<(ulong)count||capacity>4096)throw new IOException("Invalid enemy array capacity");
  ulong entries=Pointer(data,dc,"e_entryid");Object(entries,"Int32[]");ulong slots=U64(entries+24);
  if(slots>128)throw new IOException("Unexpected enemy deployment size");
  var ids=Read(entries+32,(int)Math.Max(1,slots*4));var pointers=Read(items+32,Math.Max(1,count*8));
  var actors=new Dictionary<int,(ulong Address,FgoGuestMemory.ClassSpec Class)>();
  for(int i=0;i<count;i++){
   ulong a=BitConverter.ToUInt64(pointers,i*8);if(a==0)continue;var ac=Object(a,"BattleServantData");
   int unique=Integer(a,ac,"uniqueId");if(actors.ContainsKey(unique))throw new IOException("Duplicate enemy unique ID");
   actors.Add(unique,(a,ac));
  }
  var deployed=new HashSet<int>();
  for(int slot=0;slot<(int)slots;slot++){
   int unique=BitConverter.ToInt32(ids,slot*4);if(unique<=0)continue;
   if(!deployed.Add(unique))throw new IOException("Duplicate enemy deployment ID");
   if(!actors.TryGetValue(unique,out var actor))throw new IOException("Deployed enemy ID missing from enemy list");
   ulong a=actor.Address;var ac=actor.Class;
   if(Pointer(a,ac,"<FieldEnvData>k__BackingField")!=env)throw new IOException("Enemy belongs to a different battlefield");
   int hp=Integer(a,ac,"<hp>k__BackingField"),max=Integer(a,ac,"maxhp");
   if(hp<0||max<=0||Integer(a,ac,"<resultHp>k__BackingField")!=hp)throw new IOException("Enemy HP invalid or unsettled; retry");
   var obscured=Read(a+(ulong)Field(ac,"svtId"),8);int servant=BitConverter.ToInt32(obscured,0)^BitConverter.ToInt32(obscured,4);
   if(servant<=0)throw new IOException("Invalid enemy servant ID");
   int maxCharge=Integer(a,ac,"maxtpturn"),remaining=Integer(a,ac,"nexttpturn");
   if(maxCharge<0||maxCharge>100||remaining<0||remaining>maxCharge)throw new IOException("Enemy charge counters invalid or unsettled; retry");
   result.Enemies.Add(new Enemy{Slot=slot,UniqueId=unique,ServantId=servant,Hp=hp,MaxHp=max,Name=EnemyName(a,ac),Charge=maxCharge-remaining,MaxCharge=maxCharge,ChargeRemaining=remaining});
  }
  return ()=>{
   if(Pointer(data,dc,"enemy_datalist")!=list||Pointer(data,dc,"e_entryid")!=entries||Pointer(list,lc,"_items")!=items||Integer(list,lc,"_size")!=count
    ||U64(entries+24)!=slots||!ids.SequenceEqual(Read(entries+32,ids.Length))||!pointers.SequenceEqual(Read(items+32,pointers.Length)))throw new IOException("Enemy deployment changed during read");
   foreach(var e in result.Enemies){var a=actors[e.UniqueId];if(Integer(a.Address,a.Class,"uniqueId")!=e.UniqueId||Pointer(a.Address,a.Class,"<FieldEnvData>k__BackingField")!=env
    ||Integer(a.Address,a.Class,"<hp>k__BackingField")!=e.Hp||Integer(a.Address,a.Class,"maxhp")!=e.MaxHp||Integer(a.Address,a.Class,"<resultHp>k__BackingField")!=e.Hp
    ||Integer(a.Address,a.Class,"maxtpturn")!=e.MaxCharge||Integer(a.Address,a.Class,"nexttpturn")!=e.ChargeRemaining)throw new IOException("Enemy HP, charge or identity changed during read");}
  };
 }
 string ManagedString(ulong pointer){
  if(pointer==0)return null;var c=Object(pointer,"String");int n=Integer(pointer,c,"_stringLength");
  if(n<0||n>512)throw new IOException("Invalid state string");return n==0?"":System.Text.Encoding.Unicode.GetString(Read(pointer+(ulong)Field(c,"_firstChar"),n*2));
 }
 string Phase(ulong data,FgoGuestMemory.ClassSpec dc){
  ulong component=Pointer(data,dc,"fsm");var cc=Object(component,"PlayMakerFSM");ulong fsm=Pointer(component,cc,"fsm");var fc=Object(fsm,"Fsm");
  return ManagedString(Pointer(fsm,fc,"activeStateName"));
 }
 List<Skill> ReadSkills(ulong actor,FgoGuestMemory.ClassSpec ac,int unique,bool master=false){
  ulong list=Pointer(actor,ac,master?"masterSkillInfo":"skillInfoList");var lc=Object(list,"List`1");int count=Integer(list,lc,"_size");
  if(count<0||count>256)throw new IOException("Invalid skill list size");
  ulong items=Pointer(list,lc,"_items");Object(items,"BattleSkillInfoData[]");ulong capacity=U64(items+24);if(capacity<(ulong)count||capacity>1024)throw new IOException("Invalid skill array");
  var result=new List<Skill>();
  for(int i=0;i<count;i++){
   ulong a=U64(items+32+(ulong)i*8);if(a==0)continue;var c=Class(U64(a));if(c.Name!=(master?"BattleMasterSkillInfoData":"BattleSelfSkillInfoData"))continue;
   if(Flag(a,c,"isPassive"))continue;
   int index=Integer(a,c,"index");if(index<0||index>2)continue;
   if(!master&&Integer(a,c,"svtUniqueId")!=unique)throw new IOException("Skill actor mismatch");
   int cooldown=Integer(a,c,"<chargeTurn>k__BackingField"),sealedTurns=Integer(a,c,"sealedTurn");
   if(cooldown<0||sealedTurns<0)throw new IOException("Invalid skill counters");
   if(result.Any(x=>x.Number==index+1))throw new IOException("Ambiguous skill slot");
   result.Add(new Skill{Number=index+1,SkillId=Integer(a,c,"_skillId"),Level=Integer(a,c,"skilllv"),Cooldown=cooldown,SealedTurns=sealedTurns,CanExecute=cooldown==0&&sealedTurns==0&&Flag(a,c,"canExecSkill")&&Flag(a,c,"isUseSkill")});
  }
  return result.OrderBy(x=>x.Number).ToList();
 }
 ulong[] References(ulong array,string type,int max){
  Object(array,type);ulong length=U64(array+24);if(length>(ulong)max)throw new IOException("Unexpected "+type+" length");
  var result=new ulong[(int)length];for(int i=0;i<result.Length;i++)result[i]=U64(array+32+(ulong)i*8);return result;
 }
 public static string CardType(int type)=>type==1?"Arts":type==2?"Buster":type==3?"Quick":throw new IOException("Unsupported card type");
 public CommandReceipt ReadCommandReceipt(ulong env){
  var ec=Object(env,"BattleFieldEnvironmentData");ulong data=Pointer(env,ec,"<Data>k__BackingField");var dc=Object(data,"BattleData");
  ulong native=Native(data,dc);if(native==0||Pointer(data,dc,"<FieldEnvData>k__BackingField")!=env)throw new IOException("Battle owner is no longer live");
  var result=new CommandReceipt{Environment=Hex(env),BattlePhase=Phase(data,dc),Turn=Integer(data,dc,"turnCount"),Wave=Integer(data,dc,"wavecount")};
  ulong perf=Pointer(env,ec,"<Perf>k__BackingField");var pc=Object(perf,"BattlePerformance");ulong command=Pointer(perf,pc,"commandPerf");var cc=Object(command,"BattlePerformanceCommandCard");
  if(Pointer(command,cc,"Bdata")!=data)throw new IOException("Command belongs to another battle");
  int count=Integer(command,cc,"drawcount");if(count<0||count>3)throw new IOException("Unsupported command count");
  ulong selections=Pointer(command,cc,"selectcommand");Object(selections,"Int32[]");ulong capacity=U64(selections+24);if(capacity<(ulong)count||capacity>32)throw new IOException("Invalid command receipt array");
  var bytes=Read(selections+32,Math.Max(1,count*4));
  ulong cardArray=Pointer(command,cc,"commandlist");var cards=References(cardArray,"BattleCommandData[]",8);
  ulong entries=Pointer(data,dc,"p_entryid");Object(entries,"Int32[]");ulong slots=U64(entries+24);if(slots>6)throw new IOException("Unsupported command owner slots");var ids=Read(entries+32,(int)Math.Max(1,slots*4));
  for(int i=0;i<count;i++){
   int index=BitConverter.ToInt32(bytes,i*4);if(index<0||index>=cards.Length||cards[index]==0)throw new IOException("Invalid command index");
   string key;
   if(index<5)key=(index+1).ToString();
   else{
    var card=Object(cards[index],"BattleCommandData");int unique=Integer(cards[index],card,"uniqueId");var owners=new List<int>();
    if(Integer(cards[index],card,"treasureDvc")<=0)throw new IOException("Selected NP data mismatch");
    for(int slot=0;slot<(int)slots;slot++)if(BitConverter.ToInt32(ids,slot*4)==unique)owners.Add(slot);
    if(owners.Count!=1||owners[0]>2)throw new IOException("Selected NP owner is not uniquely deployed");
    key="np-"+(owners[0]==0?"left":owners[0]==1?"center":"right");
   }
   if(result.SelectedCards.Contains(key))throw new IOException("Duplicate command receipt");result.SelectedCards.Add(key);
  }
  if(Pointer(command,cc,"commandlist")!=cardArray||!cards.SequenceEqual(References(cardArray,"BattleCommandData[]",8))||Pointer(data,dc,"p_entryid")!=entries||!ids.SequenceEqual(Read(entries+32,ids.Length)))throw new IOException("Command owner changed during read");
  if(Native(data,dc)!=native||Integer(command,cc,"drawcount")!=count||!bytes.SequenceEqual(Read(selections+32,bytes.Length))||Integer(data,dc,"turnCount")!=result.Turn)throw new IOException("Command receipt changed during read");
  return result;
 }
 string ReadDisplayedNormalCardType(ulong component,FgoGuestMemory.ClassSpec cc){
  string ReadSprite(string field){
   ulong sprite=Pointer(component,cc,field);var sc=Object(sprite,"UISprite");
   if(Native(sprite,sc)==0)throw new IOException("Normal card sprite is no longer live");
   return ManagedString(Pointer(sprite,sc,"mSpriteName"));
  }
  // A type-changing buff can redraw the card while the original deck type
  // and overwriteSvtCardType still describe the original command card.
  string type=ReadSprite("bg") switch{
   "card_bg_buster"=>"buster","card_bg_arts"=>"arts","card_bg_quick"=>"quick",
   _=>throw new IOException("Unsupported displayed normal card background")
  };
  if(ReadSprite("icon")!="card_icon_"+type||ReadSprite("text")!="card_txt_"+type)
   throw new IOException("Displayed normal card type is changing or ambiguous");
  return type=="buster"?"Buster":type=="arts"?"Arts":"Quick";
 }
 void ReadCards(ulong env,ulong data,FgoGuestMemory.ClassSpec dc,Result result,bool readDisplayedTypes,bool includeCriticalPercent){
  if(result.BattlePhase!="Tactical_Command"){result.CardsStatus="not-card-selection";return;}
  var ec=Object(env,"BattleFieldEnvironmentData");ulong perf=Pointer(env,ec,"<Perf>k__BackingField");var pc=Object(perf,"BattlePerformance");
  ulong command=Pointer(perf,pc,"commandPerf");var cc=Object(command,"BattlePerformanceCommandCard");
  if(Pointer(command,cc,"Bdata")!=data)throw new IOException("Card controller belongs to another battle");
  ulong array=Pointer(command,cc,"commandlist"),componentsArray=Pointer(command,cc,"commandCompArray");
  var pointers=References(array,"BattleCommandData[]",16);var components=References(componentsArray,"BattleCommandComponent[]",16);
  if(pointers.Length<6||pointers.Length>8||components.Length<8)throw new IOException("Unsupported card layout");
  int count=Integer(command,cc,"drawcount"),limit=Integer(command,cc,"maxdrawcount");
  if(limit!=3||count<0||count>limit)throw new IOException("Unsupported card selection count");
  result.CardSelectionLimit=limit;
  for(int i=0;i<pointers.Length;i++){
   ulong a=pointers[i];if(a==0){if(i<5)throw new IOException("Missing normal card");continue;}var ac=Object(a,"BattleCommandData");
   int unique=Integer(a,ac,"uniqueId"),svt=Integer(a,ac,"svtId"),np=Integer(a,ac,"treasureDvc"),type=Integer(a,ac,"_type"),overwritten=Integer(a,ac,"overwriteSvtCardType");
   if(overwritten>=0)type=overwritten;
   var owner=result.Members.SingleOrDefault(x=>x.UniqueId==unique&&x.ServantId==svt);if(owner==null)throw new IOException("Card owner is not deployed");
   if((i<5&&np!=0)||(i>=5&&(np<=0||owner.Slot<0||owner.Slot>2)))throw new IOException("Card kind/slot mismatch");
   int display=i<5?i:5+owner.Slot;ulong comp=components[display];var component=Object(comp,"BattleCommandComponent");
   if(Pointer(comp,component,"data")!=a)throw new IOException("Card display/data mismatch");
   if(result.Cards.Any(x=>x.Index==display))throw new IOException("Duplicate card display slot");
   ulong seal=Pointer(comp,component,"sealStatus");var sc=Object(seal,"BattleCommandSealStatus");
   if(Pointer(seal,sc,"battleCommandData")!=a||Pointer(seal,sc,"data")!=data)throw new IOException("Card restriction data mismatch");
   ulong restrictions=Pointer(seal,sc,"statusList");var rc=Object(restrictions,"List`1");int blocked=Integer(restrictions,rc,"_size");if(blocked<0||blocked>128)throw new IOException("Invalid card restrictions");
   int? critical=null;
   if(i<5&&includeCriticalPercent){ulong roll=Pointer(comp,component,"criticallabel");var rollClass=Object(roll,"DrumRollLabel");int now=Integer(roll,rollClass,"nowvalue"),next=Integer(roll,rollClass,"nextvalue");
    if(now!=next||now<0||now>100)throw new IOException("Critical display is changing or unsupported");critical=now;}
   string effectiveType=readDisplayedTypes&&i<5?ReadDisplayedNormalCardType(comp,component):CardType(type);
   result.Cards.Add(new Card{Key=i<5?(i+1).ToString():"np-"+owner.Position,Index=display,CommandIndex=i,Kind=i<5?"normal":"np",Type=effectiveType,OwnerPosition=owner.Position,OwnerUniqueId=unique,ServantId=svt,TreasureDeviceId=np,CriticalPercent=critical,
    Selected=Flag(comp,component,"selectflg"),CanSelect=owner.Hp>0&&blocked==0&&Pointer(seal,sc,"<SleepBuff>k__BackingField")==0&&(i<5||owner.NpRaw>=10000),CanSelectInactiveNormal=i<5&&owner.Hp>0});
  }
  ulong selected=Pointer(command,cc,"selectcommand");Object(selected,"Int32[]");ulong selectedLength=U64(selected+24);if(selectedLength<(ulong)count||selectedLength>32)throw new IOException("Invalid selection array");
  for(int i=0;i<count;i++){int index=I32(selected+32+(ulong)i*4);var card=result.Cards.SingleOrDefault(x=>x.CommandIndex==index);if(card==null||result.SelectedCards.Contains(card.Key))throw new IOException("Invalid selected card");result.SelectedCards.Add(card.Key);}
  if(result.Cards.Count(x=>x.Selected)!=count||result.Cards.Any(x=>x.Selected!=result.SelectedCards.Contains(x.Key)))throw new IOException("Card selection is changing");
  if(!pointers.SequenceEqual(References(Pointer(command,cc,"commandlist"),"BattleCommandData[]",16))||!components.SequenceEqual(References(Pointer(command,cc,"commandCompArray"),"BattleCommandComponent[]",16))||Integer(command,cc,"drawcount")!=count)throw new IOException("Card list changed during read");
  result.CardsStatus="matched";
 }
 public Result ReadParty(ulong[] environmentAddresses,bool includeSkills=false,bool includeCards=false,bool readDisplayedTypes=false,bool includeCriticalPercent=true) {
  var result=new Result();var live=new List<(ulong Env,ulong Data,ulong Logic,FgoGuestMemory.ClassSpec DataClass)>();
  foreach(ulong env in environmentAddresses.Distinct()) {
   var check=new EnvironmentCheck{Address=Hex(env)};result.Environments.Add(check);
   try {
    var ec=Object(env,"BattleFieldEnvironmentData");
    ulong data=Pointer(env,ec,"<Data>k__BackingField"),logic=Pointer(env,ec,"<Logic>k__BackingField");
    check.DataAddress=Hex(data);check.LogicAddress=Hex(logic);
    var dc=Object(data,"BattleData");var lc=Object(logic,"BattleLogic");check.DataClass=dc.Address;
    if(Native(data,dc)==0||Native(logic,lc)==0){check.Status="destroyed-native-owner";continue;}
    if(Pointer(data,dc,"<FieldEnvData>k__BackingField")!=env||Pointer(logic,lc,"data")!=data){check.Status="owner-link-mismatch";continue;}
    if(Flag(data,dc,"endbattleFlg")||Flag(data,dc,"isAllBattleEnd")){check.Status="battle-ended";continue;}
    check.Status="live";live.Add((env,data,logic,dc));
   }catch(IOException ex){check.Status="unreadable: "+ex.Message;}
  }
  if(live.Count!=1){result.Status=live.Count==0?"unavailable":"ambiguous";result.Reason="Expected one live native battle owner, found "+live.Count;return result;}
  var selected=live[0];result.EnvironmentAddress=Hex(selected.Env);result.DataAddress=Hex(selected.Data);
  var dataClass=selected.DataClass;
  if(includeSkills||includeCards)result.BattlePhase=Phase(selected.Data,dataClass);
  var environmentClass=Object(selected.Env,"BattleFieldEnvironmentData");var logicClass=Object(selected.Logic,"BattleLogic");
  ulong dataNative=Native(selected.Data,dataClass),logicNative=Native(selected.Logic,logicClass);
  ulong playerList=Pointer(selected.Data,dataClass,"player_datalist");var listClass=Object(playerList,"List`1");
  int playerCount=Integer(playerList,listClass,"_size");if(playerCount<0||playerCount>128)throw new IOException("Unexpected player list size");
  ulong items=Pointer(playerList,listClass,"_items");Object(items,"BattleServantData[]");
  ulong capacity=U64(items+24);if(capacity<(ulong)playerCount||capacity>1024)throw new IOException("Invalid player array capacity");
  ulong entries=Pointer(selected.Data,dataClass,"p_entryid");Object(entries,"Int32[]");
  ulong entryCount=U64(entries+24);if(entryCount>6)throw new IOException("Unexpected frontline size");
  var ids=Read(entries+32,(int)Math.Max(1,entryCount*4));
  var actors=new Dictionary<int,(ulong Address,FgoGuestMemory.ClassSpec Class)>();
  var playerPointers=Read(items+32,Math.Max(1,playerCount*8));
  for(int i=0;i<playerCount;i++) {
   ulong actor=BitConverter.ToUInt64(playerPointers,i*8);if(actor==0)continue;
   var ac=Object(actor,"BattleServantData");
   if(Pointer(actor,ac,"<FieldEnvData>k__BackingField")!=selected.Env)throw new IOException("Player belongs to a different battlefield");
   int unique=Integer(actor,ac,"uniqueId");if(actors.ContainsKey(unique))throw new IOException("Duplicate battle unique ID");
   actors[unique]=(actor,ac);
  }
  var deployed=new HashSet<int>();
  for(int slot=0;slot<(int)entryCount;slot++) {
   int unique=BitConverter.ToInt32(ids,slot*4);if(unique<=0)continue;
   if(!deployed.Add(unique))throw new IOException("Duplicate deployment ID");
   if(!actors.TryGetValue(unique,out var actor))throw new IOException("Frontline ID missing from player list");
   var ac=actor.Class;ulong a=actor.Address;
   int hp=Integer(a,ac,"<hp>k__BackingField"),max=Integer(a,ac,"maxhp"),np=Integer(a,ac,"np"),unit=Integer(a,ac,"lineMaxNp");
   int resultHp=Integer(a,ac,"<resultHp>k__BackingField");
   if(hp<0||max<=0||np<0||np>30000||unit!=10000)throw new IOException("Battle numeric values invalid");
   if(resultHp!=hp)throw new IOException("Battle animation has an unsettled HP result; retry");
   ulong idAddress=a+(ulong)Field(ac,"svtId");var obscured=Read(idAddress,8);int servant=BitConverter.ToInt32(obscured,0)^BitConverter.ToInt32(obscured,4);
   if(servant<=0)throw new IOException("Invalid servant ID");
   result.Members.Add(new Member{Slot=slot,Position=slot==0?"left":slot==1?"center":slot==2?"right":"slot-"+slot,UniqueId=unique,Index=Integer(a,ac,"index"),ServantId=servant,Hp=hp,MaxHp=max,NpRaw=np,NpPercent=np/100.0,VirtualAddress=Hex(a),HpAddress=Hex(a+(ulong)Field(ac,"<hp>k__BackingField"))});
  }
  var validateEnemies=ReadEnemies(selected.Data,dataClass,selected.Env,result);
  if(includeSkills){
   result.MasterSkills=ReadSkills(selected.Data,dataClass,0,true);
   var mastersAgain=ReadSkills(selected.Data,dataClass,0,true);
   if(!result.MasterSkills.Select(x=>(x.Number,x.SkillId,x.Cooldown,x.SealedTurns,x.CanExecute)).SequenceEqual(mastersAgain.Select(x=>(x.Number,x.SkillId,x.Cooldown,x.SealedTurns,x.CanExecute))))throw new IOException("Master skills changed during read");
   foreach(var member in result.Members){var a=actors[member.UniqueId];member.Skills=ReadSkills(a.Address,a.Class,member.UniqueId);}
   foreach(var member in result.Members){var a=actors[member.UniqueId];var again=ReadSkills(a.Address,a.Class,member.UniqueId);
    if(!member.Skills.Select(x=>(x.Number,x.SkillId,x.Cooldown,x.SealedTurns,x.CanExecute)).SequenceEqual(again.Select(x=>(x.Number,x.SkillId,x.Cooldown,x.SealedTurns,x.CanExecute))))throw new IOException("Skills changed during read");}
   if(Phase(selected.Data,dataClass)!=result.BattlePhase)throw new IOException("Battle phase changed during read");
  }
  if(includeCards){
   ReadCards(selected.Env,selected.Data,dataClass,result,readDisplayedTypes,includeCriticalPercent);
   var again=new Result{BattlePhase=result.BattlePhase,Members=result.Members};ReadCards(selected.Env,selected.Data,dataClass,again,readDisplayedTypes,includeCriticalPercent);
   if(result.CardsStatus!=again.CardsStatus||!result.SelectedCards.SequenceEqual(again.SelectedCards)
    ||!result.Cards.Select(x=>(x.Key,x.CommandIndex,x.Type,x.OwnerUniqueId,x.ServantId,x.TreasureDeviceId,x.CriticalPercent,x.CanSelect,x.CanSelectInactiveNormal,x.Selected)).SequenceEqual(again.Cards.Select(x=>(x.Key,x.CommandIndex,x.Type,x.OwnerUniqueId,x.ServantId,x.TreasureDeviceId,x.CriticalPercent,x.CanSelect,x.CanSelectInactiveNormal,x.Selected))))throw new IOException("Card state changed during read");
   if(Phase(selected.Data,dataClass)!=result.BattlePhase)throw new IOException("Battle phase changed during card read");
  }
  validateEnemies();
  if(dataNative==0||logicNative==0||Native(selected.Data,dataClass)!=dataNative||Native(selected.Logic,logicClass)!=logicNative
   ||Pointer(selected.Env,environmentClass,"<Data>k__BackingField")!=selected.Data||Pointer(selected.Env,environmentClass,"<Logic>k__BackingField")!=selected.Logic
   ||Pointer(selected.Data,dataClass,"<FieldEnvData>k__BackingField")!=selected.Env||Pointer(selected.Logic,logicClass,"data")!=selected.Data
   ||Pointer(selected.Data,dataClass,"player_datalist")!=playerList||Pointer(selected.Data,dataClass,"p_entryid")!=entries||Pointer(playerList,listClass,"_items")!=items
   ||U64(entries+24)!=entryCount||!ids.SequenceEqual(Read(entries+32,ids.Length))||!playerPointers.SequenceEqual(Read(items+32,playerPointers.Length))||Integer(playerList,listClass,"_size")!=playerCount
   ||Flag(selected.Data,dataClass,"endbattleFlg")||Flag(selected.Data,dataClass,"isAllBattleEnd"))throw new IOException("Battle ownership changed during read");
  foreach(var m in result.Members){var actor=actors[m.UniqueId];if(Integer(actor.Address,actor.Class,"<hp>k__BackingField")!=m.Hp||Integer(actor.Address,actor.Class,"np")!=m.NpRaw)throw new IOException("Battle values changed during read");}
  result.PlayerCount=playerCount;result.Turn=Integer(selected.Data,dataClass,"turnCount");result.Wave=Integer(selected.Data,dataClass,"wavecount");
  result.Status=result.Members.Count>0?"matched":"unavailable";result.Reason=result.Members.Count>0?"Read frontline IDs from the one live BattleData owner":"No deployed players";return result;
 }
}

