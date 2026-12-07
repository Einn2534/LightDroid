using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
public sealed partial class FgoFlowReader {
 public sealed class EventPartyRoute {
  public ulong Root,Setup,Restriction,Menu,Manager,Indicator,Party,CommittedParty,DeckId,Owner;
  public int QuestId,Phase,PartyNumber,CommittedPartyNumber,Cost,MaxCost;public bool Restricted,Ready;
  public List<IoriPartyMember> Members=new();
 }
 public sealed class EventPartyRouteArrow {public EventPartyRoute Party;public int Direction;public ulong Control,ClickEvent,Transform,ChildTransform,Sprite;public Widget Button;}
 List<(ulong Native,ulong Managed,string Type)> PartyNativeComponents505(ulong go){
  Object(go,"GameObject");Live(go);ulong native=P(go,"m_CachedPtr"),handle=U(native+24);if(handle==0||U(handle)!=go)throw new IOException("Foreign native party GameObject wrapper");
  ulong table=U(native+32),count=U(native+48);if(table==0||count<1||count>8)throw new IOException("Unsupported native party component table");var result=new List<(ulong,ulong,string)>();
  for(ulong i=0;i<count;i++){ulong component=U(table+i*16+8);if(component==0||U(component+32)!=native)throw new IOException("Foreign native party component");ulong h=U(component+24),managed=h==0?0:U(h);string type=null;if(managed!=0){type=Object(managed).Name;if(P(managed,"m_CachedPtr")!=component)throw new IOException("Recycled native party component wrapper");}result.Add((component,managed,type));}
  if(result.Count(x=>x.Item3=="Transform")!=1)throw new IOException("Native party transform is ambiguous");return result;
 }
 public static double[] ProjectPartyRouteArrow505(float[] matrix,float[] camera,float[] localPosition,int direction){
  if(direction!=1&&direction!=-1||matrix.Length!=16||localPosition.Length!=3||localPosition.Any(x=>!float.IsFinite(x))||Math.Abs(localPosition[0])>64||Math.Abs(localPosition[1])>0.001||Math.Abs(localPosition[2])>0.001||Math.Abs(matrix[0]-direction)>0.001||Math.Abs(matrix[5]-direction)>0.001)throw new IOException("Unsupported party arrow transform");
  var m=(float[])matrix.Clone();m[12]-=localPosition[0];m[13]-=localPosition[1];m[0]=m[5]=1;
  if(Math.Abs(m[12]-direction*490)>0.5||Math.Abs(m[13])>0.5)throw new IOException("Party arrow collider projection is changing");
  m[12]=direction*490;m[13]=0;
  return Project(m,camera,32,54,4);
 }
 internal static bool SupportedPartyArrowComponents(string[] types){
  var ordered=types.OrderBy(x=>x,StringComparer.Ordinal);
  return ordered.SequenceEqual(new string[]{null,"Transform","UICommonButton"})||
   ordered.SequenceEqual(new[]{"BoxCollider","Transform","TweenColor","UICommonButton"});
 }
 public EventPartyRouteArrow ReadEventPartyRouteArrow505(int questId,int phase,int direction){
  if(direction!=1&&direction!=-1)throw new IOException("Invalid party switch direction");
  var party=ReadEventPartyRoute505(questId,phase);
  if(party.PartyNumber+direction<1||party.PartyNumber+direction>15||!Flag(party.Indicator,"isScrollEnabled"))throw new IOException("Party switch is unavailable");
  ulong go=P(party.Indicator,direction==1?"rightObject":"leftObject");var components=PartyNativeComponents505(go);
  // Pressing the arrow can materialize the collider wrapper and the color tween.
  if(!SupportedPartyArrowComponents(components.Select(x=>x.Type).ToArray()))throw new IOException("Unsupported native party arrow components");
  ulong control=components.Single(x=>x.Type=="UICommonButton").Managed;Live(control);var events=List(P(control,"onClick"),8);if(events.Length!=1||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)throw new IOException("Owned party arrow is not ready");
  ValidateOwnedNoArgumentCallback(events[0],party.Indicator,direction==1?"OnClickRight":"OnClickLeft");
  ulong targets=P(control,"tweenTargets");Object(targets,"GameObject[]");if(!Vector(targets,checked((int)U(targets+24)),8).SequenceEqual(new[]{go}))throw new IOException("Foreign party arrow tween target");
  ulong colliderAddress=components.Single(x=>x.Managed==0||x.Type=="BoxCollider").Native;
  var collider=Floats(colliderAddress+96,6);if(!collider.SequenceEqual(new float[]{0,0,0,32,54,0}))throw new IOException("Unsupported native party arrow collider");
  ulong transform=components.Single(x=>x.Type=="Transform").Native;var rotation=Floats(transform+56,4);var scale=Floats(transform+84,3);
  if(!rotation.SequenceEqual(new float[]{0,0,0,1})||!scale.SequenceEqual(new float[]{1,1,1})||!Floats(transform+72,3).SequenceEqual(new float[]{direction*490,0,0})||U(transform+112)!=1)throw new IOException("Unsupported native party arrow hierarchy");
  ulong children=U(transform+96),child=U(children),childNativeGo=U(child+32),childHandle=U(childNativeGo+24),childGo=U(childHandle);var childComponents=PartyNativeComponents505(childGo);
  var sprites=childComponents.Where(x=>x.Type=="UISprite").ToArray();if(childComponents.Single(x=>x.Type=="Transform").Native!=child||sprites.Length!=1||childComponents.Count!=4||!childComponents.Select(x=>x.Type).OrderBy(x=>x).SequenceEqual(new[]{"Transform","UISprite","TweenPosition","ScrollArrowComponent"}.OrderBy(x=>x)))throw new IOException("Foreign party arrow sprite hierarchy");
  ulong sprite=sprites[0].Managed;Object(sprite,"UISprite");Live(sprite);ulong panel=P(sprite,"panel");Object(panel,"UIPanel");Live(panel);
  if(P(sprite,"mGo")!=childGo||String(P(sprite,"mSpriteName"))!="img_arrow_01"||N(sprite,"mWidth")!=32||N(sprite,"mHeight")!=54||N(sprite,"mPivot")!=4||!Flag(sprite,"mIsVisibleByAlpha")||!Flag(sprite,"mIsInFront")||Float(At(sprite,"finalAlpha"))<0.98||N(panel,"mClipping")!=0)throw new IOException("Unsupported visible party arrow");
  ulong matrixAddress=At(sprite,"mLocalToPanel");var matrix=Floats(matrixAddress,16);var camera=Floats(At(panel,"worldToLocal"),16);var localPosition=Floats(child+72,3);
  // The visual arrow moves continuously inside a fixed native button collider.
  // Validate its sampled projection separately; retain all structural, collider,
  // parent-transform and callback observations in the final snapshot guard.
  observed.Remove((matrixAddress,64));observed.Remove((child+72,12));VerifySnapshot();
  var bounds=ProjectPartyRouteArrow505(matrix,camera,localPosition,direction);
  var button=new Widget{Address=sprite,Panel=panel,Type="UISprite",Text="img_arrow_01",PanelDepth=N(panel,"mDepth"),Depth=N(sprite,"mDepth"),Width=32,Height=54,X=bounds[0],Y=bounds[1],Left=bounds[2],Top=bounds[3],Right=bounds[4],Bottom=bounds[5],GeometrySupportsInput=true};
  button.FullyVisible=button.Left>=0&&button.Right<=1280&&button.Top>=0&&button.Bottom<=720;button.CenterVisible=button.X>=12&&button.X<=1268&&button.Y>=12&&button.Y<=708;if(!button.FullyVisible||!button.CenterVisible)throw new IOException("Party arrow collider is outside the viewport");
  VerifySnapshot();return new EventPartyRouteArrow{Party=party,Direction=direction,Control=control,ClickEvent=events[0],Transform=transform,ChildTransform=child,Sprite=sprite,Button=button};
 }
 public EventPartyRoute ReadEventPartyRoute505(int questId,int phase)=>ReadEventPartyRoute505(questId,phase,false);
 public EventPartyRoute ReadFixedFarmPreparedParty506()=>ReadEventPartyRoute505(94164108,1,true);
 EventPartyRoute ReadEventPartyRoute505(int questId,int phase,bool allowPreparedCopy){
  var setup=ReadEventSetup();var scene=ReadSceneOwned();
  if(setup.QuestId!=questId||setup.Phase!=phase||scene.SceneRoot!=setup.Root||scene.SceneChanging||scene.Scene!="PartyOrganizationRootComponent"||scene.SceneState!="WaitQuest")throw new IOException("Routed party is not the prepared quest");
  ulong modelSetup=P(setup.Root,"setupInfo");Object(modelSetup,"EventUpValSetupInfo");
  ulong root=setup.Root,restriction=P(root,"questRestrictionInfo"),menu=P(root,"partyListMenu"),party=P(root,"partyItem");
  Object(restriction,"QuestRestrictionInfo");Object(menu,"PartyListMenu");Object(party,"PartyListViewItem");Live(menu);
  if(N(root,"menuKind")!=0||N(menu,"menuKind")!=0||N(party,"menuKind")!=0||N(menu,"state")!=2||N(restriction,"questId")!=questId||N(restriction,"questPhase")!=phase)throw new IOException("Unsupported routed party or event-only deck");
  foreach(ulong a in new[]{menu,party})if(P(a,"setupInfo")!=modelSetup||P(a,"questRestrictionInfo")!=restriction)throw new IOException("Foreign routed party model");
  bool restricted=false;foreach(var f in Object(restriction).Fields.Where(f=>f.Name.StartsWith("is")))if(Flag(restriction,f.Name)){if(f.Name!="isFixedMyServantPosition")throw new IOException("Unsupported active routed formation restriction: "+f.Name);restricted=true;}
  if(N(restriction,"eventDeckNum")!=0||N(restriction,"servantNumMax")!=0)throw new IOException("Unsupported routed formation limits");
  bool restrictionReady=true;if(restricted){var required=ReadEventMapIoriParty(questId,phase,80639);if(required==null)throw new IOException("Unverified starting restriction");restrictionReady=required.Ready;}
  ulong manager=P(menu,"partyListViewManager");Object(manager,"PartyListViewManager");Live(manager);
  ulong arr=P(root,"baseDeckItemList");Object(arr,"PartyListViewItem[]");var decks=Vector(arr,checked((int)U(arr+24)),32);var items=List(P(manager,"itemList"),32);
  int committed=N(root,"selectPartyNum");ulong committedParty=party;
  if(decks.Length!=15||!decks.SequenceEqual(items)||committed<0||committed>=decks.Length||decks.Distinct().Count()!=decks.Length)throw new IOException("Routed party numbering is ambiguous");
  ulong indicator=P(manager,"indicator");Object(indicator,"PartyListViewIndicator");Live(indicator);
  int selected=N(indicator,"pageIndex");party=P(manager,"centerItem");Object(party,"PartyListViewItem");
  if(P(indicator,"manager")!=manager||N(indicator,"pageMax")!=15||selected<0||selected>=15||decks[selected]!=party||P(indicator,"setupInfo")!=modelSetup||P(indicator,"questRestrictionInfo")!=restriction||P(party,"setupInfo")!=modelSetup||P(party,"questRestrictionInfo")!=restriction||N(party,"menuKind")!=0)throw new IOException("Foreign routed party indicator");
  bool preparedCopy=decks[committed]!=committedParty;
  if(preparedCopy&&(!allowPreparedCopy||selected!=committed||decks.Contains(committedParty)||
     P(committedParty,"id")!=P(party,"id")||P(committedParty,"userEquipId")!=P(party,"userEquipId")||
     N(committedParty,"cost")!=N(party,"cost")||N(committedParty,"maxCost")!=N(party,"maxCost")))
   throw new IOException("Routed party numbering is ambiguous");
  ulong index=P(indicator,"indexSprite");Object(index,"UISprite");var label=ReadWidget(index,P(index,"panel"));
  if(label==null||!label.CenterVisible||label.Text!="party_txt_"+(selected+1))throw new IOException("Routed party number differs from native display");
  var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Routed party owner is ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId");
  var result=new EventPartyRoute{Root=root,Setup=setup.Setup,Restriction=restriction,Menu=menu,Manager=manager,Indicator=indicator,Party=party,CommittedParty=committedParty,DeckId=P(party,"id"),Owner=owner,QuestId=questId,Phase=phase,PartyNumber=selected+1,CommittedPartyNumber=committed+1,Restricted=restricted,Cost=N(party,"cost"),MaxCost=N(party,"maxCost")};
  if(owner==0||result.DeckId==0||result.Cost<0||result.MaxCost<1||result.MaxCost>500)throw new IOException("Invalid routed party owner or cost");
  var owned=Entities(Master("userSvt","UserServantMaster"),20000).ToHashSet();ulong members=P(party,"memberList");Object(members,"PartyOrganizationListViewItem[]");var rows=Vector(members,checked((int)U(members+24)),6);if(rows.Length!=6)throw new IOException("Unsupported routed party size");
  ulong[] preparedRows=null;
  if(preparedCopy){
   ulong array=P(committedParty,"memberList");Object(array,"PartyOrganizationListViewItem[]");
   preparedRows=Vector(array,checked((int)U(array+24)),6);
   if(preparedRows.Length!=rows.Length)throw new IOException("The prepared copy has a different party size");
  }
  for(int i=0;i<6;i++){
   ulong row=rows[i];Object(row,"PartyOrganizationListViewItem");if(P(row,"setupInfo")!=modelSetup||P(row,"questRestrictionInfo")!=restriction)throw new IOException("Foreign routed party member");
   ulong entity=P(row,"userServantEntity");bool follower=Flag(row,"isFollower");var m=new IoriPartyMember{Row=row,Entity=entity,Position=i,Follower=follower};
   if(preparedCopy){
    ulong copy=preparedRows[i];Object(copy,"PartyOrganizationListViewItem");
    if(P(copy,"setupInfo")!=modelSetup||P(copy,"questRestrictionInfo")!=restriction||
       P(copy,"userServantEntity")!=entity||Flag(copy,"isFollower")!=follower||P(copy,"followerInfo")!=P(row,"followerInfo"))
     throw new IOException("The prepared copy differs from the displayed party");
   }
   if(entity!=0){if(follower||!owned.Contains(entity)||IoriPartyProtectedLong(entity,"userId")!=owner)throw new IOException("Routed member is not owned");m.UserServantId=IoriPartyProtectedLong(entity,"id");m.ServantId=IoriPartyProtectedServantId(entity);}else if(!follower&&P(row,"followerInfo")!=0)throw new IOException("Foreign routed follower");
   result.Members.Add(m);
  }
  result.Ready=restrictionReady&&result.Cost<=result.MaxCost&&result.Members.Take(3).Any(m=>m.Entity!=0||m.Follower);
  ulong finalScene=Singleton(sceneClass);
  if(P(finalScene,"targetRoot")!=root||Flag(finalScene,"isBusySceneChange")||P(root,"battleSetupInfo")!=setup.Setup||P(root,"partyItem")!=committedParty||N(root,"selectPartyNum")!=committed||P(manager,"centerItem")!=party||N(indicator,"pageIndex")!=selected)throw new IOException("Routed party owner changed before validation");
  VerifySnapshot();return result;
 }
}


