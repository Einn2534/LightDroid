using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

// All values and geometry are read from the live IL2CPP/NGUI objects. No image,
// OCR, guest calls, process-memory writes, or saved UI answers are used.
public sealed partial class FgoFlowReader {
 readonly Func<ulong,int,byte[]> read;
 readonly Func<ulong,FgoGuestMemory.ClassSpec> describe;
 readonly Dictionary<ulong,FgoGuestMemory.ClassSpec> classes=new();
 readonly Dictionary<(ulong,string),int> offsets=new();
 Dictionary<(ulong,int),byte[]> observed=new();
 readonly ulong panelClass,sceneClass,dataClass,uiRootClass;
 bool supportedBattleLayout;
 bool friendSummonLayoutEnabled;
 // Only the dedicated build-505 worker opts in; other automation is unchanged.
 public void EnableFriendSummonLayout(int version){
  if(version!=505)throw new IOException("Unsupported friend summon build: "+version);
  friendSummonLayoutEnabled=true;
 }
 void ValidateFriendSummonCamera(){
  if(uiRootClass==0)throw new IOException("Missing summon UIRoot metadata");
  var rc=Class(uiRootClass);if(rc.Name!="UIRoot")throw new IOException("Foreign summon UIRoot");
  int count=0;
  foreach(ulong a in List(U(rc.StaticFields+(ulong)Field(rc,"list")),64)){
   Object(a,"UIRoot");Live(a);if(N(a,"scalingStyle")!=1)throw new IOException("Unsupported summon root scaling");
   int h=N(a,"manualHeight"),w=N(a,"manualWidth"),min=N(a,"minimumHeight"),max=N(a,"maximumHeight");
   if(h==2048&&w==2560&&min==1024&&max==1024)continue; // High resolution overlay root, never an input permission.
   if(h!=576||w!=1280||min!=320||max!=1536||Flag(a,"fitWidth")||!Flag(a,"fitHeight"))throw new IOException("Unsupported summon UI root height");
   count++;
  }
  if(count==0)throw new IOException("No constrained summon UI root");
  // Each input widget additionally needs the verified 360 or 288 camera matrix.
 }
 public static double[] ProjectFriendSummon(float[] m,float[] w,int width,int height,int pivot){
  if(w.Length!=16)throw new IOException("Invalid summon camera");
  var normalized=(float[])w.Clone();
  for(int i=0;i<16;i++){
   if(i==12||i==13||i==14)continue;
   float expected=i==15?1:(i==0||i==5||i==10)?360:0;
   if(!float.IsFinite(w[i])||Math.Abs(w[i]-expected)>0.05)throw new IOException("Unsupported summon camera matrix");
   if(i==0||i==5||i==10)normalized[i]=288;
  }
  var b=Project(m,normalized,width,height,pivot);
  for(int i=0;i<6;i++){double origin=i%2==0?640:360;b[i]=origin+(b[i]-origin)/1.25;}
  return b;
 }
 public FgoFlowReader(Func<ulong,int,byte[]> read,Func<ulong,FgoGuestMemory.ClassSpec> describe,ulong panelClass,ulong sceneClass,ulong dataClass,ulong uiRootClass=0){this.read=read;this.describe=describe;this.panelClass=panelClass;this.sceneClass=sceneClass;this.dataClass=dataClass;this.uiRootClass=uiRootClass;}
 public sealed class Widget {
  public ulong Address,Panel,PanelOwner; public string Type,Text; public int Depth,PanelDepth,Width,Height;
  public double X,Y,Left,Top,Right,Bottom; public bool FullyVisible,CenterVisible;
  public double VisibleLeft,VisibleTop,VisibleRight,VisibleBottom;public bool VisibleBoundsKnown;
  public bool GeometrySupportsInput=true;
 }
 public sealed class Snapshot {
  public string Status="matched",Source="host-memory",Scene,SceneState;
  public ulong SceneManager,SceneRoot; public bool SceneChanging;
  public List<Widget> Widgets=new();
 }
 public sealed class Inventory {
  public string Status="matched",Source="host-memory",ItemName;public int ItemId,StormPods,ManaPrisms;
  public ulong ItemMaster,UserItemMaster,ItemEntity,UserItemEntity;
 }
 byte[] R(ulong a,int n){
  if(a<4096||a>=0x800000000000UL||n<1||n>65536){
   var error=new IOException("Invalid flow memory range");
   error.Data["FlowReadAddress"]=$"0x{a:X}";error.Data["FlowReadLength"]=n;
   throw error;
  }
  var b=read(a,n);if(b.Length!=n)throw new IOException("Short flow memory read");
  var key=(a,n);if(observed.TryGetValue(key,out var old)&&!old.SequenceEqual(b))throw new IOException("Flow state changed during read");
  if(observed.Count>=40000)throw new IOException("Flow snapshot limit exceeded");observed[key]=b;return b;
 }
 public ulong U(ulong a)=>BitConverter.ToUInt64(R(a,8),0);
 public int I(ulong a)=>BitConverter.ToInt32(R(a,4),0);
 public float Float(ulong a)=>BitConverter.ToSingle(R(a,4),0);
 public FgoGuestMemory.ClassSpec Class(ulong a){if(!classes.TryGetValue(a,out var c)){c=describe(a);classes[a]=c;}return c;}
 public FgoGuestMemory.ClassSpec Object(ulong a,string expected=null){var c=Class(U(a));if(expected!=null&&c.Name!=expected)throw new IOException("Expected "+expected+", found "+c.Name);return c;}
 public int Field(FgoGuestMemory.ClassSpec c,string name){
  var key=(c.Address,name);if(offsets.TryGetValue(key,out var found))return found;
  for(int d=0;d<16;d++){var matches=c.Fields.Where(x=>x.Name==name).ToArray();if(matches.Length>1)throw new IOException("Ambiguous flow field "+name);if(matches.Length==1){var f=matches[0];if(f.Offset<0||f.Offset>65536)throw new IOException("Invalid flow field");offsets[key]=f.Offset;return f.Offset;}if(c.Parent==0)break;c=Class(c.Parent);}
  throw new IOException("Missing flow field "+name);
 }
 public ulong At(ulong a,string field)=>a+(ulong)Field(Object(a),field);
 public ulong P(ulong a,string field)=>U(At(a,field));
 public int N(ulong a,string field)=>I(At(a,field));
 public bool Flag(ulong a,string field){byte b=R(At(a,field),1)[0];if(b>1)throw new IOException("Invalid boolean "+field);return b!=0;}
 public string String(ulong a){
  if(a==0)return null;Object(a,"String");int n=I(a+16);if(n<0||n>10000)throw new IOException("Flow string limit");return n==0?"":System.Text.Encoding.Unicode.GetString(R(a+20,n*2));
 }
 public void Live(ulong a){ulong n=P(a,"m_CachedPtr");if(n<0x700000000000UL||n>=0x800000000000UL)throw new IOException("Destroyed/invalid Unity object");}
 public ulong[] List(ulong a,int limit=8192){
  Object(a,"List`1");int n=N(a,"_size");ulong arr=P(a,"_items");if(n<0||n>limit)throw new IOException("Flow list limit");return Vector(arr,n,limit);
 }
 public ulong[] Vector(ulong a,int limit=8192){
  ulong length=U(a+24);if(length>(ulong)limit)throw new IOException("Flow array limit");
  return Vector(a,(int)length,limit);
 }
 public ulong[] Vector(ulong a,int n,int limit=8192){
  var c=Object(a);if(c.Name==null||!c.Name.EndsWith("[]")||c.InstanceSize!=32)throw new IOException("Expected flow reference array");
  ulong length=U(a+24);if(length>(ulong)Math.Max(16,limit*2)||n<0||n>limit||(ulong)n>length)throw new IOException("Flow array limit");
  var result=new ulong[n];for(int i=0;i<n;i++)result[i]=U(a+32+(ulong)i*8);return result;
 }
 public ulong Master(string name,string expectedType){
  ulong manager=Singleton(dataClass),array=P(manager,"datalist");var arrayType=Object(array,"DataMasterBase[]");
  var baseType=Class(U(arrayType.Address+64));if(baseType.Name!="DataMasterBase")throw new IOException("Foreign master-data array");
  int nameOffset=Field(baseType,"<MasterName>k__BackingField");ulong count=U(array+24);if(count<1||count>1024)throw new IOException("Master table limit");
  var found=new List<ulong>();
  foreach(ulong a in Vector(array,(int)count,1024)){if(a==0)continue;if(String(U(a+(ulong)nameOffset))==name){Object(a,expectedType);found.Add(a);}}
  if(found.Count!=1)throw new IOException("Missing/ambiguous current master: "+name);return found[0];
 }
 public ulong[] Entities(ulong master,int limit=65536){
  ulong collection=P(master,"list");var type=Object(collection);
  // Build 505 stores the master rows directly in List<TEntity>. Older builds
  // wrap that list in ObservableCollection<TEntity>; both retain live bounds.
  if(type.Name=="List`1"&&type.Namespace=="System.Collections.Generic")return List(collection,limit);
  if(type.Name!="ObservableCollection`1"||type.Namespace!="System.Collections.ObjectModel")throw new IOException("Unsupported master collection: "+type.Namespace+"."+type.Name);
  ulong items=P(collection,"items");var list=Object(items,"List`1");
  if(list.Namespace!="System.Collections.Generic")throw new IOException("Foreign master list namespace");
  return List(items,limit);
 }
 public Inventory ReadInventory(){
  observed.Clear();classes.Clear();offsets.Clear();
  ulong scene=Singleton(sceneClass);if(Flag(scene,"isBusySceneChange")||P(scene,"targetRoot")==0)throw new IOException("Game data is not ready");
  var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Expected one current user game");
  ulong game=games[0];Object(game,"UserGameEntity");ulong owner=P(game,"userId");if(owner==0)throw new IOException("Missing current inventory owner");
  var result=new Inventory{ItemName="ストーム・ポッド",ManaPrisms=N(game,"mana"),ItemMaster=Master("mstItem","ItemMaster"),UserItemMaster=Master("userItem","UserItemMaster")};
  foreach(ulong a in Entities(result.ItemMaster,8192)){
   Object(a,"ItemEntity");if(String(P(a,"name"))!=result.ItemName)continue;
   if(result.ItemEntity!=0)throw new IOException("Storm pod item definition is ambiguous");result.ItemEntity=a;result.ItemId=N(a,"id");
  }
  if(result.ItemId<=0||result.ItemEntity==0)throw new IOException("Storm pod item definition is unavailable");
  foreach(ulong a in Entities(result.UserItemMaster,8192)){
   Object(a,"UserItemEntity");if(P(a,"userId")!=owner)throw new IOException("Foreign inventory row");
   if(N(a,"itemId")!=result.ItemId)continue;
   if(result.UserItemEntity!=0)throw new IOException("Storm pod inventory row is ambiguous");result.UserItemEntity=a;result.StormPods=N(a,"num");
  }
  // A missing row is zero only after the complete current owner's list was checked.
  if(result.StormPods<0||result.StormPods>9999||result.ManaPrisms<0)throw new IOException("Invalid inventory count");
  VerifySnapshot();return result;
 }
 public sealed class SilverApInventory {
  public ulong Owner;public int Silver,Gold,Bronze,BlueBronze,Stone,MaxAp,CarryAp;public ulong RecoverAt;
 }
 public SilverApInventory ReadSilverApInventory(){
  observed.Clear();classes.Clear();offsets.Clear();
  var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Ambiguous AP inventory owner");
  ulong game=games[0];Object(game,"UserGameEntity");
  var value=new SilverApInventory{Owner=P(game,"userId"),Stone=N(game,"stone"),MaxAp=N(game,"actMax"),CarryAp=N(game,"carryOverActPoint"),RecoverAt=P(game,"actRecoverAt")};
  if(value.Owner==0||value.Stone<0||value.MaxAp<=0)throw new IOException("Invalid AP inventory");
  var silver=Entities(Master("mstItem","ItemMaster"),8192).Where(a=>{Object(a,"ItemEntity");return N(a,"id")==101;}).ToArray();
  if(silver.Length!=1||String(P(silver[0],"name"))!="白銀の果実")throw new IOException("Silver apple item identity changed");
  var found=new HashSet<int>();
  foreach(ulong a in Entities(Master("userItem","UserItemMaster"),8192)){
   Object(a,"UserItemEntity");if(P(a,"userId")!=value.Owner)throw new IOException("Foreign AP inventory owner");
   int id=N(a,"itemId");if(id!=100&&id!=101&&id!=102&&id!=104)continue;
   int n=N(a,"num");if(n<0||!found.Add(id))throw new IOException("Invalid or duplicate AP inventory count");
   if(id==100)value.Gold=n;else if(id==101)value.Silver=n;else if(id==102)value.Bronze=n;else value.BlueBronze=n;
  }
  VerifySnapshot();return value;
 }
 public sealed class SilverApConfirmation {
  public ulong Root,Dialog,ItemEntity;public int ItemId,UseCount,MaxCount,CurrentAp,MaxAp;public string ItemName,Message;public Widget Button;
  public string DialogKind;public ulong Owner,Callback,RecoveryRow,RecoveryDialog;public int QuestCost,RecoveredAp,AfterAp;
 }
 public SilverApConfirmation ReadSilverApConfirmation(ulong commonUiClass){
  return ReadAppleApConfirmation(commonUiClass,101);
 }
 public SilverApConfirmation ReadAppleApConfirmation(ulong commonUiClass,int expectedItemId){
  string expectedName=expectedItemId==101?"白銀の果実":expectedItemId==100?"黄金の果実":throw new IOException("Unsupported AP recovery item");
  observed.Clear();classes.Clear();offsets.Clear();
  ulong scene=Singleton(sceneClass);if(Flag(scene,"isBusySceneChange"))throw new IOException("AP recovery scene is changing");
  ulong root=P(scene,"targetRoot");string kind=Object(root).Name;
  if(kind!="TerminalSceneComponent"&&kind!="PartyOrganizationRootComponent"&&kind!="FollowerRootComponent")throw new IOException("AP recovery requires a quest preparation scene");
  // Build 502 gold recovery uses CommonConfirmDialog, while silver uses the
  // quantity dialog. Bind the gold callback to its live recovery row.
  if(expectedItemId==100)return ReadGoldApConfirmation(root,Singleton(commonUiClass));
  ulong dialog=P(Singleton(commonUiClass),"apRecoverConfirmDlgComp");if(dialog==0){VerifySnapshot();return null;}
  Object(dialog,"ApRecoverConfirmDlgComponent");Live(dialog);if(N(dialog,"baseState")!=2){VerifySnapshot();return null;}
  var value=new SilverApConfirmation{Root=root,Dialog=dialog,ItemId=N(dialog,"recoverItemId"),UseCount=N(dialog,"useCount"),MaxCount=N(dialog,"maxCount"),CurrentAp=N(dialog,"userCurrentAp"),MaxAp=N(dialog,"userMaxAp"),ItemEntity=P(dialog,"recovItemEnt")};
  Object(value.ItemEntity,"ItemEntity");if(N(value.ItemEntity,"id")!=expectedItemId||String(P(value.ItemEntity,"name"))!=expectedName||value.ItemId!=expectedItemId)throw new IOException("AP recovery item is not the requested apple");
  ulong name=P(dialog,"itemNameLb"),message=P(dialog,"confirmMessageLb"),button=P(dialog,"decideButtonLb");
  Object(name,"UILabel");Object(message,"UILabel");Object(button,"UILabel");
  value.ItemName=String(P(name,"mText"));value.Message=String(P(message,"mText"));value.Button=ReadWidget(button,P(button,"panel"));
  if(value.Button==null||!value.Button.CenterVisible||P(name,"panel")!=value.Button.Panel||P(message,"panel")!=value.Button.Panel)throw new IOException("AP recovery confirmation is not visible");
  VerifySnapshot();return value;
 }
 SilverApConfirmation ReadGoldApConfirmation(ulong root,ulong common){
  ulong dialog=P(common,"commonConfirmDialog");if(dialog==0){VerifySnapshot();return null;}
  Object(dialog,"CommonConfirmDialog");Live(dialog);
  if(N(dialog,"baseState")!=2||!Flag(dialog,"isButtonEnable")){VerifySnapshot();return null;}
  ulong callback=P(dialog,"clickFunc");Object(callback,"ClickDelegate");
  if(P(callback,"delegates")!=0)throw new IOException("Gold AP confirmation callback is multicast");
  ulong row=P(callback,"m_target");Object(row,"RecoverItemComponent");Live(row);
  ulong recovery=P(row,"dialog");Object(recovery,"RecoverDlgComponent");Live(recovery);
  if(N(recovery,"baseState")!=2||Flag(recovery,"isClosed")||List(P(recovery,"recoverItemList"),16).Count(a=>a==row)!=1)throw new IOException("Gold AP confirmation has a foreign recovery row");
  if(N(row,"targetId")!=2||N(row,"currentType")!=3||N(row,"recvTarget")!=1||!Flag(row,"isEnableSelect")||!Flag(row,"isAp")||Flag(row,"isAddAp"))throw new IOException("Gold AP recovery mode changed");
  var games=Entities(Master("userGame","UserGameMaster"),2);
  ulong game=P(row,"userEntity");Object(game,"UserGameEntity");
  if(games.Length!=1||games[0]!=game)throw new IOException("Gold AP confirmation has a foreign inventory owner");
  var items=Entities(Master("mstItem","ItemMaster"),8192).Where(a=>{Object(a,"ItemEntity");return N(a,"id")==100;}).ToArray();
  if(items.Length!=1||String(P(items[0],"name"))!="黄金の果実")throw new IOException("Gold apple master identity changed");
  ulong rowName=P(row,"itemNameLb"),stock=P(row,"currentNumLb");Object(rowName,"UILabel");Object(stock,"UILabel");
  if(String(P(rowName,"mText"))!="黄金の果実"||P(rowName,"panel")!=P(stock,"panel")||!int.TryParse(String(P(stock,"mText")),out int count)||count<1)throw new IOException("Gold apple row identity or stock changed");
  var value=new SilverApConfirmation{Root=root,Dialog=dialog,ItemEntity=items[0],ItemId=100,ItemName="黄金の果実",UseCount=N(row,"spendNum"),MaxCount=count,CurrentAp=N(row,"usrCurrentAp"),MaxAp=N(row,"usrMaxAp"),DialogKind="common-gold",Owner=P(game,"userId"),Callback=callback,RecoveryRow=row,RecoveryDialog=recovery,QuestCost=N(row,"needAp"),RecoveredAp=N(row,"recvApNum"),AfterAp=N(row,"recvSum")};
  if(value.Owner==0||value.UseCount!=1||value.MaxAp<=0||value.MaxAp!=N(game,"actMax")||value.CurrentAp<0||value.QuestCost<=0||value.QuestCost!=N(recovery,"needAp")||N(row,"apRcvRate")!=100||value.RecoveredAp!=value.MaxAp||value.AfterAp!=(long)value.CurrentAp+value.RecoveredAp)throw new IOException("Gold AP recovery quantity or amount changed");
  ulong decide=P(dialog,"buttonDecideLabel"),cancel=P(dialog,"buttonCancelLabel");Object(decide,"UILabel");Object(cancel,"UILabel");
  ulong panel=P(decide,"panel");Object(panel,"UIPanel");Live(panel);
  value.Button=ReadWidget(decide,panel);var cancelButton=ReadWidget(cancel,panel);
  if(P(cancel,"panel")!=panel||value.Button==null||cancelButton==null||!value.Button.CenterVisible||!cancelButton.CenterVisible||value.Button.Text!="決定"||cancelButton.Text!="キャンセル")throw new IOException("Gold AP confirmation controls are unavailable");
  var messages=new List<string>();
  foreach(string field in new[]{"messageLabel","noTitleMessageLabel"}){
   ulong label=P(dialog,field);Object(label,"UILabel");
   if(P(label,"panel")!=panel)throw new IOException("Foreign gold AP confirmation message panel");
   var widget=ReadWidget(label,panel);if(widget!=null&&widget.CenterVisible&&!string.IsNullOrWhiteSpace(widget.Text))messages.Add(widget.Text);
  }
  if(messages.Count!=1)throw new IOException("Gold AP confirmation message is ambiguous");
  value.Message=messages[0];string plain=System.Text.RegularExpressions.Regex.Replace(value.Message,@"\[(?:[0-9a-fA-F]{6}|-)\]","").Replace("\r\n","\n");
  string expected=$"黄金の果実を1個消費して\nAPを100% (+{value.RecoveredAp}) 回復します\n実行しますか？\n\n現在のAP：{value.CurrentAp}/{value.MaxAp}\n回復後のAP：{value.AfterAp}/{value.MaxAp}";
  if(plain!=expected)throw new IOException("Gold AP confirmation text differs from its owned recovery values");
  VerifySnapshot();return value;
 }
 void VerifySnapshot(){foreach(var p in observed)if(!read(p.Key.Item1,p.Key.Item2).SequenceEqual(p.Value))throw new IOException("Flow changed before snapshot validation");}
 public ulong Singleton(ulong type){var c=Class(type);var parent=Class(c.Parent);if(parent.Name!="SingletonMonoBehaviour`1"||parent.StaticFields==0)throw new IOException("Unexpected singleton owner");ulong a=U(parent.StaticFields+(ulong)Field(parent,"instance"));Object(a,c.Name);Live(a);return a;}
 float[] Floats(ulong a,int count){var b=R(a,count*4);var v=new float[count];for(int i=0;i<count;i++){v[i]=BitConverter.ToSingle(b,i*4);if(!float.IsFinite(v[i]))throw new IOException("Non-finite UI geometry");}return v;}
 public Widget ReadWidget(ulong a,ulong panel){
  var c=Object(a);if(c.Name!="UILabel"&&c.Name!="UISprite"&&c.Name!="UITexture")return null;
  Live(a);if(P(a,"panel")!=panel)throw new IOException("Recycled UI widget");
  if(!Flag(a,"mIsVisibleByAlpha")||!Flag(a,"mIsVisibleByPanel")||!Flag(a,"mIsInFront")||Float(At(a,"finalAlpha"))<0.98f)return null;
  string text=c.Name=="UILabel"?String(P(a,"mText")):c.Name=="UISprite"?String(P(a,"mSpriteName")):null;
  int width=N(a,"mWidth"),height=N(a,"mHeight"),pivot=N(a,"mPivot");
  var m=Floats(At(a,"mLocalToPanel"),16);var w=Floats(At(panel,"worldToLocal"),16);
  // The current Battle scene uses scale 96 with active constrained UIRoots
  // still set to 576 logical pixels vertically (checked in Read).
  bool battleScale=Math.Abs(w[0]-96)<0.05;
  if(battleScale&&!supportedBattleLayout)throw new IOException("Unsupported UI camera");
  bool summonScale=friendSummonLayoutEnabled&&Math.Abs(w[0]-360)<0.05;
  var bounds=summonScale?ProjectFriendSummon(m,w,width,height,pivot):Project(m,w,width,height,pivot,battleScale);
  var widget=new Widget{Address=a,Panel=panel,Type=c.Name,Text=text,PanelDepth=N(panel,"mDepth"),Depth=N(a,"mDepth"),Width=width,Height=height,X=bounds[0],Y=bounds[1],Left=bounds[2],Top=bounds[3],Right=bounds[4],Bottom=bounds[5]};
  widget.VisibleLeft=widget.Left;widget.VisibleTop=widget.Top;widget.VisibleRight=widget.Right;widget.VisibleBottom=widget.Bottom;widget.VisibleBoundsKnown=true;
  if(c.Name=="UITexture"||(c.Name=="UISprite"&&text=="btn_close01")){
   widget.PanelOwner=P(panel,"mParent");if(widget.PanelOwner!=0)Live(widget.PanelOwner);
  }
  widget.FullyVisible=widget.Left>=0&&widget.Right<=1280&&widget.Top>=0&&widget.Bottom<=720;
  widget.CenterVisible=widget.X>=12&&widget.X<=1268&&widget.Y>=12&&widget.Y<=708;
  int clipping=N(panel,"mClipping");
  if(clipping!=0){
   // Keep the full rectangle as a conservative blocker for an unknown mask.
   // It can never authorize a control tap without verified input geometry.
   if(clipping!=1&&clipping!=2&&clipping!=3){widget.GeometrySupportsInput=false;widget.VisibleBoundsKnown=false;return widget;}
   var clip=Floats(At(panel,"mClipRange"),4);var off=Floats(At(panel,"mClipOffset"),2);
   double scale=summonScale?1:1.25;
   double left=640+(clip[0]+off[0]-clip[2]/2-w[12])*scale,top=360-(clip[1]+off[1]+clip[3]/2-w[13])*scale;
   widget.VisibleLeft=Math.Max(widget.Left,left);widget.VisibleRight=Math.Min(widget.Right,left+clip[2]*scale);
   widget.VisibleTop=Math.Max(widget.Top,top);widget.VisibleBottom=Math.Min(widget.Bottom,top+clip[3]*scale);
   widget.FullyVisible &= widget.Left>=left+1&&widget.Right<=left+clip[2]*scale-1&&widget.Top>=top+1&&widget.Bottom<=top+clip[3]*scale-1;
   widget.CenterVisible &= widget.X>=left+12&&widget.X<=left+clip[2]*scale-12&&widget.Y>=top+12&&widget.Y<=top+clip[3]*scale-12;
  }
  return widget;
 }
 // Verified 1280x720 NGUI orthographic camera (576 logical units high).
 // Rotated, sheared, or differently scaled camera layouts are rejected.
 public static double[] Project(float[] m,float[] w,int width,int height,int pivot,bool battleScale=false){
  if(m.Length!=16||w.Length!=16||m.Concat(w).Any(x=>!float.IsFinite(x))||width<1||height<1||width>8192||height>8192||pivot<0||pivot>8)throw new IOException("Invalid widget geometry");
  for(int i=0;i<16;i++){
   if(i!=12&&i!=13&&i!=14){float expected=i==15?1:(i==0||i==5||i==10)?(battleScale?96:288):0;if(Math.Abs(w[i]-expected)>0.05)throw new IOException("Unsupported UI camera");}
   if(i!=0&&i!=5&&i!=10&&i!=12&&i!=13&&i!=14&&Math.Abs(m[i]-(i==15?1:0))>0.02)throw new IOException("Unsupported UI rotation/shear");
  }
  if(m[0]<=0||m[5]<=0||m[0]>10||m[5]>10)throw new IOException("Invalid widget scale");
  double px=(pivot%3)*0.5,py=1-(pivot/3)*0.5;
  double cx=m[12]+(0.5-px)*width*m[0],cy=m[13]+(0.5-py)*height*m[5];
  double x=640+(cx-w[12])*1.25,y=360-(cy-w[13])*1.25,hw=width*m[0]*0.625,hh=height*m[5]*0.625;
  return new[]{x,y,x-hw,y-hh,x+hw,y+hh};
 }
 public Snapshot ReadScene(){
  observed.Clear();classes.Clear();offsets.Clear();var result=ReadSceneOwned();VerifySnapshot();return result;
 }
 Snapshot ReadSceneOwned(){
  var result=new Snapshot();
  result.SceneManager=Singleton(sceneClass);result.SceneChanging=Flag(result.SceneManager,"isBusySceneChange");
  result.SceneRoot=P(result.SceneManager,"targetRoot");
  if(result.SceneRoot!=0){
   var rootType=Object(result.SceneRoot);Live(result.SceneRoot);result.Scene=rootType.Name;
   ulong maker=P(result.SceneRoot,"myFSM");
   if(maker!=0){Object(maker,"PlayMakerFSM");Live(maker);ulong fsm=P(maker,"fsm");Object(fsm,"Fsm");if(P(fsm,"owner")!=maker)throw new IOException("Foreign scene FSM");result.SceneState=String(P(fsm,"activeStateName"));}
  }
  return result;
 }
 public Snapshot Read(){
  observed.Clear();classes.Clear();offsets.Clear();supportedBattleLayout=false;var result=ReadSceneOwned();
  if(friendSummonLayoutEnabled&&result.Scene=="SummonRootComponent")ValidateFriendSummonCamera();
  if(result.Scene=="BattleRootComponent"&&uiRootClass!=0){
   var rc=Class(uiRootClass);if(rc.Name!="UIRoot")throw new IOException("Foreign UI root class");
   var roots=List(U(rc.StaticFields+(ulong)Field(rc,"list")),64);int constrained=0;
   foreach(ulong a in roots){Object(a,"UIRoot");Live(a);if(N(a,"scalingStyle")!=2)continue;if(N(a,"manualHeight")!=576||N(a,"minimumHeight")!=576||N(a,"maximumHeight")!=576)throw new IOException("Unsupported battle UI root height");constrained++;}
   supportedBattleLayout=constrained>0;
  }
  var pc=Class(panelClass);if(pc.Name!="UIPanel"||pc.StaticFields==0)throw new IOException("Missing live UIPanel list");
  var panels=List(U(pc.StaticFields+(ulong)Field(pc,"list")),256);
  foreach(ulong panel in panels){
   Object(panel,"UIPanel");Live(panel);float alpha=Float(At(panel,"mAlpha"));if(!float.IsFinite(alpha)||alpha<0||alpha>1)throw new IOException("Invalid panel alpha");if(alpha<0.98)continue;
   foreach(ulong a in List(P(panel,"widgets"))){
    // Decorations may animate continuously. A changing widget is omitted from
    // this snapshot, while scene ownership and panel membership remain pinned.
    var structural=observed;observed=new();
    try {
     var widget=ReadWidget(a,panel);
     if(widget!=null&&observed.All(p=>read(p.Key.Item1,p.Key.Item2).SequenceEqual(p.Value)))result.Widgets.Add(widget);
    }catch(IOException e) when(e.Message=="Unsupported UI rotation/shear"||e.Message=="Unsupported UI camera"||e.Message=="Invalid widget scale"||e.Message=="Flow state changed during read"||e.Message=="Pointer outside supported user address space"){}
    finally{observed=structural;}
   }
  }
  VerifySnapshot();
  return result;
 }
}
