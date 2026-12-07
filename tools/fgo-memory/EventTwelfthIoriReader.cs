using System;using System.Collections.Generic;using System.IO;using System.Linq;
// Separate act-twelve event deck; ordinary and act-ten readers stay unchanged.
public sealed partial class FgoFlowReader {
 public sealed class TwelfthIoriParty {
  public ulong Root,Setup,Restriction,Rule,Party,Owner,DeckId;public int QuestId,Phase,EventId,Cost,MaxCost,MenuKind;public bool Ready;public List<IoriPartyMember> Members=new();
 }
 public sealed class TwelfthIoriAutoConfirm {
  public TwelfthIoriParty Party;public ulong Menu,Dialog,Control,ClickEvent,CloseCallback,MenuCallback;public Widget Button;public string Title,Message;
 }
 public TwelfthIoriParty ReadTwelfthIoriParty(){
  var setup=ReadEventSetup();var scene=ReadSceneOwned();
  if(setup.QuestId!=94162313||setup.Phase!=1||scene.SceneRoot!=setup.Root||scene.SceneChanging||scene.Scene!="PartyOrganizationRootComponent"||(scene.SceneState!="WaitQuest"&&scene.SceneState!="WaitOrganizationSwap"))throw new IOException("Twelfth Iori event deck belongs to another prepared quest");
  if(N(setup.Setup,"warId")!=9206||N(setup.Setup,"eventId")!=80632||N(setup.Root,"menuKind")!=7||N(setup.Root,"mainMenuMode")!=7||P(setup.Root,"activeDeckId")!=0)throw new IOException("Unsupported twelfth Iori event deck profile");
  ulong quest=MissionDictionaryValue(P(Master("mstQuest","QuestMaster"),"_lookup"),null,"94162313","QuestEntity");
  ulong detail=MissionDictionaryValue(P(Master("mstQuestPhaseDetail","QuestPhaseDetailMaster"),"_lookup"),null,"94162313:1","QuestPhaseDetailEntity");
  if(N(quest,"id")!=94162313||N(quest,"type")!=1||N(quest,"afterClear")!=1||N(quest,"spotId")!=920600||N(quest,"consumeType")!=1||N(quest,"actConsume")!=5||U(At(quest,"flag"))!=0||N(detail,"questId")!=94162313||N(detail,"phase")!=1||N(detail,"spotId")!=920600||N(detail,"consumeType")!=1||N(detail,"actConsume")!=5||U(At(detail,"flag"))!=36028797304176640UL)throw new IOException("Twelfth Iori canonical quest profile changed");
  ulong restriction=P(setup.Root,"questRestrictionInfo");Object(restriction,"QuestRestrictionInfo");
  if(N(restriction,"questId")!=94162313||N(restriction,"questPhase")!=1||N(restriction,"eventId")!=80632||!Flag(restriction,"isFixedMyServantPosition"))throw new IOException("Foreign twelfth Iori restriction");
  ulong rule=P(restriction,"fixedMyServantPositionRestrictionEntity");Object(rule,"RestrictionEntity");
  if(N(rule,"id")!=94162306||N(rule,"type")!=8||N(rule,"rangeType")!=1||String(P(rule,"name"))!="宮本伊織\nスターティングメンバー出撃必須"||!Ints(P(rule,"targetVals")).SequenceEqual(new[]{106000})||!Ints(P(rule,"targetVals2")).SequenceEqual(new[]{1}))throw new IOException("Twelfth Iori starting restriction changed");
  ulong party=P(setup.Root,"partyItem");Object(party,"PartyListViewItem");
  if(P(party,"setupInfo")!=P(setup.Root,"setupInfo")||P(party,"questRestrictionInfo")!=restriction||N(party,"menuKind")!=7||P(party,"id")!=80632)throw new IOException("Foreign twelfth Iori event party model");
  var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Twelfth Iori user ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId");
  var result=new TwelfthIoriParty{Root=setup.Root,Setup=setup.Setup,Restriction=restriction,Rule=rule,Party=party,Owner=owner,DeckId=80632,QuestId=94162313,Phase=1,EventId=80632,MenuKind=7,Cost=N(party,"cost"),MaxCost=N(party,"maxCost")};
  if(owner==0||result.Cost<0||result.MaxCost<1||result.MaxCost>500)throw new IOException("Invalid twelfth Iori owner or cost");
  var owned=Entities(Master("userSvt","UserServantMaster"),20000).ToHashSet();ulong array=P(party,"memberList");Object(array,"PartyOrganizationListViewItem[]");var rows=Vector(array,checked((int)U(array+24)),6);if(rows.Length!=6)throw new IOException("Twelfth Iori party size changed");
  int followers=0;
  for(int i=0;i<rows.Length;i++){
   ulong row=rows[i];Object(row,"PartyOrganizationListViewItem");if(P(row,"setupInfo")!=P(setup.Root,"setupInfo")||P(row,"questRestrictionInfo")!=restriction)throw new IOException("Foreign twelfth Iori member model");
   ulong entity=P(row,"userServantEntity");bool follower=Flag(row,"isFollower");var member=new IoriPartyMember{Position=i,Row=row,Entity=entity,Follower=follower};
   if(entity!=0){if(follower||!owned.Contains(entity)||IoriPartyProtectedLong(entity,"userId")!=owner)throw new IOException("Twelfth Iori member is not owned");member.UserServantId=IoriPartyProtectedLong(entity,"id");member.ServantId=IoriPartyProtectedServantId(entity);}
   else if(follower){if(P(row,"followerInfo")==0)throw new IOException("Missing twelfth Iori follower");followers++;}
   else if(P(row,"followerInfo")!=0)throw new IOException("Unowned twelfth Iori party slot");
   result.Members.Add(member);
  }
  if(followers!=1)throw new IOException("Twelfth Iori follower count changed");
  result.Ready=result.Cost<=result.MaxCost&&result.Members.Take(3).Any(m=>!m.Follower&&m.Entity!=0&&m.ServantId==106000);VerifySnapshot();return result;
 }
 public ulong ReadTwelfthIoriAutoDialogClass(){var party=ReadTwelfthIoriParty();ulong prefab=P(party.Root,"autoOrganizationConfirmDialog");Object(prefab,"PartyOrganizationAutoOrganizationConfirmDialog");ulong type=Object(prefab).Address;VerifySnapshot();return type;}
 public TwelfthIoriAutoConfirm ReadTwelfthIoriAutoConfirm(ulong dialog){
  var party=ReadTwelfthIoriParty();if(party.Ready)throw new IOException("Twelfth Iori automatic formation is not needed");
  if(ReadSceneOwned().SceneState!="WaitQuest")throw new IOException("Twelfth Iori auto confirmation is not ready");
  Object(dialog,"PartyOrganizationAutoOrganizationConfirmDialog");Live(dialog);
  if(N(dialog,"baseState")!=2||N(dialog,"state")!=2||N(dialog,"eventId")!=80632||!Flag(dialog,"preQuest")||Flag(dialog,"autoDestroyEndClose"))throw new IOException("Unsupported twelfth Iori generated auto dialog");
  ulong menu=P(party.Root,"partyListMenu");Object(menu,"PartyListMenu");Live(menu);
  if(P(menu,"setupInfo")!=P(party.Root,"setupInfo")||P(menu,"questRestrictionInfo")!=party.Restriction||N(menu,"menuKind")!=7)throw new IOException("Foreign twelfth Iori auto menu");
  ulong close=P(dialog,"closeFunc"),closure=P(close,"m_target");Object(closure,"<>c__DisplayClass137_0");
  if(P(closure,"dialog")!=dialog||!Flag(closure,"autoDestroy")||P(closure,"<>4__this")!=menu)throw new IOException("Foreign twelfth Iori generated dialog closure");
  IoriOwnedDelegate(close,"CloseDelegate",closure,"<OpenAutoOrganizationConfirmDialog>b__0",1);
  ulong continuation=P(menu,"callbackFunc");IoriOwnedDelegate(continuation,"CallbackFunc",party.Root,"OnSelectPartyList",3);
  ulong control=P(dialog,"execButton");Object(control,"UICommonButton");Live(control);var events=List(P(control,"onClick"),16);
  if(events.Length!=1||Flag(control,"isPassive")||!Flag(control,"mInitDone")||N(control,"mState")!=0)throw new IOException("Twelfth Iori execute button is not ready");ValidateOwnedNoArgumentCallback(events[0],dialog,"OnClickExec");
  ulong label=P(dialog,"execLabel"),panel=P(label,"panel");var button=ReadWidget(label,panel);
  if(button==null||button.Text!="自動編成する"||!button.FullyVisible||!button.CenterVisible||!button.GeometrySupportsInput)throw new IOException("Twelfth Iori execute label changed");
  string message="このクエストは通常のパーティセットを\n使用しない特殊クエストです。　　\n自動編成を行うことでこのクエストに適したパーティを\n簡易に編成することができます。\n\n自動編成を行いますか？";
  var expected=new Dictionary<string,string>{{"titleLabel","自動編成の実行確認"},{"messageLabel",message},{"detailRight","サーヴァント 概念礼装\n★5 ★4 ★3 ★2 ★1\n6騎\n主要な敵に有利に編成"}};
  foreach(var e in expected){var w=ReadWidget(P(dialog,e.Key),panel);if(w==null||!w.CenterVisible||w.Text!=e.Value)throw new IOException("Twelfth Iori auto settings changed");}
  VerifySnapshot();return new TwelfthIoriAutoConfirm{Party=party,Menu=menu,Dialog=dialog,Control=control,ClickEvent=events[0],CloseCallback=close,MenuCallback=continuation,Button=button,Title="自動編成の実行確認",Message=message};
 }
 public bool ReadTwelfthIoriAutoDialogClosed(ulong root,ulong setup,ulong dialog){
  var party=ReadTwelfthIoriParty();if(party.Root!=root||party.Setup!=setup)throw new IOException("Twelfth Iori auto dialog returned to another party");
  Object(dialog,"PartyOrganizationAutoOrganizationConfirmDialog");bool closed=P(dialog,"m_CachedPtr")==0||N(dialog,"baseState")==0;VerifySnapshot();return closed;
 }
}
