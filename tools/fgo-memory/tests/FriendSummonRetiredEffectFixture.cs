using System;
using System.Collections.Generic;
using System.IO;
using System.Reflection;
using System.Text;
public static class FriendSummonRetiredEffectFixture {
 public static FgoFlowReader.FriendSummonEffect Read(string scenario){
  var memory=new Dictionary<ulong,byte>();var types=new Dictionary<ulong,FgoGuestMemory.ClassSpec>();
  void Put(ulong a,byte[] b){for(int i=0;i<b.Length;i++)memory[a+(ulong)i]=b[i];}
  void U(ulong a,ulong v)=>Put(a,BitConverter.GetBytes(v));
  FgoGuestMemory.ClassSpec Type(ulong a,string name,params string[] fields){var t=new FgoGuestMemory.ClassSpec{Address=a,Name=name};for(int i=0;i<fields.Length;i++)t.Fields.Add(new FgoGuestMemory.FieldSpec{Name=fields[i],Offset=16+i*8});types[a]=t;return t;}
  var controlType=Type(0x10000,"SummonControl","summonComp","fsm","isResult");
  var effectType=Type(0x11000,"SummonEffectComponent","m_CachedPtr");
  var makerType=Type(0x12000,"PlayMakerFSM","m_CachedPtr","fsm");var fsmType=Type(0x13000,"Fsm","owner","activeStateName");var stringType=Type(0x14000,"String");
  const ulong c=0x20000,e=0x21000,m=0x22000,f=0x23000,s=0x24000;
  U(c,controlType.Address);U(c+16,e);U(c+24,m);U(e,effectType.Address);U(e+16,0);
  U(m,makerType.Address);U(m+16,0x700000010000UL);U(m+24,f);U(f,fsmType.Address);U(f+16,m);U(f+24,s);U(s,stringType.Address);
  string phase=scenario=="active"?"Execute_SummonEffect":"WaitSceneAction";
  Put(s+16,BitConverter.GetBytes(phase.Length));Put(s+20,Encoding.Unicode.GetBytes(phase));
  if(scenario=="result")Put(c+32,new byte[]{1});if(scenario=="foreign-type")effectType.Name="Other";if(scenario=="missing")U(c+16,0);
  byte[] ReadBytes(ulong a,int n){var b=new byte[n];for(int i=0;i<n;i++)memory.TryGetValue(a+(ulong)i,out b[i]);return b;}
  var reader=new FgoFlowReader(ReadBytes,a=>types.TryGetValue(a,out var t)?t:throw new IOException("Unknown fixture type"),0,0,0);
  try{return (FgoFlowReader.FriendSummonEffect)typeof(FgoFlowReader).GetMethod("ReadFriendSummonEffect",BindingFlags.Instance|BindingFlags.NonPublic).Invoke(reader,new object[]{c});}
  catch(TargetInvocationException ex){throw ex.InnerException;}
 }
}
