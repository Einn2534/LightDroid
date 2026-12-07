using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;

// Read-only x86_64 guest paging investigation. No guest or host memory writes.
public static class FgoGuestMemory {
 [DllImport("kernel32.dll",SetLastError=true)] static extern IntPtr OpenProcess(uint access,bool inherit,int pid);
 [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
 [DllImport("kernel32.dll",SetLastError=true)] static extern bool ReadProcessMemory(IntPtr h,UIntPtr p,byte[] b,UIntPtr n,out UIntPtr read);
 const ulong Mask=0x000ffffffffff000UL;
 const ulong LowRam=0xc0000000UL, Hole=0x40000000UL;
 const ulong FourGiB=0x100000000UL, SixGiB=0x180000000UL;
 public sealed class PagingRoot {
  public ulong RamHost,RootPhysical,OwnerVirtual,OwnerHost;
  // Older saved 4 GiB roots omit this field. New discoveries record the live size.
  public ulong RamBytes=FourGiB;
  public int PrefixBytes;
 }
 public sealed class FieldSpec {public string Name,NameError;public int Offset;public ulong Type,NamePointer;}
 public sealed class ClassSpec {public string Name,Namespace;public ulong Address,Parent,StaticFields;public uint InstanceSize;public List<FieldSpec> Fields=new List<FieldSpec>();}
 public static ClassSpec DescribeClass(int pid,PagingRoot root,ulong address,bool allowMissingTypeNames=false)=>DescribeClass((a,n)=>ReadVirtual(pid,root,a,n),address,allowMissingTypeNames);
 public static ClassSpec DescribeClass(Func<ulong,int,byte[]> read,ulong address,bool allowMissingTypeNames=false,Func<ulong,string> readMetadataName=null) {
  string Name(ulong p)=>readMetadataName==null?ReadString(read,p):readMetadataName(p);
  var b=read(address,312);
  var info=new ClassSpec{Address=address,Parent=BitConverter.ToUInt64(b,88),StaticFields=BitConverter.ToUInt64(b,184),InstanceSize=BitConverter.ToUInt32(b,248)};
  try{info.Name=Name(BitConverter.ToUInt64(b,16));}catch(IOException){if(!allowMissingTypeNames)throw;}
  try{info.Namespace=Name(BitConverter.ToUInt64(b,24));}catch(IOException){if(!allowMissingTypeNames)throw;}
  ulong fields=BitConverter.ToUInt64(b,128);
  if(fields==0)return info;
  int fieldCount=BitConverter.ToUInt16(b,292);if(fieldCount>2048)throw new IOException("Unrecognized IL2CPP field count");
  for(int i=0;i<fieldCount;i++) {
   var f=read(fields+(ulong)i*32,32);
   if(BitConverter.ToUInt64(f,16)!=address)throw new IOException("IL2CPP field parent mismatch");
   var field=new FieldSpec{NamePointer=BitConverter.ToUInt64(f,0),Type=BitConverter.ToUInt64(f,8),Offset=BitConverter.ToInt32(f,24)};
   // A supplied resolver already handles permitted missing names. Its rejected
   // catalog/live mismatch must not be softened into a restorable missing name.
   try{field.Name=Name(field.NamePointer);}catch(IOException ex) when(readMetadataName==null){field.NameError=ex.Message;}
   info.Fields.Add(field);
  }
  return info;
 }
 public static string ReadString(int pid,PagingRoot root,ulong address)=>ReadString((a,n)=>ReadVirtual(pid,root,a,n),address);
 public static string ReadString(Func<ulong,int,byte[]> read,ulong address) {
  if(address==0)return "";var bytes=new List<byte>();
  while(bytes.Count<512){ulong p=address+(ulong)bytes.Count;int size=Math.Min(64,4096-(int)(p&4095));var b=read(p,size);int end=Array.IndexOf(b,(byte)0);if(end>=0){bytes.AddRange(b.AsSpan(0,end).ToArray());return System.Text.Encoding.UTF8.GetString(bytes.ToArray());}bytes.AddRange(b);}
  throw new IOException("Metadata string too long");
 }
 static ulong ToPhysical(ulong offset)=>offset<LowRam?offset:offset+Hole;
 static ulong ToOffset(ulong physical)=>physical<LowRam?physical:physical>=0x100000000UL?physical-Hole:ulong.MaxValue;
 static byte[] Read(IntPtr h,ulong host,int size) {
  var b=new byte[size];UIntPtr n;
  if(!ReadProcessMemory(h,(UIntPtr)host,b,(UIntPtr)size,out n)||n.ToUInt64()!=(ulong)size)throw new IOException("Guest backing read failed");
  return b;
 }
 public static ulong[] FindClassPages(int pid,ulong regionBase,ulong regionBytes,ulong classAddress) {
  IntPtr h=OpenProcess(0x410,false,pid);if(h==IntPtr.Zero)throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try {
   var pages=new List<ulong>();int at=(int)(classAddress&4095);
   for(ulong offset=0;offset<regionBytes;offset+=4*1024*1024) {
    int size=(int)Math.Min(4*1024*1024UL,regionBytes-offset);var b=Read(h,regionBase+offset,size);
    for(int p=0;p+at+128<=size;p+=4096)if(BitConverter.ToUInt64(b,p+at+64)==classAddress&&BitConverter.ToUInt64(b,p+at+72)==classAddress&&BitConverter.ToUInt64(b,p+at+120)==classAddress){pages.Add(regionBase+offset+(ulong)p);if(pages.Count>256)throw new IOException("Class page search is ambiguous");}
   }
   return pages.ToArray();
  }finally{CloseHandle(h);}
 }
 public static List<PagingRoot> FindRoots(int pid,ulong regionBase,ulong regionBytes,ulong ownerVirtual,ulong[] candidateHostPages) {
  ulong ramBytes=regionBytes>=SixGiB&&regionBytes<=SixGiB+65536?SixGiB:
   regionBytes>=FourGiB&&regionBytes<=FourGiB+65536?FourGiB:
   throw new IOException("Unsupported guest RAM mapping size");
  IntPtr h=OpenProcess(0x410,false,pid);if(h==IntPtr.Zero)throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try {
   var sets=new Dictionary<int,HashSet<ulong>>();
   for(int prefix=0;prefix<=65536;prefix+=4096) {
    var set=new HashSet<ulong>();foreach(var host in candidateHostPages)if(host>=regionBase+(ulong)prefix&&host-regionBase-(ulong)prefix<ramBytes)set.Add(ToPhysical(host-regionBase-(ulong)prefix));
    sets[prefix]=set;
   }
   for(int level=0;level<4;level++) {
    int shift=12+9*level,index=(int)((ownerVirtual>>shift)&511);
    var next=new Dictionary<int,HashSet<ulong>>();foreach(var prefix in sets.Keys)next[prefix]=new HashSet<ulong>();
    for(ulong off=0;off<regionBytes;off+=4*1024*1024) {
     int len=(int)Math.Min(4*1024*1024UL,regionBytes-off);var b=Read(h,regionBase+off,len);
     for(int p=0;p+4096<=len;p+=4096) {
      ulong entry=BitConverter.ToUInt64(b,p+index*8),frame=entry&Mask;
      if((entry&5)!=5 || (level>0&&(entry&128)!=0) || frame==0)continue;
      foreach(var pair in sets)if(pair.Value.Contains(frame)){
       ulong pageOff=off+(ulong)p;if(pageOff<(ulong)pair.Key||pageOff-(ulong)pair.Key>=ramBytes)continue;
       next[pair.Key].Add(ToPhysical(pageOff-(ulong)pair.Key));
      }
     }
    }
    sets=next;
   }
   var roots=new List<PagingRoot>();
   foreach(var pair in sets)foreach(var physical in pair.Value){
    var root=new PagingRoot{RamHost=regionBase+(ulong)pair.Key,RamBytes=ramBytes,PrefixBytes=pair.Key,RootPhysical=physical,OwnerVirtual=ownerVirtual};
    try {root.OwnerHost=Translate(h,root,ownerVirtual);roots.Add(root);}catch(IOException){}
   }
   return roots;
  }finally{CloseHandle(h);}
 }
 static ulong Translate(IntPtr h,PagingRoot root,ulong virtualAddress) {
  ulong table=root.RootPhysical;
  for(int shift=39;shift>=12;shift-=9) {
   ulong offset=ToOffset(table);if(offset>=root.RamBytes)throw new IOException("Guest page table outside RAM");
   ulong e=BitConverter.ToUInt64(Read(h,root.RamHost+offset+((virtualAddress>>shift)&511)*8,8),0);
   if((e&1)==0)throw new IOException("Guest page not present");
   if(shift>12&&(e&128)!=0){ulong hugeMask=(1UL<<shift)-1;ulong phys=(e&Mask&~hugeMask)+(virtualAddress&hugeMask);offset=ToOffset(phys);if(offset>=root.RamBytes)throw new IOException("Huge page outside RAM");return root.RamHost+offset;}
   table=e&Mask;
  }
  ulong frameOffset=ToOffset(table);if(frameOffset>=root.RamBytes)throw new IOException("Guest page outside RAM");return root.RamHost+frameOffset+(virtualAddress&4095);
 }
 public static byte[] ReadVirtual(int pid,PagingRoot root,ulong address,int length) {
  if(length<1||length>65536)throw new ArgumentOutOfRangeException(nameof(length));
  if(address<4096||address>=0x800000000000UL||(ulong)length>0x800000000000UL-address)throw new IOException("Pointer outside supported user address space");
  IntPtr h=OpenProcess(0x410,false,pid);if(h==IntPtr.Zero)throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try {
   var result=new byte[length];int copied=0;
   while(copied<length){int size=Math.Min(length-copied,4096-(int)((address+(ulong)copied)&4095));var b=Read(h,Translate(h,root,address+(ulong)copied),size);Buffer.BlockCopy(b,0,result,copied,size);copied+=size;}
   return result;
  }finally{CloseHandle(h);}
 }
 // One handle per bounded automation run. Page tables and values are always read live.
 public sealed class ReadSession : IDisposable {
  IntPtr handle;readonly PagingRoot root;
  public long VirtualReads {get;private set;}
  public ReadSession(int pid,PagingRoot root){this.root=root;handle=OpenProcess(0x410,false,pid);if(handle==IntPtr.Zero)throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());}
  public byte[] ReadVirtual(ulong address,int length){
   if(handle==IntPtr.Zero)throw new ObjectDisposedException(nameof(ReadSession));
   if(length<1||length>65536)throw new ArgumentOutOfRangeException(nameof(length));
   if(address<4096||address>=0x800000000000UL||(ulong)length>0x800000000000UL-address)throw new IOException("Pointer outside supported user address space");
   VirtualReads++;var result=new byte[length];int copied=0;
   while(copied<length){int size=Math.Min(length-copied,4096-(int)((address+(ulong)copied)&4095));var b=Read(handle,Translate(handle,root,address+(ulong)copied),size);Buffer.BlockCopy(b,0,result,copied,size);copied+=size;}
   return result;
  }
  public void Dispose(){if(handle!=IntPtr.Zero){CloseHandle(handle);handle=IntPtr.Zero;}}
 }
}
