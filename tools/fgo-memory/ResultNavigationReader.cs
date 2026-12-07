using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

public sealed partial class FgoBattleReader {
 public sealed class ResultNavigation {
  public string Status="waiting",Environment,DataAddress,BattlePhase,ResultWindow,PayloadAddress,ScreenState,Screen,NextSprite,Reason,InputKey,DialogWindow;
  public uint BattleId;
  public bool AwaitingTouch,NextAvailable,BondUpAvailable,LevelUpAvailable,TouchVisible,TouchCallbackAttached,TouchClicked;
  public string TouchSprite;
  public int BondIndex=-1,BondServantIndex=-1;
  public string BondOwner;
 }
 public ResultNavigation ReadResultNavigation(ulong env){
  var observed=new Dictionary<(ulong,int),byte[]>();
  byte[] Capture(ulong a,int n){var b=Read(a,n);var key=(a,n);if(observed.TryGetValue(key,out var old)&&!old.SequenceEqual(b))throw new IOException("Result navigation changed");observed[key]=b;return b;}
  var result=new FgoBattleReader(Capture,describe).ReadResultNavigationOnce(env);
  foreach(var p in observed)if(!p.Value.SequenceEqual(Read(p.Key.Item1,p.Key.Item2)))throw new IOException("Result navigation changed during read");return result;
 }
 ResultNavigation ReadResultNavigationOnce(ulong env){
  var ec=Object(env,"BattleFieldEnvironmentData");var data=Pointer(env,ec,"<Data>k__BackingField");var dc=Object(data,"BattleData");
  var logic=Pointer(env,ec,"<Logic>k__BackingField");var lc=Object(logic,"BattleLogic");var perf=Pointer(env,ec,"<Perf>k__BackingField");var pc=Object(perf,"BattlePerformance");
  if(Native(data,dc)==0||Native(logic,lc)==0||Native(perf,pc)==0||Pointer(data,dc,"<FieldEnvData>k__BackingField")!=env||Pointer(logic,lc,"data")!=data||Pointer(perf,pc,"data")!=data)throw new IOException("Result battle owner is no longer live");
  var result=new ResultNavigation{Environment=Hex(env),DataAddress=Hex(data),BattlePhase=Phase(data,dc)};
  if(result.BattlePhase!="ShowResult"||!Flag(perf,pc,"isReadyResultWindow"))return result;
  var window=Pointer(perf,pc,"resultwindow");var wc=Object(window,"BattleResultComponent");if(ResultNative(window,wc)==0)throw new IOException("Destroyed result window");
  result.ResultWindow=Hex(window);result.ScreenState=ResultPhase(window,wc);
  var payload=Pointer(window,wc,"battleResult");
  // Loading/teardown can temporarily clear the payload. Expose the current state
  // for diagnostics, but never authorize input without the live battle identity.
  if(payload==0){result.Reason="Result data is not available";return result;}
  var rc=Object(payload,"resultData");
  result.Status="matched";result.PayloadAddress=Hex(payload);result.BattleId=unchecked((uint)Integer(payload,rc,"battleId"));result.InputKey=result.ScreenState;
  string field=null,type=null;
  switch(result.ScreenState){
   case "action_BondUp":result.Screen="bond-level-up";field="bondsResult";type="BattleResultBondsComponent";result.BondUpAvailable=true;break;
   case "TouchWait_Bonds":result.Screen="bonds";field="bondsResult";type="BattleResultBondsComponent";result.AwaitingTouch=true;break;
   case "TouchWait_Exp":result.Screen="experience";field="expResult";type="BattleResultExpComponent";result.AwaitingTouch=true;break;
   // Verified result FSM: twait --TOUCH_ALL--> close_masterup;
   // wait_masterup is a timed animation state, not an input state.
   case "twait":result.Screen="master-level-up";field="expResult";type="BattleResultExpComponent";break;
   case "Open_Eqlevelup":result.Screen="mystic-code-level-up";field="expResult";type="BattleResultExpComponent";break;
   case "wait_touchitem":result.Screen="items";field="itemResult";type="BattleResultItemComponent";break;
   case "showEq":{
    result.Screen="equipment-reward";
    var front=Pointer(window,wc,"obj_fronttouch");var gc=Object(front,"GameObject");
    if(ResultNative(front,gc)==0)throw new IOException("Destroyed result touch surface");
    var touch=Pointer(window,wc,"screenTouch");var tc=Object(touch,"ScreenTouchInformationComponent");
    if(ResultNative(touch,tc)==0)throw new IOException("Destroyed result touch owner");
    var overlay=Pointer(touch,tc,"overSp");var sc=Object(overlay,"UISprite");
    if(ResultNative(overlay,sc)==0)throw new IOException("Destroyed result touch overlay");
    result.TouchSprite=ResultString(Pointer(overlay,sc,"mSpriteName"));
    result.TouchVisible=Flag(overlay,sc,"mIsVisibleByAlpha")&&Flag(overlay,sc,"mIsVisibleByPanel");
    result.TouchCallbackAttached=Pointer(touch,tc,"callbackFunc")!=0;
    result.TouchClicked=Flag(touch,tc,"isOnClick");
    // This reward is advanced by the result FSM's full-screen touch surface.
    // The informational overlay sprite can be alpha-hidden while the prompt is drawn.
    result.AwaitingTouch=result.TouchSprite=="img_txt_touchscreen"&&!result.TouchClicked;
    return result;
   }
   default:result.Screen="other";return result;
  }
  var child=Pointer(window,wc,field);var cc=Object(child,type);if(ResultNative(child,cc)==0||Pointer(child,cc,"parentComp")!=window)throw new IOException("Result screen belongs to another window");
  if(result.BondUpAvailable){
   result.BondIndex=Integer(child,cc,"showIndex");
   if(result.BondIndex<0||result.BondIndex>63)throw new IOException("Invalid bond notification index");
   // showIndex restarts at zero for each servant. Bind the notification to
   // the current owned icon as well as its per-servant reward index.
   var icons=References(Pointer(child,cc,"collects"),"BattleResultBondsIconComponent[]",6);
   var icon=Pointer(child,cc,"openCollect");
   // colIndex already points to the next icon while this dialog is open.
   // openCollect is the live displayed owner; resolve its unique list entry.
   result.BondServantIndex=Array.IndexOf(icons,icon);
   if(result.BondServantIndex<0||icons.Count(a=>a==icon)!=1)throw new IOException("Bond notification belongs to another servant");
   var ic=Object(icon,"BattleResultBondsIconComponent");
   if(ResultNative(icon,ic)==0||!Flag(icon,ic,"isUse"))throw new IOException("Bond notification icon is not live");
   result.BondOwner=Hex(icon);
   result.InputKey=result.ScreenState+"/"+result.BondServantIndex+"/"+result.BondIndex+"/"+result.BondOwner;
  }
  if(result.Screen=="master-level-up"||result.Screen=="mystic-code-level-up"){
   bool master=result.Screen=="master-level-up";
   var dialog=Pointer(child,cc,master?"masterupwindow":"equipupwindow");var dialogClass=Object(dialog,"BattleWindowComponent");
   if(ResultNative(dialog,dialogClass)==0)throw new IOException("Destroyed level-up window");
   result.DialogWindow=Hex(dialog);
   var sprite=Pointer(child,cc,master?"masterLevelwindowSprite":"eqLevelwindowSprite");var spriteClass=Object(sprite,"UISprite");
   if(ResultNative(sprite,spriteClass)==0)throw new IOException("Destroyed level-up panel");
   result.LevelUpAvailable=Flag(sprite,spriteClass,"mIsVisibleByAlpha")&&Flag(sprite,spriteClass,"mIsVisibleByPanel");
  }
  if(result.Screen=="items"){
   var sprite=Pointer(window,wc,"nextButtonSpr");var sc=Object(sprite,"UISprite");
   if(ResultNative(sprite,sc)==0)throw new IOException("Next button destroyed");
   result.NextSprite=ResultString(Pointer(sprite,sc,"mSpriteName"));
   result.NextAvailable=result.NextSprite=="btn_bg_01"&&Flag(sprite,sc,"mIsVisibleByAlpha")&&Flag(sprite,sc,"mIsVisibleByPanel");
  }
  return result;
 }
}
