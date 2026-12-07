using System;
using System.Collections.Generic;
using System.IO;
using System.Reflection;
public static class PointMapIdleFixture {
 public static void Run(string scenario){
  var mem=new Dictionary<ulong,byte>();var types=new Dictionary<ulong,FgoGuestMemory.ClassSpec>();
  void Put(ulong a,byte[] bytes){for(int i=0;i<bytes.Length;i++)mem[a+(ulong)i]=bytes[i];}
  void U(ulong a,ulong value)=>Put(a,BitConverter.GetBytes(value));
  void I(ulong a,int value)=>Put(a,BitConverter.GetBytes(value));
  byte[] Read(ulong a,int n){var b=new byte[n];for(int i=0;i<n;i++)mem.TryGetValue(a+(ulong)i,out b[i]);return b;}
  FgoGuestMemory.ClassSpec Type(ulong address,string name,params string[] fields){var t=new FgoGuestMemory.ClassSpec{Address=address,Name=name,InstanceSize=32};for(int i=0;i<fields.Length;i++)t.Fields.Add(new FgoGuestMemory.FieldSpec{Name=fields[i],Offset=16+i*8});types[address]=t;return t;}
  var mapType=Type(0x10000,"ScrTerminalMap","isRaidMap","<EventBoardGameObj>k__BackingField","eventSpotMoveManager","eventMapGimmickMoveManager");
  var spotType=Type(0x11000,"EventSpotMoveManager","eventSpotMoveDataList");var gimmickType=Type(0x12000,"EventMapGimmickMoveManager","eventMapGimmickMoveDataList");
  var listType=Type(0x13000,"List`1","_size","_items");var arrayType=Type(0x14000,"Object[]");
  const ulong map=0x20000,spot=0x21000,gimmick=0x22000,l1=0x23000,l2=0x24000,array=0x25000;
  U(map,mapType.Address);Put(map+16,new byte[]{1});U(map+32,spot);U(map+40,gimmick);U(spot,spotType.Address);U(gimmick,gimmickType.Address);U(spot+16,l1);U(gimmick+16,l2);
  U(l1,listType.Address);U(l2,listType.Address);U(l1+24,array);U(l2+24,array);U(array,arrayType.Address);U(array+24,1);U(array+32,0x26000);
  var snapshot=new FgoFlowReader.EventMap{WarId=9208,EventId=80639,MapId=9208};
  switch(scenario){
   case "war":snapshot.WarId++;break;case "event":snapshot.EventId++;break;case "map":snapshot.MapId=9210;break;case "second-valid":snapshot.MapId=9209;break;
   case "not-raid":Put(map+16,new byte[]{0});break;case "board-game":U(map+24,0x26000);break;
   case "spot-type":spotType.Name="Other";break;case "gimmick-type":gimmickType.Name="Other";break;
   case "spot-moving":I(l1+16,1);break;case "gimmick-moving":I(l2+16,1);break;
   case "null-manager":U(map+32,0);break;case "null-list":U(spot+16,0);break;
   case "bad-list-type":listType.Name="Other";break;case "bad-array":arrayType.Name="Other";break;
   case "negative-count":I(l1+16,-1);break;case "too-many":I(l1+16,257);break;
  }
  var r=new FgoFlowReader(Read,a=>types.TryGetValue(a,out var t)?t:throw new IOException("Unknown test type"),0,0,0);
  try{typeof(FgoFlowReader).GetMethod("ValidatePointEventMapIdle",BindingFlags.NonPublic|BindingFlags.Instance).Invoke(r,new object[]{map,snapshot});}
  catch(TargetInvocationException e){throw e.InnerException??e;}
 }
}
