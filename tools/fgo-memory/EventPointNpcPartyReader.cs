using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

public sealed partial class FgoFlowReader {
 public sealed class PointNpcMember {
  public ulong Row,Entity,Follower,Base,UserServantId,NpcMasterId,Leader,NpcUser;public int Position,ServantId;public bool IsFollower,IsFixNpc,Recognized;
 }
 public sealed class PointNpcParty {
  public ulong Root,Setup,EventSetup,BattleEventSetup,Restriction,Menu,Manager,Party,Owner,DeckId,FixedRule,NpcRule,CountRule;
  public int QuestId,Phase,EventId,Cost,MaxCost;public bool Ready;public List<PointNpcMember> Members=new();
 }
 public sealed class PointNpcControl {
  public PointNpcParty Party;public ulong Dialog,Callback,Control,ClickEvent,MessageLabel,MenuCallback;public string Title,Message,Kind,Details;public bool Generated;public Widget Button;
 }
 void PointNpcRule(ulong rule,int id,int type,int range,string name,int[] targets,int[] positions){
  Object(rule,"RestrictionEntity");
  if(N(rule,"id")!=id||N(rule,"type")!=type||N(rule,"rangeType")!=range||String(P(rule,"name"))!=name||!Ints(P(rule,"targetVals")).SequenceEqual(targets)||
   !(P(rule,"targetVals2")==0?Array.Empty<int>():Ints(P(rule,"targetVals2"))).SequenceEqual(positions))throw new IOException("Unsupported point NPC restriction rule");
 }
 void ValidatePointNpcRestriction(ulong restriction){
  Object(restriction,"QuestRestrictionInfo");
  if(N(restriction,"eventId")!=80639||N(restriction,"questId")!=94164003||N(restriction,"questPhase")!=1||N(restriction,"eventDeckNum")!=94164002||N(restriction,"servantNumMax")!=2||
   !Flag(restriction,"isFixedMyServantPosition")||!Flag(restriction,"isMyServantOrNpc")||!Flag(restriction,"isNotTransitionSupportList"))throw new IOException("Unsupported point NPC party profile");
  foreach(string field in new[]{"isNpcMultipleBattle","isNpcOnlyBattle","isNpcEditablePos","isSupportOnly","isFixedSupportPosition","isAllOutBattle","isDataLostBattle"})if(Flag(restriction,field))throw new IOException("Unsupported point NPC party mode");
  PointNpcRule(P(restriction,"fixedMyServantPositionRestrictionEntity"),94164002,8,0,"松永久秀\nスターティングメンバー出撃必須",new[]{705500},Array.Empty<int>());
  PointNpcRule(P(restriction,"servantNumRestrictionEntity"),94164001,10,1,"2騎のみ出撃可能",new[]{2},Array.Empty<int>());
  var rules=List(P(restriction,"myServantOrNpcRestrictionEntityList"),8);if(rules.Length!=1)throw new IOException("Ambiguous point NPC starting requirement");
  PointNpcRule(rules[0],94164003,12,1,"沖田総司〔オルタ〕(セイバー)\nスターティングメンバー出撃必須",new[]{105100},new[]{2});
 }
 int PointNpcServantDefinitionId(ulong servant){
  var type=Object(servant,"ServantEntity");var id=type.Fields.Single(f=>f.Name=="id");var reference=type.Fields.Single(f=>f.Name=="baseSvtId");ulong a=At(servant,"id");
  if(id.Type==0||reference.Type==0||R(id.Type+10,1)[0]!=0x11||U(id.Type)!=U(reference.Type)||R(a+12,1)[0]!=1||I(a+8)!=0)throw new IOException("Unsupported point NPC servant definition integer");
  int value=I(a)^I(a+4);if(value<=0)throw new IOException("Invalid point NPC servant definition");return value;
 }
 ulong ValidatePointNpcDeckSlot(ulong restriction,PointNpcMember member){
  ulong row=member.Row,follower=member.Follower;
  if(member.Position!=1||member.Entity!=0||!member.IsFollower||member.IsFixNpc||member.NpcMasterId!=94164005||member.ServantId!=105100||!Flag(row,"isMyServantOrNpcRestriction")||N(row,"followerClassId")!=0||N(row,"followerGrandGraphId")!=0||N(row,"followerIndex")!=0)throw new IOException("Unsupported point NPC event-deck slot");
  Object(follower,"FollowerInfo");ulong array=P(restriction,"deckNpcInfoList");Object(array,"FollowerInfo[]");var sources=Vector(array,checked((int)U(array+24)),16);
  if(sources.Length!=6||sources[1]!=follower||sources.Where((value,index)=>index!=1).Any(value=>value!=0)||P(follower,"npcFollowerSvtId")!=member.NpcMasterId||N(follower,"npcInitIdx")!=0||P(follower,"userId")!=1000)throw new IOException("Foreign point NPC restriction source");
  ulong eventArray=P(follower,"eventUserSvtLeaderHash"),normalArray=P(follower,"userSvtLeaderHash");Object(eventArray,"ServantLeaderInfo[]");Object(normalArray,"ServantLeaderInfo[]");var events=Vector(eventArray,checked((int)U(eventArray+24)),512);var normal=Vector(normalArray,checked((int)U(normalArray+24)),512);
  if(events.Length==0||normal.Length==0||events[0]==0||normal[0]!=events[0])throw new IOException("Point NPC source routes disagree");ulong leader=events[0];
  if(ValidateMapNpcSupportSource(follower,leader,1000,105100)!=94164005||P(leader,"baseServantEntity")!=member.Base)throw new IOException("Point NPC slot differs from restriction leader");
  return leader;
 }
 public PointNpcParty ReadPointNpcParty505(){
  var setup=ReadEventSetup();var scene=ReadSceneOwned();
  if(setup.QuestId!=94164003||setup.Phase!=1||scene.SceneChanging||scene.SceneRoot!=setup.Root||scene.Scene!="PartyOrganizationRootComponent"||
   (scene.SceneState!="WaitQuest"&&scene.SceneState!="WaitOrganizationSwap")||N(setup.Root,"menuKind")!=5)throw new IOException("Point NPC party belongs to another prepared quest");
  ulong root=setup.Root,eventSetup=P(root,"setupInfo");Object(eventSetup,"EventUpValSetupInfo");
  ulong battleEvent=P(setup.Setup,"eventUpValSetupInfo");Object(battleEvent,"EventUpValSetupInfo");
  if(P(root,"setupInfo2")!=eventSetup||battleEvent==eventSetup||N(eventSetup,"questId")!=94164003||N(eventSetup,"questPhase")!=1||Flag(eventSetup,"isQuestStart")||
   !Ints(P(eventSetup,"eventIdList")).Contains(80639)||N(setup.Setup,"eventId")!=80639||N(battleEvent,"questId")!=94164003||N(battleEvent,"questPhase")!=0||!Flag(battleEvent,"isQuestStart")||!Ints(P(battleEvent,"eventIdList")).SequenceEqual(new[]{80639}))throw new IOException("Foreign point NPC event setup");
  ulong restriction=P(setup.Setup,"questRestrictionInfo");ValidatePointNpcRestriction(restriction);
  if(P(root,"questRestrictionInfo")!=restriction)throw new IOException("Point NPC restriction source changed");
  ulong menu=P(root,"partyListMenu");Object(menu,"PartyListMenu");Live(menu);
  if(P(menu,"setupInfo")!=eventSetup||P(menu,"questRestrictionInfo")!=restriction||N(menu,"menuKind")!=5)throw new IOException("Foreign point NPC party menu");
  ulong manager=P(menu,"partyListViewManager");Object(manager,"PartyListViewManager");Live(manager);
  if(N(manager,"menuKind")!=5)throw new IOException("Foreign point NPC party list");
  ulong party;
  if(scene.SceneState=="WaitQuest"){
   var items=List(P(manager,"itemList"),8);if(items.Length!=1)throw new IOException("Ambiguous point NPC event deck");party=items[0];
   ulong array=P(root,"baseDeckItemList");Object(array,"PartyListViewItem[]");var decks=Vector(array,checked((int)U(array+24)),8);
   if(decks.Length!=1||decks[0]!=party||N(root,"selectPartyNum")!=0)throw new IOException("Point NPC event deck selection changed");
  }else{
   ulong organization=P(root,"partyOrganizationMenu");Object(organization,"PartyOrganizationMenu");Live(organization);party=P(organization,"partyItem");
   if(P(organization,"setupInfo")!=eventSetup||P(organization,"questRestrictionInfo")!=restriction)throw new IOException("Foreign point NPC formation proposal");
  }
  Object(party,"PartyListViewItem");
  if(N(party,"menuKind")!=5||P(party,"id")!=80639||P(party,"setupInfo")!=eventSetup||P(party,"questRestrictionInfo")!=restriction)throw new IOException("Foreign point NPC event deck model");
  var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Point NPC party owner is ambiguous");
  ulong owner=P(games[0],"userId");if(owner==0)throw new IOException("Point NPC party has no owner");
  var result=new PointNpcParty{Root=root,Setup=setup.Setup,EventSetup=eventSetup,BattleEventSetup=battleEvent,Restriction=restriction,Menu=menu,Manager=manager,Party=party,Owner=owner,DeckId=P(party,"id"),QuestId=94164003,Phase=1,EventId=80639,
   Cost=N(party,"cost"),MaxCost=N(party,"maxCost"),FixedRule=P(restriction,"fixedMyServantPositionRestrictionEntity"),CountRule=P(restriction,"servantNumRestrictionEntity"),NpcRule=List(P(restriction,"myServantOrNpcRestrictionEntityList"),8)[0]};
  if(result.Cost<0||result.MaxCost<1||result.MaxCost>500)throw new IOException("Unsupported point NPC party cost");
  var owned=Entities(Master("userSvt","UserServantMaster"),20000).ToHashSet();ulong rowsArray=P(party,"memberList");Object(rowsArray,"PartyOrganizationListViewItem[]");var rows=Vector(rowsArray,checked((int)U(rowsArray+24)),6);
  if(rows.Length!=6)throw new IOException("Unsupported point NPC party size");
  for(int i=0;i<rows.Length;i++){
   ulong row=rows[i];Object(row,"PartyOrganizationListViewItem");
   if(P(row,"setupInfo")!=eventSetup||P(row,"questRestrictionInfo")!=restriction)throw new IOException("Foreign point NPC party member");
   var member=new PointNpcMember{Row=row,Position=i,Entity=P(row,"userServantEntity"),Follower=P(row,"followerInfo"),IsFollower=Flag(row,"isFollower"),IsFixNpc=Flag(row,"isFixNpc"),Base=P(row,"<BaseServantEntity>k__BackingField"),NpcMasterId=P(row,"npcFollowerSvtId")};
   if(member.Base!=0){member.ServantId=PointNpcServantDefinitionId(member.Base);}
   if(member.Entity!=0){
    Object(member.Entity,"UserServantEntity");if(member.IsFollower||member.Follower!=0||member.IsFixNpc||member.NpcMasterId!=0||!owned.Contains(member.Entity)||IoriPartyProtectedLong(member.Entity,"userId")!=owner||IoriPartyProtectedServantId(member.Entity)!=member.ServantId||P(member.Entity,"baseServantEntity")!=member.Base)throw new IOException("Point NPC owned member changed source");
    member.UserServantId=IoriPartyProtectedLong(member.Entity,"id");member.Recognized=true;
   }else if(member.Base==0&&member.Follower==0&&!member.IsFollower&&!member.IsFixNpc&&member.NpcMasterId==0){member.Recognized=true;}
   else if(member.Follower!=0){member.Leader=ValidatePointNpcDeckSlot(restriction,member);member.NpcUser=P(member.Follower,"userId");member.Recognized=true;}
   result.Members.Add(member);
  }
  var nonempty=result.Members.Where(m=>m.ServantId!=0||m.Entity!=0||m.Follower!=0||m.NpcMasterId!=0).ToArray();
  result.Ready=result.Cost<=result.MaxCost&&nonempty.Length==2&&result.Members.All(m=>m.Recognized)&&result.Members.Take(3).Any(m=>m.Entity!=0&&m.ServantId==705500)&&result.Members[1].ServantId==105100;
  VerifySnapshot();return result;
 }
 public PointNpcControl ReadPointNpcAutoEntry505(){
  var candidates=Read().Widgets.Where(w=>w.Type=="UISprite"&&w.Text=="buttontxt_formation_20").Select(w=>w.Address).ToArray();
  var party=ReadPointNpcParty505();if(ReadSceneOwned().SceneState!="WaitQuest"||party.Ready||N(party.Menu,"state")!=2)throw new IOException("Point NPC automatic formation is not needed or ready");
  ulong control=P(party.Menu,"autoOrganizationButton");Object(control,"UICommonButton");Live(control);var events=List(P(control,"onClick"),16);
  if(events.Length!=1||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)throw new IOException("Point NPC automatic formation control is not ready");
  ValidateOwnedNoArgumentCallback(events[0],party.Menu,"OnClickAutoOrganization");
  ulong callback=P(party.Menu,"callbackFunc");Object(callback,"CallbackFunc");if(P(callback,"m_target")!=party.Root)throw new IOException("Foreign point NPC auto-entry continuation");
  ulong targets=P(control,"tweenTargets");Object(targets,"GameObject[]");var objects=Vector(targets,checked((int)U(targets+24)),8);var buttons=new List<Widget>();
  foreach(ulong candidate in candidates){Object(candidate,"UISprite");Live(candidate);if(!objects.Contains(P(candidate,"mGo")))continue;var widget=ReadWidget(candidate,P(candidate,"panel"));if(widget!=null&&widget.FullyVisible&&widget.CenterVisible&&widget.GeometrySupportsInput&&widget.Text=="buttontxt_formation_20")buttons.Add(widget);}
  if(buttons.Count!=1)throw new IOException("Owned point NPC automatic formation control is ambiguous");
  VerifySnapshot();return new PointNpcControl{Party=party,Callback=callback,Control=control,ClickEvent=events[0],Button=buttons[0],Kind="auto-open"};
 }
 public PointNpcControl ReadPointNpcFormation505(){
  var candidates=Read().Widgets.Where(w=>w.Type=="UISprite"&&w.Text=="buttontxt_formation_05").Select(w=>w.Address).ToArray();var party=ReadPointNpcParty505();
  if(ReadSceneOwned().SceneState!="WaitOrganizationSwap"||!party.Ready)throw new IOException("Point NPC formation proposal is not ready");
  ulong menu=P(party.Root,"partyOrganizationMenu");Object(menu,"PartyOrganizationMenu");Live(menu);
  if(N(menu,"state")!=2||P(menu,"partyItem")!=party.Party)throw new IOException("Point NPC proposal menu changed");
  ulong callback=P(menu,"callbackFunc");Object(callback,"CallbackFunc");if(P(callback,"m_target")!=party.Root)throw new IOException("Foreign point NPC proposal continuation");
  ulong control=P(menu,"partyDecideButton");Object(control,"UICommonButton");Live(control);var events=List(P(control,"onClick"),16);
  if(events.Length!=1||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)throw new IOException("Point NPC proposal confirmation is disabled");ValidateOwnedNoArgumentCallback(events[0],menu,"OnClickDecide");
  ulong targets=P(control,"tweenTargets");Object(targets,"GameObject[]");var objects=Vector(targets,checked((int)U(targets+24)),8);var buttons=new List<Widget>();
  foreach(ulong candidate in candidates){Object(candidate,"UISprite");Live(candidate);if(!objects.Contains(P(candidate,"mGo")))continue;var widget=ReadWidget(candidate,P(candidate,"panel"));if(widget!=null&&widget.FullyVisible&&widget.CenterVisible&&widget.GeometrySupportsInput&&widget.Text=="buttontxt_formation_05")buttons.Add(widget);}
  if(buttons.Count!=1)throw new IOException("Owned point NPC proposal control is ambiguous");
  VerifySnapshot();return new PointNpcControl{Party=party,Dialog=menu,Callback=callback,Control=control,ClickEvent=events[0],Button=buttons[0],Kind="proposal-accept"};
 }
 public PointNpcControl ReadPointNpcStart505(){
  var party=ReadPointNpcParty505();if(!party.Ready||ReadSceneOwned().SceneState!="WaitQuest"||N(party.Menu,"state")!=2)throw new IOException("Point NPC selected deck is not ready to start");
  ulong callback=P(party.Menu,"callbackFunc");IoriOwnedDelegate(callback,"CallbackFunc",party.Root,"OnSelectPartyList",3);
  ulong control=P(party.Menu,"partyStartButton");Object(control,"UICommonButton");Live(control);var events=List(P(control,"onClick"),16);
  if(events.Length!=1||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)throw new IOException("Point NPC start control is disabled");ValidateOwnedNoArgumentCallback(events[0],party.Menu,"OnClickStart");
  ulong sprite=P(party.Menu,"partyStartButtonTxtSp");Object(sprite,"UISprite");Live(sprite);var button=ReadWidget(sprite,P(sprite,"panel"));
  if(button==null||!button.FullyVisible||!button.CenterVisible||!button.GeometrySupportsInput||button.Text!="buttontxt_battlestart")throw new IOException("Point NPC owned start label changed");
  VerifySnapshot();return new PointNpcControl{Party=party,Callback=callback,Control=control,ClickEvent=events[0],Button=button,Kind="quest-start"};
 }
 public PointNpcControl ReadPointNpcNotice505(){
  var party=ReadPointNpcParty505();ulong dialog=P(party.Root,"partyOrganizationRestrictionHelpDialog");if(dialog==0){VerifySnapshot();return null;}
  Object(dialog,"PartyOrganizationRestrictionHelpDialog");Live(dialog);if(N(dialog,"baseState")==0){VerifySnapshot();return null;}
  if(N(dialog,"baseState")!=2||N(dialog,"state")!=2)throw new IOException("Point NPC restriction notice is not ready");
  ulong callback=P(dialog,"callbackFunc");Object(callback,"CallbackFunc");if(P(callback,"m_target")!=party.Root)throw new IOException("Foreign point NPC notice continuation");
  ulong control=P(dialog,"closeButton");Object(control,"UICommonButton");Live(control);var events=List(P(control,"onClick"),16);
  if(events.Length!=1||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)throw new IOException("Point NPC restriction close is not ready");
  ValidateOwnedNoArgumentCallback(events[0],dialog,"OnClickClose");
  ulong label=P(dialog,"closeLabel"),panel=P(label,"panel");var button=ReadWidget(label,panel);var title=ReadWidget(P(dialog,"titleLabel"),panel);
  var content=new List<Widget>();foreach(string field in new[]{"messageLabel","messageDeckLabel","messageSelfOrSupportLabel"}){var w=ReadWidget(P(dialog,field),panel);if(w!=null&&w.CenterVisible&&!string.IsNullOrWhiteSpace(w.Text))content.Add(w);}
  if(content.Count!=1)throw new IOException("Ambiguous point NPC restriction message");var message=content[0];
  string[] messages={"所持している松永久秀を\nスターティングメンバーに設定してください。","沖田総司〔オルタ〕(セイバー)を\nスターティングメンバーに設定してください。"};
  if(button==null||title==null||message==null||!button.FullyVisible||!button.GeometrySupportsInput||!title.CenterVisible||!message.CenterVisible||button.Text!="閉じる"||title.Text!="[FCF050]編成制限"||!messages.Contains(message.Text))throw new IOException("Unsupported point NPC restriction notice");
  VerifySnapshot();return new PointNpcControl{Party=party,Dialog=dialog,Callback=callback,Control=control,ClickEvent=events[0],MessageLabel=message.Address,Button=button,Title=title.Text,Message=message.Text,Kind="notice-close"};
 }
 public bool ReadPointNpcNoticeClosed505(ulong root,ulong setup,ulong dialog){
  var party=ReadPointNpcParty505();if(party.Root!=root||party.Setup!=setup)throw new IOException("Point NPC notice closed into another party");
  ulong current=P(root,"partyOrganizationRestrictionHelpDialog");if(current==0){VerifySnapshot();return true;}if(current!=dialog)throw new IOException("Point NPC notice was replaced");
  Object(dialog,"PartyOrganizationRestrictionHelpDialog");if(P(dialog,"m_CachedPtr")==0){VerifySnapshot();return true;}
  bool closed=N(dialog,"baseState")==0;
  if(closed){ulong label=P(dialog,"closeLabel"),panel=P(label,"panel");if(panel!=0&&P(label,"m_CachedPtr")!=0&&ReadWidget(label,panel)!=null)closed=false;}
  VerifySnapshot();return closed;
 }
 public PointNpcControl ReadPointNpcAutoDialog505(){
  var party=ReadPointNpcParty505();var active=new List<ulong>();
  foreach(ulong dialog in new[]{P(party.Root,"autoOrganizationConfirmDialog"),P(party.Menu,"autoOrganizationConfirmDialog"),P(party.Menu,"autoOrganizationConfirmDialogBuffExists")}.Where(x=>x!=0).Distinct()){
   Object(dialog,"PartyOrganizationAutoOrganizationConfirmDialog");if(P(dialog,"m_CachedPtr")==0||N(dialog,"baseState")==0)continue;
   if(N(dialog,"baseState")!=2||N(dialog,"state")!=2||N(dialog,"eventId")!=80639||!Flag(dialog,"preQuest"))throw new IOException("Point NPC auto dialog is not ready");active.Add(dialog);
  }
  if(active.Count==0){VerifySnapshot();return null;}if(active.Count!=1)throw new IOException("Ambiguous point NPC auto dialog");
  return ReadPointNpcAutoDialog505(active[0]);
 }
 public ulong ReadPointNpcAutoDialogClass505(){var party=ReadPointNpcParty505();ulong prefab=P(party.Root,"autoOrganizationConfirmDialog");Object(prefab,"PartyOrganizationAutoOrganizationConfirmDialog");ulong type=Object(prefab).Address;VerifySnapshot();return type;}
 public bool ReadPointNpcAutoDialogClosed505(ulong root,ulong setup,ulong dialog){
  var party=ReadPointNpcParty505();if(party.Root!=root||party.Setup!=setup)throw new IOException("Point NPC auto returned to another party");
  Object(dialog,"PartyOrganizationAutoOrganizationConfirmDialog");bool closed=P(dialog,"m_CachedPtr")==0||N(dialog,"baseState")==0;VerifySnapshot();return closed;
 }
 public PointNpcControl ReadPointNpcAutoDialog505(ulong current){
  var party=ReadPointNpcParty505();Object(current,"PartyOrganizationAutoOrganizationConfirmDialog");Live(current);
  if(ReadSceneOwned().SceneState!="WaitQuest"||N(current,"baseState")!=2||N(current,"state")!=2||N(current,"eventId")!=80639||!Flag(current,"preQuest")||Flag(current,"autoDestroyEndClose"))throw new IOException("Point NPC auto dialog is not ready");
  bool generated=current!=P(party.Root,"autoOrganizationConfirmDialog")&&current!=P(party.Menu,"autoOrganizationConfirmDialog")&&current!=P(party.Menu,"autoOrganizationConfirmDialogBuffExists");
  ulong control=P(current,"execButton");Object(control,"UICommonButton");Live(control);var events=List(P(control,"onClick"),16);
  if(events.Length!=1||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)throw new IOException("Point NPC auto execute is not ready");ValidateOwnedNoArgumentCallback(events[0],current,"OnClickExec");
  ulong close=P(current,"closeFunc");Object(close,"CloseDelegate");ulong closure=P(close,"m_target");
  if(P(closure,"dialog")!=current||P(closure,"<>4__this")!=party.Menu||Flag(closure,"autoDestroy")!=generated)throw new IOException("Foreign point NPC auto dialog closure");
  IoriOwnedDelegate(close,"CloseDelegate",closure,"<OpenAutoOrganizationConfirmDialog>b__0",1);
  ulong continuation=P(party.Menu,"callbackFunc");IoriOwnedDelegate(continuation,"CallbackFunc",party.Root,"OnSelectPartyList",3);
  ulong label=P(current,"execLabel"),panel=P(label,"panel");var button=ReadWidget(label,panel);var title=ReadWidget(P(current,"titleLabel"),panel);var message=ReadWidget(P(current,"messageLabel"),panel);
  if(button==null||title==null||message==null||!button.FullyVisible||!button.GeometrySupportsInput||!title.CenterVisible||!message.CenterVisible||button.Text!="自動編成する"||string.IsNullOrWhiteSpace(title.Text)||string.IsNullOrWhiteSpace(message.Text))throw new IOException("Point NPC auto dialog controls are unavailable");
  string expectedMessage=generated?"このクエストは通常のパーティセットを\n使用しない特殊クエストです。　　\n自動編成を行うことでこのクエストに適したパーティを\n簡易に編成することができます。\n\n自動編成を行いますか？":"クラス相性を考慮した上でATKの高いサーヴァントを\n優先して自動編成を行います。";
  var detail=ReadWidget(P(current,"detailRight"),panel);
  if(title.Text!=(generated?"自動編成の実行確認":"自動編成")||message.Text!=expectedMessage||detail==null||!detail.CenterVisible||detail.Text!="サーヴァント 概念礼装\n★5 ★4 ★3 ★2 ★1\n6騎\n主要な敵に有利に編成")throw new IOException("Unsupported point NPC auto settings");
  VerifySnapshot();return new PointNpcControl{Party=party,Dialog=current,Callback=close,MenuCallback=continuation,Control=control,ClickEvent=events[0],Button=button,Title=title.Text,Message=message.Text,Kind="auto-execute",Generated=generated,Details=detail.Text};
 }
}
