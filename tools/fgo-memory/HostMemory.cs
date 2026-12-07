using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.IO;
using System.IO.Compression;
public static class FgoMemoryProbe {
 [StructLayout(LayoutKind.Sequential)] struct MBI {
  public ulong BaseAddress,AllocationBase; public uint AllocationProtect,PartitionAndPadding;
  public ulong RegionSize; public uint State,Protect,Type,Padding;
 }
 [DllImport("kernel32.dll",SetLastError=true)] static extern IntPtr OpenProcess(uint access,bool inherit,int pid);
 [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
 [DllImport("kernel32.dll",SetLastError=true)] static extern UIntPtr VirtualQueryEx(IntPtr h,UIntPtr p,out MBI m,UIntPtr n);
 [DllImport("kernel32.dll",SetLastError=true)] static extern bool ReadProcessMemory(IntPtr h,UIntPtr p,byte[] b,UIntPtr n,out UIntPtr read);
 public sealed class Region {
  public string Address; public ulong Bytes; public uint Type,Protect;
  public long BytesRead; public int FailedChunks;
  public Dictionary<string,List<string>> Matches=new Dictionary<string,List<string>>();
 }
 public sealed class Candidates {
  public string Encoding="int32-little-endian (hypothesis, not verified HP)";
  public int ObservedValue; public long TotalMatches; public bool Truncated; public long ReadFailures;
  public List<string> Addresses=new List<string>();
 }
 public sealed class ZeroMap {
  public string Address,Path; public ulong ScannedBytes; public long ZeroWords,ReadFailures;
  public string Format="gzip bitset v1: bit i (LSB first) means aligned 4-byte word i was all zero; failed reads are unset";
 }
 public sealed class LayoutCandidate {
  public string HpAddress;public int Hp,MaxHp,NpRaw;public uint[] Words;
 }
 public sealed class OwnerPage {
  public string HostPage;public Dictionary<string,uint[]> Owners=new Dictionary<string,uint[]>();
 }
 public static List<OwnerPage> FindOwnerPages(int pid,List<Region> regions,int scanMb,ulong[] owners) {
  IntPtr h=OpenProcess(0x410,false,pid);
  if(h==IntPtr.Zero)throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try {
   var found=new List<OwnerPage>();var b=new byte[4*1024*1024];
   foreach(var region in regions) {
    ulong address=Convert.ToUInt64(region.Address.Substring(2),16),limit=Math.Min(region.Bytes,(ulong)scanMb*1024*1024);
    for(ulong offset=0;offset<limit;offset+=(ulong)b.Length) {
     int length=(int)Math.Min((ulong)b.Length,limit-offset);UIntPtr n;
     if(!ReadProcessMemory(h,(UIntPtr)(address+offset),b,(UIntPtr)length,out n)||n.ToUInt64()!=(ulong)length)throw new IOException("Owner scan read failed");
     for(int p=0;p+4096<=length;p+=4096){
      ulong type=0;bool ok=true;
      foreach(ulong owner in owners){int at=p+(int)(owner&4095);if(at+176>p+4096){ok=false;break;}
       ulong t=BitConverter.ToUInt64(b,at);
       if(t<0x700000000000UL||t>=0x800000000000UL||(type!=0&&type!=t)||BitConverter.ToUInt64(b,at+8)!=0){ok=false;break;}type=t;
      }
      if(!ok)continue;
      var page=new OwnerPage{HostPage="0x"+(address+offset+(ulong)p).ToString("X")};
      foreach(ulong owner in owners){var words=new uint[44];Buffer.BlockCopy(b,p+(int)(owner&4095),words,0,176);page.Owners["0x"+owner.ToString("X")]=words;}
      found.Add(page);if(found.Count>10000)throw new InvalidDataException("Owner scan ambiguous");
     }
    }
   }
   return found;
  }finally{CloseHandle(h);}
 }
 public static List<LayoutCandidate> Discover(int pid,List<Region> regions,int scanMb) {
  IntPtr h=OpenProcess(0x410,false,pid);
  if(h==IntPtr.Zero)throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try {
   var found=new List<LayoutCandidate>();var b=new byte[4*1024*1024+256];var needle=BitConverter.GetBytes(10000);
   foreach(var region in regions) {
    ulong address=Convert.ToUInt64(region.Address.Substring(2),16),limit=Math.Min(region.Bytes,(ulong)scanMb*1024*1024);
    for(ulong offset=0;offset<limit;offset+=4*1024*1024) {
     int length=(int)Math.Min((ulong)b.Length,limit-offset);UIntPtr n;
     if(!ReadProcessMemory(h,(UIntPtr)(address+offset),b,(UIntPtr)length,out n)||n.ToUInt64()!=(ulong)length)throw new IOException("Discovery read failed");
     int start=40;
     while(start<length-4) {
      int at=b.AsSpan(start,length-start).IndexOf(needle);if(at<0)break;
      int p=start+at-40;start+=at+4;
      if((p&3)!=0||p>=4*1024*1024||p+204>length)continue;
      int hp=BitConverter.ToInt32(b,p),max=BitConverter.ToInt32(b,p+4),np=BitConverter.ToInt32(b,p+32);
      if(hp<0||max<1||max>1000000||np<0||np>30000||BitConverter.ToInt32(b,p+36)!=3||BitConverter.ToInt32(b,p+140)!=hp||BitConverter.ToInt32(b,p+200)!=100)continue;
      ulong hpAddress=address+offset+(ulong)p;
      found.Add(new LayoutCandidate{HpAddress="0x"+hpAddress.ToString("X"),Hp=hp,MaxHp=max,NpRaw=np,Words=Inspect(pid,hpAddress)});
      if(found.Count>500)throw new InvalidDataException("Discovery ambiguous: more than 500 candidate layouts");
     }
    }
   }
   return found;
  }finally{CloseHandle(h);}
 }
 public static int[] ReadBattle(int pid,ulong hpAddress,ulong maxHpAddress,ulong npAddress,ulong mirrorAddress) {
  IntPtr h=OpenProcess(0x410,false,pid);
  if(h==IntPtr.Zero) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try {
   ulong[] addresses={hpAddress,maxHpAddress,npAddress,mirrorAddress};
   var values=new int[4]; var buffer=new byte[4];
   for(int i=0;i<4;i++) {
    UIntPtr n;
    if(!ReadProcessMemory(h,(UIntPtr)addresses[i],buffer,(UIntPtr)4,out n)||n.ToUInt64()!=4)
     throw new IOException("Battle field read failed");
    values[i]=BitConverter.ToInt32(buffer,0);
   }
   return values;
  } finally {CloseHandle(h);}
 }
 public static uint[] Inspect(int pid,ulong hpAddress) {
  IntPtr h=OpenProcess(0x410,false,pid);
  if(h==IntPtr.Zero)throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try {
   var b=new byte[1536]; UIntPtr n;
   if(!ReadProcessMemory(h,(UIntPtr)(hpAddress-512),b,(UIntPtr)b.Length,out n)||n.ToUInt64()!=(ulong)b.Length)throw new IOException("Layout read failed");
   var words=new uint[b.Length/4];Buffer.BlockCopy(b,0,words,0,b.Length);return words;
  } finally {CloseHandle(h);}
 }
 public static Dictionary<string,Candidates> CompareZeros(int pid,int percent,List<ZeroMap> maps) {
  var patterns=new Dictionary<string,int>();
  foreach(int scale in new[]{1,10,100,1000,10000}) patterns["int32 x"+scale]=percent*scale;
  patterns["float32 percent"]=BitConverter.SingleToInt32Bits((float)percent);
  patterns["float32 fraction"]=BitConverter.SingleToInt32Bits(percent/100f);
  var results=new Dictionary<string,Candidates>();
  foreach(var p in patterns) results[p.Key]=new Candidates{Encoding=p.Key+"; zero-to-value hypothesis, not verified NP",ObservedValue=p.Value};
  IntPtr h=OpenProcess(0x410,false,pid);
  if(h==IntPtr.Zero) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try {
   var b=new byte[4*1024*1024];
   foreach(var map in maps) {
    ulong address=Convert.ToUInt64(map.Address.Substring(2),16);
    using(var file=File.OpenRead(map.Path))
    using(var gzip=new GZipStream(file,CompressionMode.Decompress)) {
     for(ulong offset=0;offset<map.ScannedBytes;offset+=(ulong)b.Length) {
      int length=(int)Math.Min((ulong)b.Length,map.ScannedBytes-offset);
      var bits=new byte[(length/4+7)/8]; gzip.ReadExactly(bits); UIntPtr n;
      if(!ReadProcessMemory(h,(UIntPtr)(address+offset),b,(UIntPtr)length,out n)||n.ToUInt64()!=(ulong)length){foreach(var r in results.Values)r.ReadFailures++;continue;}
      foreach(var p in patterns) {
       var needle=BitConverter.GetBytes(p.Value); var r=results[p.Key]; int start=0;
       while(start<=length-4) {
        int at=b.AsSpan(start,length-start).IndexOf(needle); if(at<0)break;
        int hit=start+at; int word=hit/4;
        if((hit&3)==0 && (bits[word/8]&(1<<(word%8)))!=0){r.TotalMatches++;if(r.Addresses.Count<100000)r.Addresses.Add("0x"+(address+offset+(ulong)hit).ToString("X"));else r.Truncated=true;}
        start=hit+1;
       }
      }
     }
     if(gzip.ReadByte()!=-1)throw new InvalidDataException("Unexpected trailing bitmap data");
    }
   }
   return results;
  } finally {CloseHandle(h);}
 }
 public static List<ZeroMap> CaptureZeros(int pid,List<Region> regions,int scanMb,string prefix) {
  IntPtr h=OpenProcess(0x410,false,pid);
  if(h==IntPtr.Zero) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try {
   var maps=new List<ZeroMap>(); var b=new byte[4*1024*1024]; int index=0;
   foreach(var region in regions) {
    ulong address=Convert.ToUInt64(region.Address.Substring(2),16);
    ulong limit=Math.Min(region.Bytes,(ulong)scanMb*1024*1024)&~3UL;
    var map=new ZeroMap{Address=region.Address,ScannedBytes=limit,Path=prefix+"-"+(index++)+".bits.gz"};
    using(var file=new FileStream(map.Path,FileMode.CreateNew,FileAccess.Write))
    using(var gzip=new GZipStream(file,CompressionLevel.Fastest)) {
     for(ulong offset=0;offset<limit;offset+=(ulong)b.Length) {
      int length=(int)Math.Min((ulong)b.Length,limit-offset); UIntPtr n;
      var bits=new byte[(length/4+7)/8];
      if(ReadProcessMemory(h,(UIntPtr)(address+offset),b,(UIntPtr)length,out n) && n.ToUInt64()==(ulong)length) {
       for(int i=0;i<length/4;i++) if(BitConverter.ToInt32(b,i*4)==0){bits[i/8]|=(byte)(1<<(i%8));map.ZeroWords++;}
      } else map.ReadFailures++;
      gzip.Write(bits,0,bits.Length);
     }
    }
    maps.Add(map);
   }
   return maps;
  } finally {CloseHandle(h);}
 }
 public static Candidates ScanValue(int pid,int value,List<Region> regions,int scanMb,string[] previous) {
  IntPtr h=OpenProcess(0x410,false,pid);
  if(h==IntPtr.Zero) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try {
   var r=new Candidates{ObservedValue=value};
   if(previous!=null) {
    var b=new byte[4];
    foreach(var address in previous) {
     ulong a=Convert.ToUInt64(address.Substring(2),16); UIntPtr n;
     if(!ReadProcessMemory(h,(UIntPtr)a,b,(UIntPtr)4,out n) || n.ToUInt64()!=4){r.ReadFailures++;continue;}
     if(BitConverter.ToInt32(b,0)==value){r.TotalMatches++;r.Addresses.Add(address);}
    }
   } else {
    var b=new byte[4*1024*1024]; var needle=BitConverter.GetBytes(value);
    foreach(var region in regions) {
     ulong baseAddress=Convert.ToUInt64(region.Address.Substring(2),16);
     ulong limit=Math.Min(region.Bytes,(ulong)scanMb*1024*1024);
     for(ulong offset=0;offset<limit;offset+=(ulong)b.Length) {
      int size=(int)Math.Min((ulong)b.Length,limit-offset); UIntPtr actual;
      if(!ReadProcessMemory(h,(UIntPtr)(baseAddress+offset),b,(UIntPtr)size,out actual)){r.ReadFailures++;continue;}
      int n=(int)actual.ToUInt64(),start=0;
      while(start<=n-4) {
       int at=b.AsSpan(start,n-start).IndexOf(needle); if(at<0)break;
       int hit=start+at; if((hit&3)==0){r.TotalMatches++;if(r.Addresses.Count<100000)r.Addresses.Add("0x"+(baseAddress+offset+(ulong)hit).ToString("X"));else r.Truncated=true;}
       start=hit+1;
      }
     }
    }
   }
   return r;
  } finally {CloseHandle(h);}
 }
 public static List<Region> Probe(int pid,int scanMb) {
  // Only query and read rights. No write, injection, suspend, or debug attachment.
  IntPtr h=OpenProcess(0x410,false,pid);
  if(h==IntPtr.Zero) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try {
   var found=new List<Region>(); ulong cursor=0;
   var needles=new[]{"Linux version ","com.aniplex.fategrandorder","libil2cpp.so","libunity.so"};
   var buffer=new byte[4*1024*1024+128];
   while(cursor<0x7fffffffffffUL) {
    MBI m; if(VirtualQueryEx(h,(UIntPtr)cursor,out m,(UIntPtr)48)==UIntPtr.Zero) break;
    ulong next=m.BaseAddress+m.RegionSize; if(next<=cursor) break; cursor=next;
    if(m.State!=0x1000 || (m.Protect&0x101)!=0 || m.RegionSize<512UL*1024*1024) continue;
    var r=new Region{Address="0x"+m.BaseAddress.ToString("X"),Bytes=m.RegionSize,Type=m.Type,Protect=m.Protect};
    foreach(var needle in needles) r.Matches[needle]=new List<string>();
    ulong limit=Math.Min(m.RegionSize,(ulong)scanMb*1024*1024);
    for(ulong offset=0;offset<limit;offset+=4*1024*1024) {
     int length=(int)Math.Min((ulong)buffer.Length,limit-offset); UIntPtr actual;
     bool ok=ReadProcessMemory(h,(UIntPtr)(m.BaseAddress+offset),buffer,(UIntPtr)length,out actual);
     int n=(int)actual.ToUInt64(); r.BytesRead+=n; if(!ok) r.FailedChunks++;
     foreach(var needle in needles) {
      var bytes=Encoding.ASCII.GetBytes(needle); int start=0;
      while(start<n && r.Matches[needle].Count<16) {
       int at=buffer.AsSpan(start,n-start).IndexOf(bytes); if(at<0) break;
       r.Matches[needle].Add("0x"+(m.BaseAddress+offset+(ulong)(start+at)).ToString("X")); start+=at+bytes.Length;
      }
     }
    }
    found.Add(r);
   }
   return found;
  } finally {CloseHandle(h);}
 }
}
