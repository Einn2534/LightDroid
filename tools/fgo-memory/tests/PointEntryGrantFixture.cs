using System;
using System.Collections.Generic;
using System.IO;
using System.Reflection;
public static class PointEntryGrantFixture {
 public static void Run(string scenario){
  bool np=scenario.StartsWith("np-");if(np)scenario=scenario.Substring(3);
  var mem=new Dictionary<ulong,byte>();var types=new Dictionary<ulong,FgoGuestMemory.ClassSpec>();
  void Put(ulong a,byte[] bytes){for(int i=0;i<bytes.Length;i++)mem[a+(ulong)i]=bytes[i];}
  void U(ulong a,ulong v)=>Put(a,BitConverter.GetBytes(v));void I(ulong a,int v)=>Put(a,BitConverter.GetBytes(v));
  byte[] Read(ulong a,int n){var b=new byte[n];for(int i=0;i<n;i++)mem.TryGetValue(a+(ulong)i,out b[i]);return b;}
  FgoGuestMemory.ClassSpec Type(ulong a,string name,params string[] fields){var t=new FgoGuestMemory.ClassSpec{Address=a,Name=name};for(int i=0;i<fields.Length;i++)t.Fields.Add(new FgoGuestMemory.FieldSpec{Name=fields[i],Offset=16+i*8});types[a]=t;return t;}
  var at=Type(0x10000,"ServantRewardAction","mServantId","mSvtType","servantNum","mIsDoneLoad","mIsPlayReq","isPlayFinish","isSkip","mIsCommandCode","mEndAct");
  var lt=Type(0x11000,"ScrTerminalListTop","questRewardServantAction");var st=Type(0x12000,"StateTouchWait","isWaitCloseDialog");
  var ct=Type(0x13000,"Action","m_target");var tt=Type(0x14000,"<>c__DisplayClass291_0","<>4__this","playEndAction");
  const ulong action=0x20000,list=0x21000,state=0x22000,callback=0x23000,target=0x24000;
  U(action,at.Address);U(list,lt.Address);U(state,st.Address);U(callback,ct.Address);U(target,tt.Address);
  I(action+16,705500);I(action+24,1);I(action+32,1);Put(action+40,new byte[]{1});U(action+80,callback);U(list+16,action);U(callback+16,target);U(target+16,list);U(target+24,0x25000);
  if(np){I(action+16,705501);I(action+24,12);Put(state+16,new byte[]{1});}
  switch(scenario){
   case "valid-secondary":I(action+16,9809910);I(action+24,6);break;
   case "valid-raid-finale":I(action+16,9809900);I(action+24,6);break;
   case "secondary-kind":I(action+16,9809910);I(action+24,1);break;
   case "action-type":at.Name="Other";break;case "list-type":lt.Name="Other";break;case "state-type":st.Name="StateEnd";break;case "delegate-type":ct.Name="Other";break;case "closure-type":tt.Name="Other";break;
   case "slot":U(list+16,action+8);break;case "wait-dialog":Put(state+16,new byte[]{1});break;case "servant":I(action+16,np?705502:705501);break;case "kind":I(action+24,2);break;case "count":I(action+32,2);break;
   case "loading":Put(action+40,new byte[]{0});break;case "play-request":Put(action+48,new byte[]{1});break;case "finished":Put(action+56,new byte[]{1});break;case "skip":Put(action+64,new byte[]{1});break;case "command-code":Put(action+72,new byte[]{1});break;
   case "no-callback":U(action+80,0);break;case "owner":U(target+16,list+8);break;case "no-return":U(target+24,0);break;
  }
  var r=new FgoFlowReader(Read,a=>types.TryGetValue(a,out var t)?t:throw new IOException("Unknown grant fixture type"),0,0,0);
  try{typeof(FgoFlowReader).GetMethod(np?"ValidatePointNpRewardAction":"ValidatePointEntryGrantAction",BindingFlags.NonPublic|BindingFlags.Instance).Invoke(r,new object[]{action,list,state});}
  catch(TargetInvocationException e){throw e.InnerException??e;}
 }
}
