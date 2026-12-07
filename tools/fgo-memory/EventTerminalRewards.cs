using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

public sealed partial class FgoFlowReader {
 public sealed class TerminalItemReward {
  public ulong Root,ListRoot,Map,Fsm,Action,Manager,Machine,State,Callback,Closure,Next,NextClosure,RewardArray,Reward,SubEnd,Simple,Sys,SysClosure,Locals,RewardChain,RewardNext,Finish,OuterSimple,Occurrence,OuterChain,Touch,Overlay,Panel,Label;
  public int ItemId,Count;public string Message;public Widget Point;
  public int RewardType;public ulong UserServantId,Owner,Entity;
  public long QpBalance;
  public int OwnedCount;
 }
 ulong CurrentTerminalRewardChild(ulong chain){
  Object(chain,"ActionChain");var children=List(P(chain,"children"),128);int index=N(chain,"currentIndex");
  if(index<0||index>=children.Length||Flag(chain,"isPausing")||Flag(chain,"isPending")||!Flag(chain,"<IsExecuted>k__BackingField"))throw new IOException("Terminal reward queue is not active");return children[index];
 }
 void ValidateTerminalItemRewardProfileInfo(ulong reward,bool experience){
  Object(reward,"QuestRewardInfo");ulong userSvt=P(reward,"userSvtId");
  if(N(reward,"type")!=(experience?1:2)||N(reward,"objectId")!=(experience?9770400:102)||N(reward,"num")!=(experience?5:1)||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||(experience?userSvt==0:userSvt!=0)||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported terminal reward item");
 }
 public TerminalItemReward ReadTerminalItemReward(){return ReadTerminalItemRewardProfile(false);}
 public TerminalItemReward ReadTerminalLandExperienceReward(){return ReadTerminalItemRewardProfile(true);}
 public TerminalItemReward ReadTerminalMissionSilverReward(){return ReadTerminalItemRewardProfileCore(false,true);}
 public TerminalItemReward ReadTerminalLandQpReward(){return ReadTerminalItemRewardProfileCore(false,false,true);}
 public TerminalItemReward ReadTerminalInterludeSeedReward(){return ReadTerminalItemRewardProfileCore(false,false,false,true);}
 public TerminalItemReward ReadTerminalInterludeThreadReward(){return ReadTerminalItemRewardProfileCore(false,false,false,false,true);}
 public TerminalItemReward ReadTerminalInterludeFeatherReward(){return ReadTerminalItemRewardProfileCore(false,false,false,false,false,false,false,true);}
 public TerminalItemReward ReadTerminalLaterDefenseFluidReward(){return ReadTerminalItemRewardProfileCore(false,false,false,false,false,false,false,false,true);}
 public TerminalItemReward ReadTerminalInterludeCrownReward(){return ReadTerminalItemRewardProfileCore(false,false,false,false,false,false,false,false,false,false,false,false,false,true);}
 public TerminalItemReward ReadTerminalTerritoryStakeReward(){return ReadTerminalItemRewardProfileCore(false,false,false,false,false,false,false,false,false,false,false,false,true);}
 public TerminalItemReward ReadTerminalTerritoryBellReward(){return ReadTerminalItemRewardProfileCore(false,false,false,false,false,false,false,false,false,false,false,true);}
 public TerminalItemReward ReadTerminalTerritorySeedReward(){return ReadTerminalItemRewardProfileCore(false,false,false,false,false,false,false,false,false,false,true);}
 public TerminalItemReward ReadTerminalTerritoryIceReward(){return ReadTerminalItemRewardProfileCore(false,false,false,false,false,false,false,false,false,true);}
 public TerminalItemReward ReadTerminalDefenseBoneReward(){return ReadTerminalItemRewardProfileCore(false,false,false,false,false,false,true);}
 public TerminalItemReward ReadTerminalSeventhStoneReward(){return ReadTerminalItemRewardProfileCore(false,false,false,false,false,true);}
 public TerminalItemReward ReadTerminalNinthStoneReward(){return ReadTerminalItemRewardProfileCore(false,false,false,false,false,true);}
 public TerminalItemReward ReadTerminalTwelfthStoneReward(){return ReadTerminalItemRewardProfileCore(false,false,false,false,false,true);}
 public TerminalItemReward ReadTerminalKingGoldReward(){return ReadTerminalItemRewardProfileCore(false,false,gold:true);}
 void ValidateTerminalKingGoldProfileInfo(ulong reward){
  Object(reward,"QuestRewardInfo");if(N(reward,"type")!=2||N(reward,"objectId")!=100||N(reward,"num")!=1||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||P(reward,"userSvtId")!=0||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported king golden-apple grant display");
 }
 void ValidateTerminalInterludeCrownProfileInfo(ulong reward){
  Object(reward,"QuestRewardInfo");if(N(reward,"type")!=2||N(reward,"objectId")!=6543||N(reward,"num")!=2||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||P(reward,"userSvtId")!=0||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported interlude crown grant display");
 }
 public sealed class TerminalCrownInventory {public ulong Owner,Entity;public int Count;}
 public TerminalCrownInventory ReadTerminalInterludeCrownInventory(){
  observed.Clear();classes.Clear();offsets.Clear();var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Crown inventory user ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId"),entity=0;int count=0;
  foreach(ulong item in Entities(Master("userItem","UserItemMaster"),8192)){Object(item,"UserItemEntity");if(P(item,"userId")!=owner)throw new IOException("Foreign crown inventory user");if(N(item,"itemId")!=6543)continue;if(entity!=0||N(item,"num")<2)throw new IOException("Invalid granted crown inventory");entity=item;count=N(item,"num");}
  if(owner==0||entity==0)throw new IOException("Missing owned granted crown inventory");VerifySnapshot();return new TerminalCrownInventory{Owner=owner,Entity=entity,Count=count};
 }
 void ValidateTerminalInterludeFeatherProfileInfo(ulong reward){
  Object(reward,"QuestRewardInfo");if(N(reward,"type")!=2||N(reward,"objectId")!=6501||N(reward,"num")!=2||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||P(reward,"userSvtId")!=0||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported interlude feather grant display");
 }
 public sealed class TerminalFeatherInventory {public ulong Owner,Entity;public int Count;}
 public TerminalFeatherInventory ReadTerminalInterludeFeatherInventory(){
  observed.Clear();classes.Clear();offsets.Clear();var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Feather inventory user ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId"),entity=0;int count=0;
  foreach(ulong item in Entities(Master("userItem","UserItemMaster"),8192)){Object(item,"UserItemEntity");if(P(item,"userId")!=owner)throw new IOException("Foreign feather inventory user");if(N(item,"itemId")!=6501)continue;if(entity!=0||N(item,"num")<2)throw new IOException("Invalid granted feather inventory");entity=item;count=N(item,"num");}
  if(owner==0||entity==0)throw new IOException("Missing owned granted feather inventory");VerifySnapshot();return new TerminalFeatherInventory{Owner=owner,Entity=entity,Count=count};
 }
 void ValidateTerminalTerritoryBellProfileInfo(ulong reward){
  Object(reward,"QuestRewardInfo");if(N(reward,"type")!=2||N(reward,"objectId")!=6538||N(reward,"num")!=3||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||P(reward,"userSvtId")!=0||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported defense territory bell grant display");
 }
 public sealed class TerminalTerritoryBellInventory {public ulong Owner,Entity;public int Count;}
 public TerminalTerritoryBellInventory ReadTerminalTerritoryBellInventory(){
  observed.Clear();classes.Clear();offsets.Clear();var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Territory bell inventory user ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId"),entity=0;int count=0;
  foreach(ulong item in Entities(Master("userItem","UserItemMaster"),8192)){Object(item,"UserItemEntity");if(P(item,"userId")!=owner)throw new IOException("Foreign territory bell inventory user");if(N(item,"itemId")!=6538)continue;if(entity!=0||N(item,"num")<3)throw new IOException("Invalid granted territory bell inventory");entity=item;count=N(item,"num");}
  if(owner==0||entity==0)throw new IOException("Missing owned granted territory bell inventory");VerifySnapshot();return new TerminalTerritoryBellInventory{Owner=owner,Entity=entity,Count=count};
 }
 void ValidateTerminalTerritoryStakeProfileInfo(ulong reward){
  Object(reward,"QuestRewardInfo");if(N(reward,"type")!=2||N(reward,"objectId")!=6533||N(reward,"num")!=3||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||P(reward,"userSvtId")!=0||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported defense territory stake grant display");
 }
 public sealed class TerminalTerritoryStakeInventory {public ulong Owner,Entity;public int Count;}
 public TerminalTerritoryStakeInventory ReadTerminalTerritoryStakeInventory(){
  observed.Clear();classes.Clear();offsets.Clear();var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Territory stake inventory user ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId"),entity=0;int count=0;
  foreach(ulong item in Entities(Master("userItem","UserItemMaster"),8192)){Object(item,"UserItemEntity");if(P(item,"userId")!=owner)throw new IOException("Foreign territory stake inventory user");if(N(item,"itemId")!=6533)continue;if(entity!=0||N(item,"num")<3)throw new IOException("Invalid granted territory stake inventory");entity=item;count=N(item,"num");}
  if(owner==0||entity==0)throw new IOException("Missing owned granted territory stake inventory");VerifySnapshot();return new TerminalTerritoryStakeInventory{Owner=owner,Entity=entity,Count=count};
 }
 void ValidateTerminalTerritorySeedProfileInfo(ulong reward){
  Object(reward,"QuestRewardInfo");if(N(reward,"type")!=2||N(reward,"objectId")!=6502||N(reward,"num")!=3||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||P(reward,"userSvtId")!=0||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported defense territory seed grant display");
 }
 public sealed class TerminalTerritorySeedInventory {public ulong Owner,Entity;public int Count;}
 public TerminalTerritorySeedInventory ReadTerminalTerritorySeedInventory(){
  observed.Clear();classes.Clear();offsets.Clear();var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Territory seed inventory user ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId"),entity=0;int count=0;
  foreach(ulong item in Entities(Master("userItem","UserItemMaster"),8192)){Object(item,"UserItemEntity");if(P(item,"userId")!=owner)throw new IOException("Foreign territory seed inventory user");if(N(item,"itemId")!=6502)continue;if(entity!=0||N(item,"num")<3)throw new IOException("Invalid granted territory seed inventory");entity=item;count=N(item,"num");}
  if(owner==0||entity==0)throw new IOException("Missing owned granted territory seed inventory");VerifySnapshot();return new TerminalTerritorySeedInventory{Owner=owner,Entity=entity,Count=count};
 }
 void ValidateTerminalTerritoryIceProfileInfo(ulong reward){
  Object(reward,"QuestRewardInfo");if(N(reward,"type")!=2||N(reward,"objectId")!=6535||N(reward,"num")!=3||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||P(reward,"userSvtId")!=0||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported defense ice grant display");
 }
 public sealed class TerminalTerritoryIceInventory {public ulong Owner,Entity;public int Count;}
 public TerminalTerritoryIceInventory ReadTerminalTerritoryIceInventory(){
  observed.Clear();classes.Clear();offsets.Clear();var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Ice inventory user ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId"),entity=0;int count=0;
  foreach(ulong item in Entities(Master("userItem","UserItemMaster"),8192)){Object(item,"UserItemEntity");if(P(item,"userId")!=owner)throw new IOException("Foreign ice inventory user");if(N(item,"itemId")!=6535)continue;if(entity!=0||N(item,"num")<3)throw new IOException("Invalid granted ice inventory");entity=item;count=N(item,"num");}
  if(owner==0||entity==0)throw new IOException("Missing owned granted ice inventory");VerifySnapshot();return new TerminalTerritoryIceInventory{Owner=owner,Entity=entity,Count=count};
 }
 void ValidateTerminalLaterDefenseFluidProfileInfo(ulong reward){
  Object(reward,"QuestRewardInfo");if(N(reward,"type")!=2||N(reward,"objectId")!=6530||N(reward,"num")!=3||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||P(reward,"userSvtId")!=0||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported defense fluid grant display");
 }
 public sealed class TerminalLaterDefenseFluidInventory {public ulong Owner,Entity;public int Count;}
 public TerminalLaterDefenseFluidInventory ReadTerminalLaterDefenseFluidInventory(){
  observed.Clear();classes.Clear();offsets.Clear();var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Fluid inventory user ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId"),entity=0;int count=0;
  foreach(ulong item in Entities(Master("userItem","UserItemMaster"),8192)){Object(item,"UserItemEntity");if(P(item,"userId")!=owner)throw new IOException("Foreign fluid inventory user");if(N(item,"itemId")!=6530)continue;if(entity!=0||N(item,"num")<3)throw new IOException("Invalid granted fluid inventory");entity=item;count=N(item,"num");}
  if(owner==0||entity==0)throw new IOException("Missing owned granted fluid inventory");VerifySnapshot();return new TerminalLaterDefenseFluidInventory{Owner=owner,Entity=entity,Count=count};
 }
 void ValidateTerminalDefenseBoneProfileInfo(ulong reward){
  Object(reward,"QuestRewardInfo");if(N(reward,"type")!=2||N(reward,"objectId")!=6516||N(reward,"num")!=3||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||P(reward,"userSvtId")!=0||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported defense bone grant display");
 }
 public sealed class TerminalDefenseBoneInventory {public ulong Owner,Entity;public int Count;}
 public TerminalDefenseBoneInventory ReadTerminalDefenseBoneInventory(){
  observed.Clear();classes.Clear();offsets.Clear();var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Bone inventory user ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId"),entity=0;int count=0;
  foreach(ulong item in Entities(Master("userItem","UserItemMaster"),8192)){Object(item,"UserItemEntity");if(P(item,"userId")!=owner)throw new IOException("Foreign bone inventory user");if(N(item,"itemId")!=6516)continue;if(entity!=0||N(item,"num")<3)throw new IOException("Invalid granted bone inventory");entity=item;count=N(item,"num");}
  if(owner==0||entity==0)throw new IOException("Missing owned granted bone inventory");VerifySnapshot();return new TerminalDefenseBoneInventory{Owner=owner,Entity=entity,Count=count};
 }
 void ValidateTerminalSeventhStoneProfileInfo(ulong reward){
  Object(reward,"QuestRewardInfo");if(N(reward,"type")!=2||N(reward,"objectId")!=2||N(reward,"num")!=1||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||P(reward,"userSvtId")!=0||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported seventh-act stone grant display");
 }
 void ValidateTerminalInterludeThreadProfileInfo(ulong reward){
  Object(reward,"QuestRewardInfo");if(N(reward,"type")!=2||N(reward,"objectId")!=6547||N(reward,"num")!=2||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||P(reward,"userSvtId")!=0||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported interlude thread grant display");
 }
 public sealed class TerminalThreadInventory {public ulong Owner,Entity;public int Count;}
 public TerminalThreadInventory ReadTerminalInterludeThreadInventory(){
  observed.Clear();classes.Clear();offsets.Clear();var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Thread inventory user ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId"),entity=0;int count=0;
  foreach(ulong item in Entities(Master("userItem","UserItemMaster"),8192)){Object(item,"UserItemEntity");if(P(item,"userId")!=owner)throw new IOException("Foreign thread inventory user");if(N(item,"itemId")!=6547)continue;if(entity!=0||N(item,"num")<2)throw new IOException("Invalid granted thread inventory");entity=item;count=N(item,"num");}
  if(owner==0||entity==0)throw new IOException("Missing owned granted thread inventory");VerifySnapshot();return new TerminalThreadInventory{Owner=owner,Entity=entity,Count=count};
 }
 void ValidateTerminalInterludeSeedProfileInfo(ulong reward){
  Object(reward,"QuestRewardInfo");if(N(reward,"type")!=2||N(reward,"objectId")!=6502||N(reward,"num")!=2||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||P(reward,"userSvtId")!=0||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported interlude seed grant display");
 }
 public sealed class TerminalSeedInventory {public ulong Owner,Entity;public int Count;}
 public TerminalSeedInventory ReadTerminalInterludeSeedInventory(){
  observed.Clear();classes.Clear();offsets.Clear();var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Seed inventory user ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId"),entity=0;int count=0;
  foreach(ulong item in Entities(Master("userItem","UserItemMaster"),8192)){Object(item,"UserItemEntity");if(P(item,"userId")!=owner)throw new IOException("Foreign seed inventory user");if(N(item,"itemId")!=6502)continue;if(entity!=0||N(item,"num")<2)throw new IOException("Invalid granted seed inventory");entity=item;count=N(item,"num");}
  if(owner==0||entity==0)throw new IOException("Missing owned granted seed inventory");VerifySnapshot();return new TerminalSeedInventory{Owner=owner,Entity=entity,Count=count};
 }
 void ValidateTerminalLandQpProfileInfo(ulong reward){
  Object(reward,"QuestRewardInfo");if(N(reward,"type")!=2||N(reward,"objectId")!=1||N(reward,"num")!=1000000||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||P(reward,"userSvtId")!=0||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported territory QP grant display");
 }
 long ReadTerminalGrantedQpBalance(ulong game){
  Object(game,"UserGameEntity");var field=Object(game).Fields.Single(f=>f.Name=="qp");if(R(field.Type+10,1)[0]!=10)throw new IOException("Unsupported QP inventory scalar");long value=BitConverter.ToInt64(R(At(game,"qp"),8),0);if(value<1000000)throw new IOException("QP display has no owned granted balance");return value;
 }
 public sealed class TerminalQpInventory {public ulong Owner,Entity;public long Balance;}
 public TerminalQpInventory ReadTerminalQpInventory(){
  observed.Clear();classes.Clear();offsets.Clear();var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("QP inventory user ambiguous");Object(games[0],"UserGameEntity");ulong owner=P(games[0],"userId");if(owner==0)throw new IOException("QP inventory user missing");long balance=ReadTerminalGrantedQpBalance(games[0]);VerifySnapshot();return new TerminalQpInventory{Owner=owner,Entity=games[0],Balance=balance};
 }
 void ValidateTerminalSilverRewardProfileInfo(ulong reward){
  Object(reward,"QuestRewardInfo");if(N(reward,"type")!=2||N(reward,"objectId")!=101||N(reward,"num")!=1||Flag(reward,"isNew")||Flag(reward,"isGetEffect")||P(reward,"userSvtId")!=0||N(reward,"limitCount")!=0||P(reward,"overwriteTitleSprite")!=0)throw new IOException("Unsupported mission silver reward display");
 }
 TerminalItemReward ReadTerminalItemRewardProfile(bool experience){return ReadTerminalItemRewardProfileCore(experience,false);}
 TerminalItemReward ReadTerminalItemRewardProfileCore(bool experience,bool silver,bool qp=false,bool seed=false,bool thread=false,bool stone=false,bool bone=false,bool feather=false,bool fluid=false,bool ice=false,bool territorySeed=false,bool territoryBell=false,bool territoryStake=false,bool interludeCrown=false,bool gold=false){
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.Scene!="TerminalSceneComponent"||scene.SceneState!="Idle"){VerifySnapshot();return null;}
  ulong root=scene.SceneRoot,list=P(root,"mTerminalList");Object(list,"ScrTerminalListTop");Live(list);if(P(list,"mTerminalScene")!=root)throw new IOException("Foreign terminal reward list");
  ulong map=P(list,"mTerminalMap");Object(map,"ScrTerminalMap");Live(map);if(P(map,"terminalScene")!=root)throw new IOException("Foreign terminal reward map");
  if(N(map,"currentWarId")!=-1||N(map,"currentMapId")!=-1||P(map,"mWarEnt")!=0||P(list,"showingFolderWar")!=0){VerifySnapshot();return null;}
  ulong action=P(list,"questRewardItemAction");if(action==0){VerifySnapshot();return null;}
  if(N(list,"originQuestId")!=0||N(map,"<BeforeClearQuestIdForAction>k__BackingField")!=0)throw new IOException("Unknown terminal reward origin layout");
  ulong maker=P(map,"targetFsm");Object(maker,"PlayMakerFSM");Live(maker);ulong fsm=P(maker,"fsm");Object(fsm,"Fsm");if(P(fsm,"owner")!=maker)throw new IOException("Foreign terminal reward FSM");
  if(String(P(fsm,"activeStateName"))!="State Roring"){VerifySnapshot();return null;}
  ulong manager,machine,state=MapClearRewardState(action,"QuestRewardItemAction",out manager,out machine);
  if(Object(state).Name!="StateTouchWait"||N(manager,"m_state")!=4){VerifySnapshot();return null;}
  if(Flag(action,"forcePause"))throw new IOException("Terminal item reward is paused");
  if((experience||silver||qp||seed||thread||stone||bone||feather||fluid||ice||territorySeed||territoryBell||territoryStake||interludeCrown||gold)&&P(action,"mTouchWaitAct")!=0)throw new IOException("Grant display has another touch action");
  ulong callback=P(action,"mEndAct");Object(callback,"Action");ulong closure=P(callback,"m_target");Object(closure,"<>c__DisplayClass290_0");
  if(P(closure,"<>4__this")!=list||Flag(closure,"isFromTreasureBox"))throw new IOException("Foreign terminal item reward callback");
  ulong next=P(closure,"playEndAction");Object(next,"Action`1");ulong nc=P(next,"m_target");Object(nc,"<>c__DisplayClass287_0");
  if(P(nc,"<>4__this")!=list||!Flag(nc,"isMutliDisp")||Flag(nc,"isFromTreasureBox")||P(nc,"touchWaitAction")!=0)throw new IOException("Foreign terminal reward continuation");
  ulong array=P(nc,"rewardInfoList");Object(array,"QuestRewardInfo[]");var rewards=Vector(array,checked((int)U(array+24)),8);
  if(rewards.Length!=1||N(nc,"index")!=1)throw new IOException("Unsupported terminal item reward group");ulong reward=rewards[0];Object(reward,"QuestRewardInfo");
  int rewardType=experience?1:2,objectId=experience?9770400:silver?101:qp?1:seed?6502:thread?6547:stone?2:bone?6516:feather?6501:fluid?6530:ice?6535:territorySeed?6502:territoryBell?6538:territoryStake?6533:interludeCrown?6543:gold?100:102,count=experience?5:qp?1000000:(bone||fluid||ice||territorySeed||territoryBell||territoryStake)?3:(seed||thread||feather||interludeCrown)?2:1;ulong userSvt=P(reward,"userSvtId"),owner=0,entity=0;long qpBalance=0;int ownedCount=0;
  if(gold)ValidateTerminalKingGoldProfileInfo(reward);else if(interludeCrown)ValidateTerminalInterludeCrownProfileInfo(reward);else if(territoryStake)ValidateTerminalTerritoryStakeProfileInfo(reward);else if(territoryBell)ValidateTerminalTerritoryBellProfileInfo(reward);else if(territorySeed)ValidateTerminalTerritorySeedProfileInfo(reward);else if(ice)ValidateTerminalTerritoryIceProfileInfo(reward);else if(fluid)ValidateTerminalLaterDefenseFluidProfileInfo(reward);else if(feather)ValidateTerminalInterludeFeatherProfileInfo(reward);else if(bone)ValidateTerminalDefenseBoneProfileInfo(reward);else if(stone)ValidateTerminalSeventhStoneProfileInfo(reward);else if(thread)ValidateTerminalInterludeThreadProfileInfo(reward);else if(seed)ValidateTerminalInterludeSeedProfileInfo(reward);else if(qp)ValidateTerminalLandQpProfileInfo(reward);else if(silver)ValidateTerminalSilverRewardProfileInfo(reward);else ValidateTerminalItemRewardProfileInfo(reward,experience);
  if(experience||silver||qp||seed||thread||stone||bone||feather||fluid||ice||territorySeed||territoryBell||territoryStake||interludeCrown||gold){
   var games=Entities(Master("userGame","UserGameMaster"),2);if(games.Length!=1)throw new IOException("Ambiguous experience reward owner");Object(games[0],"UserGameEntity");owner=P(games[0],"userId");
   if(experience){
    foreach(ulong owned in Entities(Master("userSvt","UserServantMaster"),20000)){Object(owned,"UserServantEntity");if(IoriPartyProtectedLong(owned,"id")!=userSvt)continue;if(entity!=0)throw new IOException("Duplicate owned experience reward");entity=owned;}
    if(owner==0||entity==0||IoriPartyProtectedLong(entity,"userId")!=owner||IoriPartyProtectedServantId(entity)!=objectId)throw new IOException("Experience reward is not granted to this user");
   }else if(stone){
    entity=games[0];ownedCount=N(entity,"stone");if(owner==0||ownedCount<1)throw new IOException("Stone display has no owned granted balance");
   }else if(qp){
    entity=games[0];qpBalance=ReadTerminalGrantedQpBalance(entity);if(owner==0)throw new IOException("QP display user is missing");
   }else{
    foreach(ulong owned in Entities(Master("userItem","UserItemMaster"),8192)){Object(owned,"UserItemEntity");if(P(owned,"userId")!=owner)throw new IOException("Foreign item display inventory owner");if(N(owned,"itemId")!=objectId)continue;if(entity!=0||N(owned,"num")<count)throw new IOException("Invalid granted item display inventory");entity=owned;}
    if(owner==0||entity==0)throw new IOException("Grant display has no owned inventory");
    if(seed||thread||bone||feather||fluid||ice||territorySeed||territoryBell||territoryStake||interludeCrown||gold)ownedCount=N(entity,"num");
   }
  }
  ulong sub=P(nc,"subEndAction");Object(sub,"Action");ulong simple=P(sub,"m_target");Object(simple,"SimpleChainableAction");
  ulong sys=P(simple,"sysChainAction");Object(sys,"Action`1");ulong sc=P(sys,"m_target");Object(sc,"<>c__DisplayClass266_1");
  ulong locals=P(sc,"CS$<>8__locals1");Object(locals,"<>c__DisplayClass266_0");ulong chain=P(sc,"questClearRewardActions");
  if(P(locals,"<>4__this")!=list||Flag(locals,"isFromTreasureBox")||P(sc,"multiRewardInfos")!=array||!Flag(sc,"isMutliDisp")||CurrentTerminalRewardChild(chain)!=simple||!Flag(simple,"<IsExecuted>k__BackingField"))throw new IOException("Terminal reward is not the current owned action");
  ulong rewardNext=P(simple,"nextAction");Object(rewardNext,"Action");if(P(rewardNext,"m_target")!=chain)throw new IOException("Foreign terminal reward chain completion");
  ulong finish=P(locals,"finishCallback");Object(finish,"Action");ulong outerSimple=P(finish,"m_target");Object(outerSimple,"SimpleChainableAction");
  ulong occurrence=P(list,"occurenceChain"),outer=CurrentTerminalRewardChild(occurrence);
  if(CurrentTerminalRewardChild(outer)!=outerSimple||!Flag(outerSimple,"<IsExecuted>k__BackingField"))throw new IOException("Terminal reward is outside its active occurrence queue");
  ulong outerSys=P(outerSimple,"sysChainAction");Object(outerSys,"Action`1");if(P(outerSys,"m_target")!=list)throw new IOException("Foreign terminal occurrence action");
  ulong touch=P(action,"mScreenTouchInfo");Object(touch,"ScreenTouchInformationComponent");Live(touch);ulong overlay=P(touch,"overSp");Object(overlay,"UISprite");Live(overlay);
  if(Flag(touch,"isOnClick")||String(P(overlay,"mSpriteName"))!="img_txt_touchscreen")throw new IOException("Terminal reward touch is already submitted");
  ulong panel=P(overlay,"panel");Object(panel,"UIPanel");Live(panel);if(N(panel,"mClipping")!=0)throw new IOException("Terminal reward touch is clipped");
  ulong labels=P(action,"itemLabelDispList");Object(labels,"UILabel[]");var ls=Vector(labels,checked((int)U(labels+24)),8);if(ls.Length!=1)throw new IOException("Unsupported terminal reward labels");
  var label=ReadWidget(ls[0],panel);if(label==null||!label.CenterVisible||label.Text!=(experience?"叡智の猛火×5 GET!":silver?"白銀の果実×1 GET!":qp?"QP+1,000,000 GET!":seed?"世界樹の種×2 GET!":thread?"虹の糸玉×2 GET!":stone?"聖晶石×1 GET!":bone?"凶骨×3 GET!":feather?"鳳凰の羽根×2 GET!":fluid?"魔術髄液×3 GET!":ice?"永遠結氷×3 GET!":territorySeed?"世界樹の種×3 GET!":territoryBell?"閑古鈴×3 GET!":territoryStake?"宵哭きの鉄杭×3 GET!":interludeCrown?"光銀の冠×2 GET!":gold?"黄金の果実×1 GET!":"赤銅の果実×1 GET!"))throw new IOException("Terminal reward label disagrees with the owned item");
  var camera=Floats(At(panel,"worldToLocal"),16);int width=N(overlay,"mWidth"),height=N(overlay,"mHeight"),pivot=N(overlay,"mPivot");
  var structural=observed;float[] first,second;try{observed=new();first=Floats(At(overlay,"mLocalToPanel"),16);observed=new();second=Floats(At(overlay,"mLocalToPanel"),16);}finally{observed=structural;}
  var b=ProjectEventMapRewardTouch(first,second,camera,width,height,pivot);
  var point=new Widget{Address=overlay,Panel=panel,PanelDepth=N(panel,"mDepth"),Type="OwnedTerminalRewardTouch",Text="img_txt_touchscreen",X=b[0],Y=b[1],Left=b[2],Top=b[3],Right=b[4],Bottom=b[5],CenterVisible=true,FullyVisible=b[2]>=0&&b[3]>=0&&b[4]<=1280&&b[5]<=720};
  var result=new TerminalItemReward{Root=root,ListRoot=list,Map=map,Fsm=fsm,Action=action,Manager=manager,Machine=machine,State=state,Callback=callback,Closure=closure,Next=next,NextClosure=nc,RewardArray=array,Reward=reward,SubEnd=sub,Simple=simple,Sys=sys,SysClosure=sc,Locals=locals,RewardChain=chain,RewardNext=rewardNext,Finish=finish,OuterSimple=outerSimple,Occurrence=occurrence,OuterChain=outer,Touch=touch,Overlay=overlay,Panel=panel,Label=ls[0],ItemId=objectId,Count=count,Message=label.Text,Point=point,RewardType=rewardType,UserServantId=userSvt,Owner=owner,Entity=entity,QpBalance=qpBalance};
  result.OwnedCount=ownedCount;VerifySnapshot();return result;
 }
 bool TerminalRewardChainEnded(ulong chain){Object(chain,"ActionChain");var children=List(P(chain,"children"),128);return N(chain,"currentIndex")==children.Length&&!Flag(chain,"isPausing")&&!Flag(chain,"isPending")&&Flag(chain,"<IsExecuted>k__BackingField");}
 public ulong ReadTerminalGrantIdleRoot(){
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.Scene!="TerminalSceneComponent"||scene.SceneState!="Idle"){VerifySnapshot();return 0;}
  ulong list=P(scene.SceneRoot,"mTerminalList");Object(list,"ScrTerminalListTop");Live(list);
  if(P(list,"mTerminalScene")!=scene.SceneRoot)throw new IOException("Foreign new-session terminal list");
  if(P(list,"questRewardItemAction")!=0||P(list,"questRewardServantAction")!=0){VerifySnapshot();return 0;}
  ulong occurrence=P(list,"occurenceChain");if(occurrence!=0&&!TerminalRewardChainEnded(occurrence)){VerifySnapshot();return 0;}
  VerifySnapshot();return scene.SceneRoot;
 }
 public ulong ReadMissionTerminalAfterRetiredSilver(int warId,int eventId,ulong owner){
  if(warId!=9206||eventId!=80632||owner==0)throw new IOException("Unsupported retired silver mission return");
  var map=ReadEventMap(warId);if(map.EventId!=eventId||(!map.InputEnabled&&!map.ListInputEnabled)){VerifySnapshot();return 0;}
  var users=Entities(Master("userGame","UserGameMaster"),2);if(users.Length!=1)throw new IOException("Retired silver mission user ambiguous");Object(users[0],"UserGameEntity");if(P(users[0],"userId")!=owner)throw new IOException("Retired silver mission user changed");
  ulong list=map.ListRoot,action=P(list,"questRewardItemAction");if(action==0||P(list,"questRewardServantAction")!=0||P(list,"occurenceChain")!=0){VerifySnapshot();return 0;}
  Object(action,"QuestRewardItemAction");if(P(action,"m_CachedPtr")!=0){VerifySnapshot();return 0;}
  ulong manager,machine,state=MapClearRewardState(action,"QuestRewardItemAction",out manager,out machine,true);
  if(N(manager,"m_state")!=0||Object(state).Name!="StateNone"){VerifySnapshot();return 0;}
  ulong callback=P(action,"mEndAct");Object(callback,"Action");ulong closure=P(callback,"m_target");Object(closure,"<>c__DisplayClass290_0");
  ulong next=P(closure,"playEndAction");Object(next,"Action`1");ulong nc=P(next,"m_target");Object(nc,"<>c__DisplayClass287_0");
  if(P(closure,"<>4__this")!=list||Flag(closure,"isFromTreasureBox")||P(nc,"<>4__this")!=list||!Flag(nc,"isMutliDisp")||Flag(nc,"isFromTreasureBox")||P(nc,"touchWaitAction")!=0||N(nc,"index")!=1)throw new IOException("Foreign retired silver mission continuation");
  ulong array=P(nc,"rewardInfoList");Object(array,"QuestRewardInfo[]");var rewards=Vector(array,checked((int)U(array+24)),8);if(rewards.Length!=1)throw new IOException("Unknown retired silver reward group");ValidateTerminalSilverRewardProfileInfo(rewards[0]);
  ulong touch=P(action,"mScreenTouchInfo");Object(touch,"ScreenTouchInformationComponent");ulong overlay=P(touch,"overSp");Object(overlay,"UISprite");
  if(P(touch,"m_CachedPtr")!=0||P(overlay,"m_CachedPtr")!=0||P(overlay,"panel")!=0||String(P(overlay,"mSpriteName"))!="img_txt_touchscreen")throw new IOException("Retired silver touch is not detached");
  ulong labels=P(action,"itemLabelDispList");Object(labels,"UILabel[]");var ls=Vector(labels,checked((int)U(labels+24)),8);
  if(ls.Length!=1)throw new IOException("Unknown retired silver labels");Object(ls[0],"UILabel");if(P(ls[0],"m_CachedPtr")!=0||P(ls[0],"panel")!=0||String(P(ls[0],"mText"))!="白銀の果実×1 GET!")throw new IOException("Retired silver label is not detached");
  VerifySnapshot();return map.Root;
 }
 public bool ReadTerminalItemRewardClosed(ulong expectedRoot,ulong expectedList,ulong expectedMap,ulong expectedAction,ulong expectedLabel,ulong expectedManager,ulong expectedMachine,ulong expectedCallback,ulong expectedTouch,ulong expectedOverlay,ulong expectedOccurrence,ulong expectedOuter,ulong expectedRewardChain){
  observed.Clear();classes.Clear();offsets.Clear();var scene=ReadSceneOwned();
  if(scene.SceneChanging||scene.Scene!="TerminalSceneComponent"||scene.SceneState!="Idle"){VerifySnapshot();return false;}
  if(scene.SceneRoot!=expectedRoot)throw new IOException("Terminal reward returned to another scene owner");
  ulong list=P(expectedRoot,"mTerminalList");Object(list,"ScrTerminalListTop");Live(list);
  if(list!=expectedList||P(list,"mTerminalScene")!=expectedRoot||P(list,"mTerminalMap")!=expectedMap)throw new IOException("Terminal reward return list changed");
  ulong action=P(list,"questRewardItemAction");
  if(action!=0){if(action!=expectedAction)throw new IOException("Terminal reward action was replaced");Object(action,"QuestRewardItemAction");
   bool retired=P(action,"m_CachedPtr")==0;ulong manager,machine,state=MapClearRewardState(action,"QuestRewardItemAction",out manager,out machine,retired);
   if(manager!=expectedManager||machine!=expectedMachine)throw new IOException("Terminal reward end FSM changed");
   if(N(manager,"m_state")!=0||Object(state).Name!="StateNone"){VerifySnapshot();return false;}
   if(P(action,"mEndAct")!=expectedCallback||P(action,"mScreenTouchInfo")!=expectedTouch||P(expectedTouch,"overSp")!=expectedOverlay)throw new IOException("Terminal reward end references changed");
   Object(expectedCallback,"Action");ulong closure=P(expectedCallback,"m_target");Object(closure,"<>c__DisplayClass290_0");
   ulong next=P(closure,"playEndAction");Object(next,"Action`1");ulong nc=P(next,"m_target");Object(nc,"<>c__DisplayClass287_0");
   if(P(closure,"<>4__this")!=list||P(nc,"<>4__this")!=list)throw new IOException("Terminal reward end callback changed");
   ulong sub=P(nc,"subEndAction");Object(sub,"Action");ulong simple=P(sub,"m_target");Object(simple,"SimpleChainableAction");
   ulong sys=P(simple,"sysChainAction");Object(sys,"Action`1");ulong sc=P(sys,"m_target");Object(sc,"<>c__DisplayClass266_1");
   ulong locals=P(sc,"CS$<>8__locals1");Object(locals,"<>c__DisplayClass266_0");ulong finish=P(locals,"finishCallback");Object(finish,"Action");ulong outerSimple=P(finish,"m_target");Object(outerSimple,"SimpleChainableAction");
   ulong outerSys=P(outerSimple,"sysChainAction");Object(outerSys,"Action`1");ulong rewardNext=P(simple,"nextAction");Object(rewardNext,"Action");
   ulong currentOccurrence=P(list,"occurenceChain");
   if(P(locals,"<>4__this")!=list||P(outerSys,"m_target")!=list||P(sc,"questClearRewardActions")!=expectedRewardChain||P(rewardNext,"m_target")!=expectedRewardChain||(currentOccurrence!=0&&currentOccurrence!=expectedOccurrence)||!List(P(expectedOccurrence,"children"),128).Contains(expectedOuter)||!List(P(expectedOuter,"children"),128).Contains(outerSimple)||!List(P(expectedRewardChain,"children"),128).Contains(simple))throw new IOException("Terminal reward end queue changed");
   if(!TerminalRewardChainEnded(expectedOccurrence)||!TerminalRewardChainEnded(expectedOuter)||!TerminalRewardChainEnded(expectedRewardChain)){VerifySnapshot();return false;}
   if(retired&&(P(expectedTouch,"m_CachedPtr")!=0||P(expectedOverlay,"m_CachedPtr")!=0||P(expectedLabel,"m_CachedPtr")!=0||P(expectedLabel,"panel")!=0)){VerifySnapshot();return false;}
  }
  Object(expectedLabel,"UILabel");if(P(expectedLabel,"m_CachedPtr")!=0){ulong panel=P(expectedLabel,"panel");if(panel!=0&&ReadWidget(expectedLabel,panel)!=null){VerifySnapshot();return false;}}
  VerifySnapshot();return true;
 }
}


