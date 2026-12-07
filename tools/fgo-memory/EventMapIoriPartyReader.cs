using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
public sealed partial class FgoFlowReader {
 public sealed class IoriPartyMember {public ulong Row,Entity,UserServantId;public int Position,ServantId;public bool Follower;}
 public sealed class IoriPartyRequirement {
  public ulong Root,Setup,Restriction,Rule,Party,Owner,DeckId;public int QuestId,Phase,EventId,Cost,MaxCost;public bool Ready;public List<IoriPartyMember> Members=new();
 }
 public sealed class IoriPartyWarning {public IoriPartyRequirement Party;public ulong Dialog,Callback,CloseEvent;public string Title,Message;public Widget Button;}
 public sealed class IoriAutoEntry {public IoriPartyRequirement Party;public ulong Menu,Control,ClickEvent;public Widget Button;}
 public sealed class IoriAutoConfirm {public IoriPartyRequirement Party;public ulong Menu,Dialog,Control,ClickEvent,CloseCallback,MenuCallback;public Widget Button;public string Title;}
 void IoriOwnedDelegate(ulong callback,string type,ulong target,string methodName,int arity){
  Object(callback,type);ulong method=P(callback,"method");var name=Encoding.ASCII.GetBytes(methodName+"\0");
  if(method==0||U(method)==0||P(callback,"m_target")!=target||P(callback,"method_code")!=target||P(callback,"delegates")!=0||U(method+32)!=Object(target).Address||R(method+82,1)[0]!=arity||!R(U(method+24),name.Length).SequenceEqual(name)||P(callback,"method_ptr")!=U(method)||P(callback,"invoke_impl")!=U(method))throw new IOException("Foreign Iori automatic formation continuation");
 }
 public IoriAutoConfirm ReadEventMapIoriAutoConfirm(int questId,int phase,int eventId){
  var party=ReadEventMapIoriParty(questId,phase,eventId);if(party==null)throw new IOException("Iori automatic formation has no owned restriction");
  if(ReadSceneOwned().SceneState!="WaitQuest")throw new IOException("Iori automatic formation confirmation is not ready");
  ulong dialog=P(party.Root,"autoOrganizationConfirmDialog");
  if(dialog==0){VerifySnapshot();return null;}Object(dialog,"PartyOrganizationAutoOrganizationConfirmDialog");Live(dialog);
  if(N(dialog,"baseState")==0){VerifySnapshot();return null;}
  if(N(dialog,"baseState")!=2||N(dialog,"state")!=2||N(dialog,"eventId")!=eventId||!Flag(dialog,"preQuest"))throw new IOException("Iori automatic formation dialog is not ready");
  ulong menu=P(party.Root,"partyListMenu");Object(menu,"PartyListMenu");Live(menu);
  ulong close=P(dialog,"closeFunc"),closure=P(close,"m_target");Object(closure,"<>c__DisplayClass137_0");
  if(P(closure,"dialog")!=dialog||Flag(closure,"autoDestroy")||P(closure,"<>4__this")!=menu)throw new IOException("Foreign Iori automatic formation closure");
  IoriOwnedDelegate(close,"CloseDelegate",closure,"<OpenAutoOrganizationConfirmDialog>b__0",1);
  ulong continuation=P(menu,"callbackFunc");IoriOwnedDelegate(continuation,"CallbackFunc",party.Root,"OnSelectPartyList",3);
  ulong control=P(dialog,"execButton");Object(control,"UICommonButton");Live(control);var events=List(P(control,"onClick"),16);
  if(events.Length!=1||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)throw new IOException("Iori automatic formation execute button is not ready");
  ValidateOwnedNoArgumentCallback(events[0],dialog,"OnClickExec");
  ulong label=P(dialog,"execLabel"),panel=P(label,"panel");var button=ReadWidget(label,panel);
  if(button==null||button.Text!="自動編成する"||!button.CenterVisible||!button.FullyVisible||!button.GeometrySupportsInput)throw new IOException("Iori automatic formation execute label is not ready");
  var expected=new Dictionary<string,string>{{"titleLabel","自動編成"},{"messageLabel","クラス相性を考慮した上でATKの高いサーヴァントを\n優先して自動編成を行います。"},{"detailRight","サーヴァント 概念礼装\n★5 ★4 ★3 ★2 ★1\n6騎\n主要な敵に有利に編成"}};
  foreach(var e in expected){var w=ReadWidget(P(dialog,e.Key),panel);if(w==null||!w.CenterVisible||w.Text!=e.Value)throw new IOException("Unsupported Iori automatic formation settings");}
  VerifySnapshot();return new IoriAutoConfirm{Party=party,Menu=menu,Dialog=dialog,Control=control,ClickEvent=events[0],CloseCallback=close,MenuCallback=continuation,Button=button,Title="自動編成"};
 }
 ulong IoriPartyProtectedLong(ulong entity,string name){
  Object(entity,"UserServantEntity");ulong a=At(entity,name);var c=Object(entity);var f=c.Fields.Single(x=>x.Name==name);var reference=c.Fields.Single(x=>x.Name=="id");
  if(f.Type==0||reference.Type==0||R(f.Type+10,1)[0]!=0x11||U(f.Type)!=U(reference.Type)||R(a+24,1)[0]!=1||U(a+16)!=0)throw new IOException("Unsupported owned servant long field");
  ulong value=U(a)^U(a+8);if(value==0||value>long.MaxValue)throw new IOException("Invalid owned servant identity");return value;
 }
 int IoriPartyProtectedServantId(ulong entity){
  Object(entity,"UserServantEntity");ulong a=At(entity,"svtId");var c=Object(entity);var f=c.Fields.Single(x=>x.Name=="svtId");var reference=c.Fields.Single(x=>x.Name=="limitCount");
  if(f.Type==0||reference.Type==0||R(f.Type+10,1)[0]!=0x11||U(f.Type)!=U(reference.Type)||R(a+12,1)[0]!=1||I(a+8)!=0)throw new IOException("Unsupported owned servant integer field");
  int value=I(a)^I(a+4);if(value<=0)throw new IOException("Invalid owned servant definition");return value;
 }
 public IoriPartyRequirement ReadEventMapIoriParty(int questId,int phase,int eventId){
  var setup=ReadEventSetup();var scene=ReadSceneOwned();
  if(setup.QuestId!=questId||setup.Phase!=phase||scene.SceneRoot!=setup.Root||scene.SceneChanging||scene.Scene!="PartyOrganizationRootComponent"||
   (scene.SceneState!="WaitQuest"&&scene.SceneState!="WaitOrganizationSwap"))throw new IOException("Iori requirement belongs to another prepared party");
  ulong restriction=P(setup.Root,"questRestrictionInfo");Object(restriction,"QuestRestrictionInfo");
  if(N(restriction,"questId")!=questId||N(restriction,"questPhase")!=phase)throw new IOException("Foreign Iori party restriction");
  if(!Flag(restriction,"isFixedMyServantPosition")){VerifySnapshot();return null;}
  if(N(restriction,"eventId")!=eventId)throw new IOException("Foreign Iori party event");
  ulong rule=P(restriction,"fixedMyServantPositionRestrictionEntity");Object(rule,"RestrictionEntity");
  bool matsunaga=questId==94164008&&phase==2&&eventId==80639;
  ValidateOwnedStartingRule(questId,phase,eventId,N(rule,"id"),N(rule,"type"),N(rule,"rangeType"),String(P(rule,"name")),Ints(P(rule,"targetVals")),Ints(P(rule,"targetVals2")));
  if(matsunaga){
   if(N(restriction,"eventDeckNum")!=0||N(restriction,"servantNumMax")!=0)throw new IOException("Unsupported eighth-main deck");
   foreach(var f in Object(restriction).Fields.Where(f=>f.Name.StartsWith("is")))if(Flag(restriction,f.Name)!=(f.Name=="isFixedMyServantPosition"))throw new IOException("Unsupported eighth-main restriction flag");
  }
  if(N(setup.Root,"menuKind")!=0)throw new IOException("Unsupported Iori party menu kind");
  ulong party=P(setup.Root,"partyItem");Object(party,"PartyListViewItem");
  if(matsunaga&&scene.SceneState=="WaitQuest"){
   ulong menu=P(setup.Root,"partyListMenu");Object(menu,"PartyListMenu");ulong manager=P(menu,"partyListViewManager");Object(manager,"PartyListViewManager");ulong indicator=P(manager,"indicator");Object(indicator,"PartyListViewIndicator");
   ulong array=P(setup.Root,"baseDeckItemList");Object(array,"PartyListViewItem[]");var decks=Vector(array,checked((int)U(array+24)),16);int index=N(indicator,"pageIndex");
   if(decks.Length!=15||index<0||index>=15||!decks.SequenceEqual(List(P(manager,"itemList"),16))||P(indicator,"manager")!=manager||N(indicator,"pageMax")!=15)throw new IOException("Unsupported eighth-main visible party selection");
   party=P(manager,"centerItem");Object(party,"PartyListViewItem");if(party!=decks[index])throw new IOException("Eighth-main visible party is not centered");
  }
  if(P(party,"setupInfo")!=P(setup.Root,"setupInfo")||P(party,"questRestrictionInfo")!=restriction)throw new IOException("Foreign Iori party model");
  var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Iori party user is ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId");
  var result=new IoriPartyRequirement{Root=setup.Root,Setup=setup.Setup,QuestId=questId,Phase=phase,EventId=eventId,Restriction=restriction,Rule=rule,Party=party,Owner=owner,DeckId=P(party,"id"),Cost=N(party,"cost"),MaxCost=N(party,"maxCost")};
  if(owner==0||result.DeckId==0||result.Cost<0||result.MaxCost<1||result.MaxCost>500)throw new IOException("Invalid Iori party cost or owner");
  var owned=Entities(Master("userSvt","UserServantMaster"),20000).ToHashSet();ulong members=P(party,"memberList");Object(members,"PartyOrganizationListViewItem[]");
  var rows=Vector(members,checked((int)U(members+24)),6);if(rows.Length!=6)throw new IOException("Unsupported Iori party size");
  for(int i=0;i<rows.Length;i++){
   ulong row=rows[i];Object(row,"PartyOrganizationListViewItem");
   if(P(row,"setupInfo")!=P(setup.Root,"setupInfo")||P(row,"questRestrictionInfo")!=restriction)throw new IOException("Foreign Iori party member");
   ulong entity=P(row,"userServantEntity");bool follower=Flag(row,"isFollower");var member=new IoriPartyMember{Position=i,Row=row,Entity=entity,Follower=follower};
   if(entity!=0){
    if(follower||!owned.Contains(entity)||IoriPartyProtectedLong(entity,"userId")!=owner)throw new IOException("Party member is not this user's servant");
    member.UserServantId=IoriPartyProtectedLong(entity,"id");member.ServantId=IoriPartyProtectedServantId(entity);
   }else if(!follower&&P(row,"followerInfo")!=0)throw new IOException("Unowned Iori party slot");
   result.Members.Add(member);
  }
  result.Ready=result.Cost<=result.MaxCost&&result.Members.Take(3).Any(m=>!m.Follower&&m.Entity!=0&&m.ServantId==(matsunaga?705500:106000));
  VerifySnapshot();return result;
 }
 static void ValidateOwnedStartingRule(int quest,int phase,int ev,int id,int type,int range,string name,int[] targets,int[] positions){
  bool matsunaga=quest==94164008&&phase==2&&ev==80639;
  if(id<=0||type!=8||range!=(matsunaga?0:1)||name!=(matsunaga?"松永久秀":"宮本伊織")+"\nスターティングメンバー出撃必須"||
   !targets.SequenceEqual(new[]{matsunaga?705500:106000})||!positions.SequenceEqual(matsunaga?Array.Empty<int>():new[]{1})||(matsunaga&&id!=94164002))throw new IOException("Unsupported owned servant starting restriction");
 }
 public IoriPartyWarning ReadEventMapIoriWarning(int questId,int phase,int eventId){
  var party=ReadEventMapIoriParty(questId,phase,eventId);if(party==null)return null;
  ulong dialog=P(party.Root,"partyOrganizationConfirmMyServantMenu");Object(dialog,"PartyOrganizationConfirmMyServantMenu");Live(dialog);
  if(N(dialog,"baseState")==0){VerifySnapshot();return null;}
  if(N(dialog,"baseState")!=2||N(dialog,"state")!=2)throw new IOException("Iori warning is not ready");
  ulong callback=P(dialog,"callbackFunc");Object(callback,"CallbackFunc");ulong method=P(callback,"method");
  var name=Encoding.ASCII.GetBytes("EndMyServantWarningQuestStart\0");
  if(P(callback,"m_target")!=party.Root||U(method+32)!=Object(party.Root).Address||!R(U(method+24),name.Length).SequenceEqual(name)||R(method+82,1)[0]!=1)throw new IOException("Foreign Iori warning callback");
  ulong control=P(dialog,"closeButton");Object(control,"UICommonButton");Live(control);var events=List(P(control,"onClick"),16);
  if(events.Length!=1||P(events[0],"mTarget")!=dialog||String(P(events[0],"mMethodName"))!="OnClickClose"||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)throw new IOException("Iori warning close is not ready");
  ulong label=P(dialog,"closeLabel"),panel=P(label,"panel");var button=ReadWidget(label,panel);var title=ReadWidget(P(dialog,"titleLabel"),panel);var message=ReadWidget(P(dialog,"messageLabel"),panel);
  if(button==null||title==null||message==null||!button.FullyVisible||!button.GeometrySupportsInput||!title.CenterVisible||!message.CenterVisible||button.Text!="閉じる"||title.Text!="[FCF050]編成条件を満たしていません"||
   message.Text!="クエストを開始するためには、\n所持している「"+(questId==94164008&&phase==2&&eventId==80639?"松永久秀":"宮本伊織")+"」を\nスターティングメンバーに\n設定している必要があります。")throw new IOException("Unsupported Iori warning contents");
  VerifySnapshot();return new IoriPartyWarning{Party=party,Dialog=dialog,Callback=callback,CloseEvent=events[0],Title=title.Text,Message=message.Text,Button=button};
 }
 public bool ReadEventMapIoriWarningClosed(int questId,int phase,int eventId,ulong root,ulong setup,ulong dialog){
  var party=ReadEventMapIoriParty(questId,phase,eventId);
  if(party==null||party.Root!=root||party.Setup!=setup)throw new IOException("Iori warning closed into another party");
  ulong current=P(root,"partyOrganizationConfirmMyServantMenu");
  if(current==0){VerifySnapshot();return true;}if(current!=dialog)throw new IOException("Iori warning was replaced");Object(current,"PartyOrganizationConfirmMyServantMenu");Live(current);
  bool closed=N(current,"baseState")==0;if(closed){ulong label=P(current,"closeLabel"),panel=P(label,"panel");if(panel!=0&&ReadWidget(label,panel)!=null)closed=false;}
  VerifySnapshot();return closed;
 }
 public IoriAutoEntry ReadEventMapIoriAutoEntry(int questId,int phase,int eventId)=>ReadEventMapIoriAutoEntry(questId,phase,eventId,false);
 public IoriAutoEntry ReadEventMapIoriAutoEntry(int questId,int phase,int eventId,bool force){
  // Use scene enumeration only to locate candidate widgets. Re-read the
  // chosen widget and all ownership/geometry in the following snapshot.
  var candidates=Read().Widgets.Where(w=>w.Type=="UISprite"&&w.Text=="buttontxt_formation_20").Select(w=>w.Address).ToArray();
  var party=ReadEventMapIoriParty(questId,phase,eventId);if(party==null||(!force&&party.Ready))throw new IOException("Iori automatic formation is not needed");
  if(ReadSceneOwned().SceneState!="WaitQuest")throw new IOException("Iori automatic formation entry is not ready");
  ulong warning=P(party.Root,"partyOrganizationConfirmMyServantMenu");Object(warning,"PartyOrganizationConfirmMyServantMenu");
  if(N(warning,"baseState")!=0)throw new IOException("Iori rejection still covers formation controls");
  ulong existing=P(party.Root,"autoOrganizationConfirmDialog");
  if(existing!=0){Object(existing,"PartyOrganizationAutoOrganizationConfirmDialog");if(N(existing,"baseState")!=0)throw new IOException("Iori automatic formation confirmation is already open");}
  ulong menu=P(party.Root,"partyListMenu");Object(menu,"PartyListMenu");Live(menu);
  if(N(menu,"state")!=2)throw new IOException("Iori party list menu is not ready");
  ulong control=P(menu,"autoOrganizationButton");Object(control,"UICommonButton");Live(control);var events=List(P(control,"onClick"),16);
  if(events.Length!=1||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)throw new IOException("Iori automatic formation button is not ready");
  ValidateOwnedNoArgumentCallback(events[0],menu,"OnClickAutoOrganization");
  ulong array=P(control,"tweenTargets");Object(array,"GameObject[]");var targets=Vector(array,checked((int)U(array+24)),8);
  foreach(ulong go in targets){Object(go,"GameObject");Live(go);}
  var buttons=new List<Widget>();
  foreach(ulong a in candidates){
   Object(a,"UISprite");Live(a);if(!targets.Contains(P(a,"mGo")))continue;var w=ReadWidget(a,P(a,"panel"));
   if(w!=null&&w.Text=="buttontxt_formation_20"&&w.FullyVisible&&w.CenterVisible&&w.GeometrySupportsInput)buttons.Add(w);
  }
  if(buttons.Count!=1)throw new IOException("Owned Iori automatic formation control is ambiguous");
  VerifySnapshot();return new IoriAutoEntry{Party=party,Menu=menu,Control=control,ClickEvent=events[0],Button=buttons[0]};
 }
 public ulong ReadEventMapIoriAutoDialogOpened(int questId,int phase,int eventId,ulong root,ulong setup){
  var identity=ReadEventSetup();var scene=ReadSceneOwned();
  if(identity.QuestId!=questId||identity.Phase!=phase||identity.Root!=root||identity.Setup!=setup||scene.SceneChanging||scene.SceneRoot!=root||N(root,"menuKind")!=0)throw new IOException("Iori automatic formation changed its prepared quest");
  ulong restriction=P(root,"questRestrictionInfo");Object(restriction,"QuestRestrictionInfo");
  if(N(restriction,"questId")!=questId||N(restriction,"questPhase")!=phase||N(restriction,"eventId")!=eventId)throw new IOException("Foreign Iori automatic formation dialog");
  ulong dialog=P(root,"autoOrganizationConfirmDialog");Object(dialog,"PartyOrganizationAutoOrganizationConfirmDialog");Live(dialog);
  if(N(dialog,"baseState")!=2||N(dialog,"state")!=2){VerifySnapshot();return 0;}
  VerifySnapshot();return dialog;
 }
}
