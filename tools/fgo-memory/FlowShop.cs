using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

public sealed partial class FgoFlowReader {
 public sealed class Viewport {public ulong Manager,Panel;public double Left,Top,Right,Bottom;}
 public sealed class ShopCategory {public ulong Row;public string Code,Sprite;public int ShopType,State;}
 public sealed class ShopOffer {
  public ulong Row,Entity,View;public string Name;public int ItemId,ShopId,Price,SetNum,PayType,ShopType,PurchaseType,Limit,AlreadyBought,Index;
  public Widget Button;
 }
 public sealed class ShopSnapshot {
  public string Status="matched",Source="host-memory",Fsm;public ulong Root,Manager;
  public int State,InputState,SelectedIndex;public bool InputEnabled;
  public List<ShopCategory> Categories=new();public List<ShopOffer> Offers=new();public Viewport Viewport;
 }
 public sealed class ExchangeConfirmation {
  public string Status="matched",Source="host-memory",Name;
  public ulong Root,Menu,Entity;public int ShopId,ItemId,Count,UnitPrice,MaximumCount;
  public Widget ConfirmButton;
 }
 int[] Ints(ulong a,int limit=256){Object(a,"Int32[]");ulong n=U(a+24);if(n>(ulong)limit)throw new IOException("Integer array limit");var result=new int[n];for(int i=0;i<(int)n;i++)result[i]=I(a+32+(ulong)i*4);return result;}
 public Viewport ReadViewport(ulong manager){
  return ReadScrollViewport(manager,P(manager,"scrollView"));
 }
 public Viewport ReadScrollViewport(ulong manager,ulong scroll){
  Live(manager);Object(scroll,"UIScrollView");Live(scroll);
  ulong panel=P(scroll,"mPanel");Object(panel,"UIPanel");Live(panel);
  var w=Floats(At(panel,"worldToLocal"),16);var clip=Floats(At(panel,"mClipRange"),4);var off=Floats(At(panel,"mClipOffset"),2);
  Project(new float[]{1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1},w,1,1,4);
  double l=640+(clip[0]+off[0]-clip[2]/2-w[12])*1.25,t=360-(clip[1]+off[1]+clip[3]/2-w[13])*1.25;
  var v=new Viewport{Manager=manager,Panel=panel,Left=Math.Max(0,l),Top=Math.Max(0,t),Right=Math.Min(1280,l+clip[2]*1.25),Bottom=Math.Min(720,t+clip[3]*1.25)};
  if(v.Right-v.Left<100||v.Bottom-v.Top<100)throw new IOException("Invalid list viewport");return v;
 }
 public ShopSnapshot ReadShop(){
  observed.Clear();classes.Clear();offsets.Clear();ulong manager=Singleton(sceneClass);
  if(Flag(manager,"isBusySceneChange"))throw new IOException("Scene is changing");
  ulong root=P(manager,"targetRoot");Object(root,"ShopRootComponent");Live(root);
  ulong maker=P(root,"myFSM"),fsm=P(maker,"fsm");Object(maker,"PlayMakerFSM");Object(fsm,"Fsm");if(P(fsm,"owner")!=maker)throw new IOException("Foreign shop FSM");
  var result=new ShopSnapshot{Root=root,Fsm=String(P(fsm,"activeStateName")),State=N(root,"state"),InputState=N(root,"inputState"),SelectedIndex=N(root,"selectedItemIndex")};
  if(result.State==1){
   result.Manager=P(root,"topListViewManager");Object(result.Manager,"ShopTopListViewManager");Live(result.Manager);result.InputEnabled=Flag(result.Manager,"isInput");
   foreach(ulong row in List(P(result.Manager,"itemList"),256)){
    Object(row,"ShopTopListViewItem");ulong info=P(row,"info");Object(info,"ShopTopItemInfo");
    result.Categories.Add(new ShopCategory{Row=row,Code=String(P(info,"<TextCode>k__BackingField")),Sprite=String(P(info,"<ImageName>k__BackingField")),State=N(info,"<State>k__BackingField"),ShopType=N(info,"<ShopType>k__BackingField")});
   }
  }else if(result.State==2){
   result.Manager=P(root,"buyItemListViewManager");Object(result.Manager,"ShopBuyItemListViewManager");Live(result.Manager);result.InputEnabled=Flag(result.Manager,"isInput");
   foreach(ulong row in List(P(result.Manager,"itemList"),2048)){
    Object(row,"ShopBuyItemListViewItem");ulong item=P(row,"itemEntity");if(item==0)continue;Object(item,"ItemEntity");string name=String(P(item,"name"));if(name!="ストーム・ポッド")continue;
    ulong entity=P(row,"<Shop>k__BackingField");Object(entity,"ShopEntity");int id=N(item,"id");var targets=Ints(P(entity,"targetIds"));var prices=Ints(P(entity,"prices"));
    if(targets.Length!=1||targets[0]!=id||prices.Length!=1)throw new IOException("Unsupported storm pod offer payload");
    var offer=new ShopOffer{Row=row,Entity=entity,Name=name,ItemId=id,Index=N(row,"index"),ShopId=N(entity,"id"),Price=prices[0],SetNum=N(entity,"setNum"),PayType=N(entity,"payType"),ShopType=N(entity,"shopType"),PurchaseType=N(entity,"purchaseType"),Limit=N(entity,"limitNum"),AlreadyBought=N(row,"<TotalNum>k__BackingField"),View=P(row,"viewObject")};
    if(offer.PayType!=4||offer.ShopType!=2||offer.PurchaseType!=1||offer.SetNum!=1||offer.Price<=0||offer.Limit<offer.AlreadyBought)throw new IOException("Storm pod offer is not the verified mana-prism exchange");
    if(offer.View!=0){
     Object(offer.View,"ShopBuyItemListViewObject");Live(offer.View);
     if(P(offer.View,"manager")!=result.Manager||P(offer.View,"linkItem")!=row)throw new IOException("Recycled shop row");
     ulong draw=P(offer.View,"itemDraw");Object(draw,"ShopBuyItemListViewItemDraw");Live(draw);if(P(draw,"listViewObject")!=offer.View)throw new IOException("Foreign shop row draw");
     ulong button=P(draw,"baseSprite"),panel=P(button,"panel");if(panel!=0)offer.Button=ReadWidget(button,panel);
    }
    result.Offers.Add(offer);
   }
  }else throw new IOException("Unsupported shop state: "+result.State);
  result.Viewport=ReadViewport(result.Manager);VerifySnapshot();return result;
 }
 public ExchangeConfirmation ReadExchangeConfirmation(){
  observed.Clear();classes.Clear();offsets.Clear();ulong manager=Singleton(sceneClass);
  if(Flag(manager,"isBusySceneChange"))throw new IOException("Shop scene is changing");
  ulong root=P(manager,"targetRoot");Object(root,"ShopRootComponent");Live(root);
  if(N(root,"state")!=2||N(root,"inputState")!=2)throw new IOException("Not the mana-prism shop");
  ulong menu=P(root,"buyBulkItemConfirmMenu");Object(menu,"ShopBuyBulkItemConfirmMenu");Live(menu);
  if(N(menu,"baseState")!=2||N(menu,"state")!=2)throw new IOException("Exchange dialog is not awaiting input");
  ulong entity=P(menu,"shopEntity");Object(entity,"ShopEntity");var targetIds=Ints(P(entity,"targetIds"));var prices=Ints(P(entity,"prices"));
  if(N(entity,"payType")!=4||N(entity,"shopType")!=2||N(entity,"purchaseType")!=1||N(entity,"setNum")!=1||targetIds.Length!=1||prices.Length!=1||prices[0]<=0)throw new IOException("Unverified exchange currency or item payload");
  ulong list=P(root,"buyItemListViewManager");Object(list,"ShopBuyItemListViewManager");Live(list);
  var rows=List(P(list,"itemList"),2048).Where(a=>N(a,"index")==N(root,"selectedItemIndex")).ToArray();
  if(rows.Length!=1||P(rows[0],"<Shop>k__BackingField")!=entity)throw new IOException("Exchange dialog belongs to another row");
  ulong item=P(rows[0],"itemEntity");Object(item,"ItemEntity");string name=String(P(item,"name"));
  if(name!="ストーム・ポッド"||N(item,"id")!=targetIds[0])throw new IOException("Exchange target is not storm pods");
  ulong label=P(menu,"exchangeDestinationItemName");Object(label,"UILabel");Live(label);if(String(P(label,"mText"))!=name)throw new IOException("Rendered exchange target disagrees");
  ulong slider=P(menu,"itemSlider");Object(slider,"UISliderWithButton");Live(slider);
  int count=N(menu,"buyCount"),max=N(slider,"maxConfigurableStep");
  if(count<1||count>max||count!=N(slider,"nowStep")||N(menu,"itemCount")!=1)throw new IOException("Invalid exchange quantity");
  ulong button=P(menu,"decideButtonImg"),panel=P(button,"panel");if(panel==0)throw new IOException("Exchange button is hidden");
  var result=new ExchangeConfirmation{Root=root,Menu=menu,Entity=entity,ShopId=N(entity,"id"),ItemId=targetIds[0],Name=name,Count=count,UnitPrice=prices[0],MaximumCount=max,ConfirmButton=ReadWidget(button,panel)};
  if(result.ConfirmButton==null||!result.ConfirmButton.CenterVisible)throw new IOException("Exchange button is not actionable");
  VerifySnapshot();return result;
 }
}
