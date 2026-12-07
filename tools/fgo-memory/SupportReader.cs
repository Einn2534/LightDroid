using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

// No game calls, taps, OCR, memory writes or stored answers. Every offset is
// resolved from the running build's IL2CPP fields (including inherited fields).
public sealed class FgoSupportReader : IDisposable {
 readonly Func<ulong,int,byte[]> read;
 readonly Func<ulong,FgoGuestMemory.ClassSpec> describe;
 readonly Dictionary<ulong,FgoGuestMemory.ClassSpec> classes=new();
 readonly Dictionary<(ulong,int),byte[]> observed=new();
 readonly FgoGuestMemory.ReadSession session;
 public FgoSupportReader(Func<ulong,int,byte[]> read,Func<ulong,FgoGuestMemory.ClassSpec> describe){this.read=read;this.describe=describe;}
 public FgoSupportReader(int pid,FgoGuestMemory.PagingRoot root,FgoGuestMemory.ClassSpec[] schema){session=new FgoGuestMemory.ReadSession(pid,root);read=session.ReadVirtual;describe=a=>RestoreFieldNames(FgoGuestMemory.DescribeClass(read,a),schema);}
 public void Dispose()=>session?.Dispose();
 public static FgoGuestMemory.ClassSpec RestoreFieldNames(FgoGuestMemory.ClassSpec current,FgoGuestMemory.ClassSpec[] schema){
  var known=schema.FirstOrDefault(x=>x.Name==current.Name&&x.Namespace==current.Namespace);if(known==null)return current;
  if(current.InstanceSize!=known.InstanceSize||current.Fields.Count!=known.Fields.Count)throw new IOException("Support runtime schema size mismatch: "+current.Name);
  int anchors=0;for(int i=0;i<current.Fields.Count;i++){var f=current.Fields[i];var k=known.Fields[i];if(f.Offset!=k.Offset||(f.Name!=null&&k.Name!=null&&f.Name!=k.Name))throw new IOException("Support runtime schema field mismatch: "+current.Name);if(f.Name!=null&&k.Name!=null)anchors++;}
  if(anchors<Math.Min(8,known.Fields.Count(x=>x.Name!=null)))throw new IOException("Insufficient support schema anchors: "+current.Name);
  for(int i=0;i<current.Fields.Count;i++)if(current.Fields[i].Name==null&&current.Fields[i].NameError!=null)current.Fields[i].Name=known.Fields[i].Name;return current;
 }
 public FgoGuestMemory.ClassSpec[] Metadata()=>classes.Values.ToArray();
 public sealed class Skill {public int? Number;public int Id,Level;}
 public sealed class Equip {public int Slot,Id,Level,LimitCount,Hp,Atk;}
 public sealed class Candidate {
  public int Row,SourceIndex,ServantId,ClassId,UserLevel,Level,TreasureDeviceId,TreasureDeviceLevel,Hp,Atk,Ascension,DisplayAscension,SupportDeckId,ClassBoard,GrandClassBoard;
  public string UserName,Message,ServantName,DisplayedServantName,DisplayedTreasureDevice,LoginDisplay,Source;
  public bool GrandSupport,Npc,ViewBound,EquipmentSourceVerified=true;
  public string Identity;
  public RowLayout Layout;
  public List<string> Restrictions=new();
  public List<Skill> Skills=new(),AppendSkills=new();
  public List<Equip> Equipment=new();
 }
 public sealed class RowLayout {public double X,Y,Top,Bottom,ClipTop,ClipBottom;public bool FullyVisible;}
 public sealed class SelectionReceipt {public string ManagerAddress,RootAddress,State;public int OwnerState,SelectedSourceIndex,LastSelectedIndex,QuestId,QuestPhase;public ulong SelectedFriendCode;public bool InputEnabled,CallbackCleared,ScreenDestroyed;}
 public sealed class Snapshot {
  public string Status="matched",Screen="support-selection",State,ManagerAddress,RootAddress;
  public int QuestId,QuestPhase;
  public List<Candidate> Candidates=new();
 }
 sealed class Binding {public ulong Manager,Root,Maker,Fsm;public int VersionCode,QuestId,QuestPhase;public FgoGuestMemory.ClassSpec Mc,Rc;public string State;}
 byte[] Read(ulong a,int n){
  if(a<4096||a>=0x800000000000UL||n<1||n>65536)throw new IOException("Invalid support read range");
  byte[] b;try{b=read(a,n);}catch(IOException e){throw new IOException("Support value page unavailable: "+e.Message,e);}if(b.Length!=n)throw new IOException("Short support read");
  var key=(a,n);if(observed.TryGetValue(key,out var old)&&!old.SequenceEqual(b))throw new IOException("Support data changed during read");
  if(observed.Count>=30000)throw new IOException("Support read limit exceeded");observed[key]=b;return b;
 }
 ulong U(ulong a)=>BitConverter.ToUInt64(Read(a,8),0);
 int I(ulong a)=>BitConverter.ToInt32(Read(a,4),0);
 FgoGuestMemory.ClassSpec Class(ulong a){if(!classes.TryGetValue(a,out var c)){c=describe(a);classes.Add(a,c);}return c;}
 FgoGuestMemory.ClassSpec Obj(ulong a,string expected){var c=Class(U(a));if(c.Name!=expected)throw new IOException("Expected "+expected+", found "+c.Name);return c;}
 int Field(FgoGuestMemory.ClassSpec c,string name){
  for(int d=0;d<12;d++){var f=c.Fields.SingleOrDefault(x=>x.Name==name);if(f!=null){if(f.Offset<0||f.Offset>65536)throw new IOException("Invalid support field offset");return f.Offset;}if(c.Parent==0)break;c=Class(c.Parent);}
  throw new IOException("Support runtime field unavailable: "+name);
 }
 ulong P(ulong a,FgoGuestMemory.ClassSpec c,string f)=>U(a+(ulong)Field(c,f));
 int N(ulong a,FgoGuestMemory.ClassSpec c,string f)=>I(a+(ulong)Field(c,f));
 bool Flag(ulong a,FgoGuestMemory.ClassSpec c,string f){byte value=Read(a+(ulong)Field(c,f),1)[0];if(value>1)throw new IOException("Invalid support flag: "+f);return value==1;}
 void Live(ulong a,FgoGuestMemory.ClassSpec c){if(P(a,c,"m_CachedPtr")==0)throw new IOException("Destroyed support screen object");}
 int Id(ulong a,FgoGuestMemory.ClassSpec c,string f){ulong p=a+(ulong)Field(c,f);return I(p)^I(p+4);}
 string Str(ulong a){if(a==0)return null;var c=Obj(a,"String");int n=N(a,c,"_stringLength");if(n<0||n>2048)throw new IOException("Invalid support string length");return n==0?"":System.Text.Encoding.Unicode.GetString(Read(a+(ulong)Field(c,"_firstChar"),n*2));}
 ulong[] Array(ulong a,string name,int max){Obj(a,name);if(U(a+16)!=0)throw new IOException("Support array is not a zero-based vector");ulong count=U(a+24);if(count>(ulong)max)throw new IOException("Support array exceeds bounds");var result=new ulong[(int)count];for(int i=0;i<result.Length;i++)result[i]=U(a+32+(ulong)i*8);return result;}
 ulong[] List(ulong a,string arrayName,int max){var c=Obj(a,"List`1");int n=N(a,c,"_size");N(a,c,"_version");if(n<0||n>max)throw new IOException("Support list exceeds bounds");var items=Array(P(a,c,"_items"),arrayName,max*2);if(n>items.Length)throw new IOException("Support list capacity mismatch");return items.Take(n).ToArray();}
 Binding Bind(ulong manager){
  var mc=Obj(manager,"FollowerSelectItemListViewManager");Live(manager,mc);
  ulong callback=P(manager,mc,"callbackFunc");var cc=Obj(callback,"CallbackFunc");ulong owner=P(callback,cc,"m_target");var rc=Obj(owner,"FollowerRootComponent");Live(owner,rc);
  if(P(owner,rc,"operationItemListViewManager")!=manager)throw new IOException("Foreign support manager");
  // Build 500 retains a nonnegative selection index even while the live screen
  // is waiting again. Track it for consistency; the owner state and FSM below
  // establish whether selection is active.
  if(N(owner,rc,"state")!=3||N(owner,rc,"selectItemNum") < -1||Flag(owner,rc,"isForceFadeOut")||!Flag(manager,mc,"isInput")||Flag(manager,mc,"isScrollRefresh"))throw new IOException("Support screen is not awaiting selection");
  ulong maker=P(owner,rc,"myFSM");var pc=Obj(maker,"PlayMakerFSM");Live(maker,pc);ulong fsm=P(maker,pc,"fsm");var fc=Obj(fsm,"Fsm");
  if(P(fsm,fc,"owner")!=maker)throw new IOException("Foreign support FSM");string state=Str(P(fsm,fc,"activeStateName"));
  if(state!="WaitShowFriend")throw new IOException("Unsupported support screen phase: "+state);
  return new Binding{Manager=manager,Root=owner,Maker=maker,Fsm=fsm,Mc=mc,Rc=rc,State=state};
 }
 public Snapshot ReadCandidates(ulong[] managerCandidates,bool includeLayout=false,int versionCode=0){
  var valid=new List<ulong>();var failures=new List<string>();foreach(ulong a in managerCandidates.Distinct()){observed.Clear();try{Bind(a);valid.Add(a);}catch(IOException e){failures.Add(e.Message);} }
  if(valid.Count!=1)throw new IOException(valid.Count==0?"No active support selection screen. "+string.Join("; ",failures.Distinct().Take(3)):"Multiple active support selection screens");
  observed.Clear();var b=Bind(valid[0]);b.VersionCode=versionCode;b.QuestId=N(b.Manager,b.Mc,"questId");b.QuestPhase=N(b.Manager,b.Mc,"questPhase");
  var result=new Snapshot{State=b.State,ManagerAddress="0x"+b.Manager.ToString("X"),RootAddress="0x"+b.Root.ToString("X"),QuestId=b.QuestId,QuestPhase=b.QuestPhase};
  var source=List(P(b.Manager,b.Mc,"itemList"),"ListViewItem[]",2048).ToHashSet();
  var sorted=List(P(b.Manager,b.Mc,"itemSortList"),"ListViewItem[]",2048);
  if(sorted.Distinct().Count()!=sorted.Length||sorted.Any(a=>a==0||!source.Contains(a)))throw new IOException("Sorted support list is not bound to its source");
  if(sorted.Length>0&&!sorted.Contains(P(b.Manager,b.Mc,"topItem")))throw new IOException("Top support row is not in the sorted list");
  ulong option=P(b.Manager,b.Mc,"followerSelectItemOption");Obj(option,"FollowerSelectItemOption");
  for(int i=0;i<sorted.Length;i++)result.Candidates.Add(Row(b,option,sorted[i],i,includeLayout));
  Bind(b.Manager);
  foreach(var entry in observed)if(!read(entry.Key.Item1,entry.Key.Item2).SequenceEqual(entry.Value))throw new IOException("Support snapshot changed before validation completed");
  return result;
 }
 Candidate Row(Binding b,ulong option,ulong item,int index,bool includeLayout){
  var ic=Obj(item,"FollowerSelectItemListViewItem");if(N(item,ic,"sortIndex")!=index||P(item,ic,"<Option>k__BackingField")!=option)throw new IOException("Support row order/owner mismatch");
  if(Flag(item,ic,"<IsRecommendFollower>k__BackingField"))throw new IOException("Recommended support data layout is not verified");
  ulong follower=P(item,ic,"followerInfo");var fc=Obj(follower,"FollowerInfo");ulong user=P(follower,fc,"userId");
  ulong servant=P(item,ic,"servantEntity");var sc=Obj(servant,"ServantEntity");int servantId=Id(servant,sc,"id");
  if(servantId<=0)throw new IOException("Invalid support servant ID");
  var row=new Candidate{Row=index+1,SourceIndex=N(item,ic,"index"),UserName=Str(P(follower,fc,"userName")),UserLevel=N(follower,fc,"userLv"),Message=Str(P(follower,fc,"message")),
   ServantId=servantId,ServantName=Str(P(servant,sc,"battleName")),ClassId=N(servant,sc,"classId"),GrandSupport=Flag(item,ic,"<IsGrandSupport>k__BackingField"),Npc=Flag(item,ic,"isNpc"),
   Hp=N(item,ic,"hp"),Atk=N(item,ic,"atk"),SupportDeckId=N(item,ic,"supportDeckId"),ClassBoard=N(item,ic,"openClassBoardNum"),GrandClassBoard=N(item,ic,"openGrandClassBoardNum")};
  int followerIndex=N(item,ic,"followerIndex");if(followerIndex<0||followerIndex>511)throw new IOException("Invalid support follower index");
  // Verified event NPC rows use All (8) or the Berserker tab (7), with
  // no player support deck (0). The selected tab is not the NPC's class:
  // their leader source uses class 0 / deck 1. They remain marked NPC
  // and excluded from normal automated selection.
  int sourceClass=N(item,ic,"followerClassId");
  if(row.Npc){
   int master=N(follower,fc,"npcFollowerSvtId");
   // The tenth main mixes three event NPCs on tab 9 with normal player rows.
   bool tenthMainNpc=sourceClass==9&&b.VersionCode==506&&b.QuestId==94164010&&b.QuestPhase==1&&followerIndex==0&&
    ((master==94164008&&servantId==702900&&row.ClassId==7)||(master==94164007&&servantId==604000&&row.ClassId==6)||
     (master==94164006&&servantId==104400&&row.ClassId==1));
   if(row.GrandSupport||row.SupportDeckId!=0||(sourceClass!=8&&sourceClass!=7&&!tenthMainNpc)||
    master<=0||N(follower,fc,"npcInitIdx")!=followerIndex)throw new IOException("Unsupported NPC support source layout");
  }
  var matches=new Dictionary<ulong,string>();
  foreach(string hash in row.GrandSupport?new[]{"userSvtGrandHash"}:new[]{"userSvtLeaderHash","eventUserSvtLeaderHash"}){
   ulong array=P(follower,fc,hash);if(array==0)continue;var entries=Array(array,"ServantLeaderInfo[]",512);if(followerIndex>=entries.Length||entries[followerIndex]==0)continue;
   ulong leader=entries[followerIndex];var lc=Obj(leader,"ServantLeaderInfo");
   if(P(leader,lc,"userId")!=user||Id(leader,lc,"svtId")!=servantId)continue;
   if(row.Npc){
    if(N(leader,lc,"npcFlag")!=1||N(leader,lc,"supportDeckId")!=1||N(leader,lc,"classId")!=0||P(leader,lc,"baseServantEntity")!=servant)continue;
   }else if(!row.GrandSupport&&(N(leader,lc,"supportDeckId")!=row.SupportDeckId||N(leader,lc,"classId")!=N(item,ic,"followerClassId")))continue;
   matches[leader]=hash;
  }
  if(matches.Count!=1)throw new IOException("Support servant data is missing or ambiguous");
  ulong chosen=matches.Keys.Single();var cl=Obj(chosen,"ServantLeaderInfo");row.Source=matches[chosen];
  row.Identity=$"{item:X}:{follower:X}:{chosen:X}:{user:X}";
  if(N(chosen,cl,"hp")!=row.Hp||N(chosen,cl,"atk")!=row.Atk||P(chosen,cl,"baseServantEntity")!=servant)throw new IOException("Support displayed and source stats disagree");
  row.Level=N(chosen,cl,"lv");row.Ascension=N(chosen,cl,"limitCount");row.DisplayAscension=N(chosen,cl,"dispLimitCount");row.TreasureDeviceId=N(chosen,cl,"treasureDeviceId");row.TreasureDeviceLevel=N(chosen,cl,"treasureDeviceLv");
  if(row.Level<1||row.Level>200||row.TreasureDeviceLevel<1||row.TreasureDeviceLevel>5||row.Hp<=0||row.Atk<0||row.UserLevel<0||row.UserLevel>300)throw new IOException("Invalid support values");
  for(int n=1;n<=3;n++){var s=new Skill{Number=n,Id=N(chosen,cl,"skillId"+n),Level=N(chosen,cl,"skillLv"+n)};if(s.Level<0||s.Level>10||s.Id<0)throw new IOException("Invalid support skill");row.Skills.Add(s);}
  ulong append=P(chosen,cl,"appendPassiveSkill");if(append!=0)foreach(ulong a in Array(append,"AppendPassiveSkillInfo[]",16)){var ac=Obj(a,"AppendPassiveSkillInfo");var s=new Skill{Id=N(a,ac,"skillId"),Level=N(a,ac,"skillLv")};if(s.Id<=0||s.Level<1||s.Level>10)throw new IOException("Invalid append skill");row.AppendSkills.Add(s);}
  // NPC equipment can belong to the current player instead of the synthetic
  // follower user. Until that inventory binding is supported, return an
  // explicit unverified marker rather than inventing an empty equipment set.
  // Normal friend selection excludes NPC rows. The map-event NPC path uses
  // separate source/party receipts and does not accept equipment criteria.
  if(row.Npc)row.EquipmentSourceVerified=false;
  else for(int slot=1;slot<=3;slot++){ulong e=P(chosen,cl,"equipTarget"+slot);if(e==0)continue;var ec=Obj(e,"EquipTargetInfo");int id=Id(e,ec,"svtId");if(id==0)continue;if(id<0||P(e,ec,"userId")!=user)throw new IOException("Foreign support equipment");var eq=new Equip{Slot=slot,Id=id,Level=N(e,ec,"lv"),LimitCount=N(e,ec,"limitCount"),Hp=N(e,ec,"hp"),Atk=N(e,ec,"atk")};if(eq.Level<1||eq.Level>200||eq.LimitCount<0||eq.LimitCount>4)throw new IOException("Invalid support equipment");row.Equipment.Add(eq);}
  foreach(string flag in new[]{"isQuestRestriction","isUniqueSvtRestriction","isUniqueIndividualityRestriction","<IsSlotRestriction>k__BackingField","<IsClassRestriction>k__BackingField","<IsGrandServantRestrictionSupport>k__BackingField","<IsDataLost>k__BackingField"})if(Flag(item,ic,flag))row.Restrictions.Add(flag);
  ulong view=P(item,ic,"viewObject");if(view!=0){var vc=Obj(view,"FollowerSelectItemListViewObject");Live(view,vc);if(P(view,vc,"manager")!=b.Manager||P(view,vc,"linkItem")!=item)throw new IOException("Recycled support row view");
   ulong draw=P(view,vc,"itemDraw");var dc=Obj(draw,"FollowerSelectItemListViewItemDraw");Live(draw,dc);row.ViewBound=true;
   string prefix=row.GrandSupport?"grandSvt":"svt";row.DisplayedServantName=RangeLabel(P(draw,dc,prefix+"NameRangeLabel"));row.DisplayedTreasureDevice=RangeLabel(P(draw,dc,prefix+"NpRangeLabel"));
   string name=Label(P(draw,dc,row.GrandSupport?"grandPlayerNameLabel":"playerNameLabel"));
   if(row.Npc?(name!=""||row.DisplayedServantName!=row.UserName):name!=row.UserName)throw new IOException("Rendered support name does not match its row");row.LoginDisplay=Label(P(draw,dc,"loginDataLabel"));
   if(includeLayout)row.Layout=Layout(draw,dc);
  }
  return row;
 }
 float[] Floats(ulong a,FgoGuestMemory.ClassSpec c,string name,int count){var bytes=Read(a+(ulong)Field(c,name),count*4);var values=new float[count];for(int i=0;i<count;i++){values[i]=BitConverter.ToSingle(bytes,i*4);if(!float.IsFinite(values[i]))throw new IOException("Invalid support geometry");}return values;}
 RowLayout Layout(ulong draw,FgoGuestMemory.ClassSpec dc){
  ulong sprite=P(draw,dc,"baseSprite");var sc=Obj(sprite,"UISprite");Live(sprite,sc);
  ulong panel=P(sprite,sc,"panel");var pc=Obj(panel,"UIPanel");Live(panel,pc);
  var matrix=Floats(sprite,sc,"mLocalToPanel",16);var world=Floats(panel,pc,"worldToLocal",16);
  var clip=Floats(panel,pc,"mClipRange",4);var offset=Floats(panel,pc,"mClipOffset",2);
  int width=N(sprite,sc,"mWidth"),height=N(sprite,sc,"mHeight"),pivot=N(sprite,sc,"mPivot");
  return ProjectLayout(matrix,world,clip,offset,width,height,pivot);
 }
 // Verified build-500 landscape NGUI camera: orthographic size 1, 1280x720,
 // 576 logical units high. Only translation is allowed to vary while scrolling.
 public static RowLayout ProjectLayout(float[] m,float[] w,float[] clip,float[] offset,int width,int height,int pivot){
  if(m.Length!=16||w.Length!=16||clip.Length!=4||offset.Length!=2||m.Concat(w).Concat(clip).Concat(offset).Any(v=>!float.IsFinite(v)))throw new IOException("Invalid support projection");
  for(int i=0;i<16;i++){if(i==12||i==13)continue;float a=(i==0||i==5||i==10||i==15)?1:0;float b=i==15?1:(i==0||i==5||i==10)?288:0;if(Math.Abs(m[i]-a)>0.02||Math.Abs(w[i]-b)>0.02)throw new IOException("Unsupported support projection");}
  if(width!=819||height!=155||pivot!=4||Math.Abs(clip[2]-960)>0.1||Math.Abs(clip[3]-430)>0.1)throw new IOException("Unsupported support row/viewport layout");
  double x=640+(m[12]-80-w[12])*1.25,y=360-(m[13]-w[13])*1.25;
  double ct=360-(clip[1]+offset[1]+clip[3]/2-w[13])*1.25,cb=ct+clip[3]*1.25;
  if(x<350||x>800||Math.Abs(ct-172.5)>2||Math.Abs(cb-710)>2)throw new IOException("Support viewport moved unexpectedly");
  double top=y-height*0.625,bottom=y+height*0.625;
  return new RowLayout{X=x,Y=y,Top=top,Bottom=bottom,ClipTop=ct,ClipBottom=cb,FullyVisible=top>=ct+4&&bottom<=cb-4};
 }
 public SelectionReceipt ReadSelectionReceipt(ulong manager,ulong owner){
  observed.Clear();var mc=Obj(manager,"FollowerSelectItemListViewManager");
  var rc=Obj(owner,"FollowerRootComponent");
  if(P(owner,rc,"operationItemListViewManager")!=manager)throw new IOException("Foreign support receipt manager");
  ulong maker=P(owner,rc,"myFSM");var pc=Obj(maker,"PlayMakerFSM");ulong fsm=P(maker,pc,"fsm");var fc=Obj(fsm,"Fsm");if(P(fsm,fc,"owner")!=maker)throw new IOException("Foreign support receipt FSM");
  var result=new SelectionReceipt{ManagerAddress="0x"+manager.ToString("X"),RootAddress="0x"+owner.ToString("X"),State=Str(P(fsm,fc,"activeStateName")),OwnerState=N(owner,rc,"state"),SelectedSourceIndex=N(owner,rc,"selectItemNum"),SelectedFriendCode=U(owner+(ulong)Field(rc,"selectFriendCode")),LastSelectedIndex=N(manager,mc,"lastSelectIndex"),InputEnabled=Flag(manager,mc,"isInput"),CallbackCleared=P(manager,mc,"callbackFunc")==0,QuestId=N(manager,mc,"questId"),QuestPhase=N(manager,mc,"questPhase")};
  result.ScreenDestroyed=P(manager,mc,"m_CachedPtr")==0||P(owner,rc,"m_CachedPtr")==0||P(maker,pc,"m_CachedPtr")==0;
  // Repeat quests dispose the native selection UI immediately. Its managed
  // completion record may still be read using the exact pre-input owner.
  // This is only a receipt; candidate reads and all UI inputs still require Live.
  if(result.ScreenDestroyed&&(result.OwnerState!=5||!result.CallbackCleared||!string.IsNullOrEmpty(result.State)||result.SelectedSourceIndex<0||result.QuestId<=0||result.QuestPhase!=1))throw new IOException("Destroyed support screen has no completed selection receipt");
  foreach(var entry in observed)if(!read(entry.Key.Item1,entry.Key.Item2).SequenceEqual(entry.Value))throw new IOException("Support receipt changed during read");return result;
 }
 string Label(ulong a){var c=Obj(a,"UILabel");Live(a,c);return Str(P(a,c,"mText"));}
 string RangeLabel(ulong a){var c=Obj(a,"UIRangeLabel");Live(a,c);return Label(P(a,c,"textLabel"));}
}
