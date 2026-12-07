using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;

// Reads only the registered emulator's RAM, looking for IL2CPP self references.
public static class FgoRuntimeDiscovery {
 [DllImport("kernel32.dll",SetLastError=true)] static extern IntPtr OpenProcess(uint access,bool inherit,int pid);
 [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
 [DllImport("kernel32.dll",SetLastError=true)] static extern bool ReadProcessMemory(IntPtr h,UIntPtr p,byte[] b,UIntPtr n,out UIntPtr read);
 public sealed class ClassCandidate { public ulong Address,HostAddress,NamePointer; public uint InstanceSize; }
 public sealed class SupportContext {public FgoGuestMemory.PagingRoot Root;public ulong ManagerClass;public ulong[] Managers;public ClassCandidate ManagerCandidate;}
 static FgoMemoryProbe.Region[] GuestRegions(int pid){
  var regions=FgoMemoryProbe.Probe(pid,1).Where(r=>
   (r.Bytes>=0x100000000UL&&r.Bytes<=0x100010000UL)||
   (r.Bytes>=0x180000000UL&&r.Bytes<=0x180010000UL)).ToArray();
  if(regions.Length!=1)throw new IOException("Expected one supported guest RAM region");return regions;
 }
 public static ulong[] SupportManagers(int pid,FgoGuestMemory.PagingRoot root,ulong managerClass){
  var regions=GuestRegions(pid);var hosts=Objects(pid,regions,new[]{managerClass});
  return VirtualAddresses(pid,root,hosts).Values.SelectMany(x=>x).Distinct().ToArray();
 }
 public static SupportContext DiscoverSupport(int pid,Func<ClassCandidate[],ClassCandidate[]> selectCandidates=null,Func<FgoGuestMemory.PagingRoot,ulong,FgoGuestMemory.ClassSpec> describeClass=null){
  var regions=GuestRegions(pid);var candidates=Classes(pid,regions);
  var selected=selectCandidates==null?candidates.GroupBy(x=>x.HostAddress&~4095UL).Select(g=>g.First()).Take(12).ToArray():selectCandidates(candidates);
  foreach(var candidate in selected){
   var region=regions.Single(r=>{ulong a=Convert.ToUInt64(r.Address.Substring(2),16);return candidate.HostAddress>=a&&candidate.HostAddress<a+r.Bytes;});
   var roots=FgoGuestMemory.FindRoots(pid,Convert.ToUInt64(region.Address.Substring(2),16),region.Bytes,candidate.Address,new[]{candidate.HostAddress&~4095UL});
   if(roots.Count>16)continue;
   var contexts=new List<SupportContext>();
   foreach(var root in roots){
    FgoGuestMemory.ClassSpec[] named;
    if(describeClass==null)named=NamedClasses(pid,root,candidates.Select(x=>x.Address).ToArray(),"^FollowerSelectItemListViewManager$");
    else {try{var c=describeClass(root,candidate.Address);named=c.Name=="FollowerSelectItemListViewManager"?new[]{c}:System.Array.Empty<FgoGuestMemory.ClassSpec>();}catch(IOException){continue;}}
    if(named.Length!=1)continue;contexts.Add(new SupportContext{Root=root,ManagerClass=named[0].Address});
   }
   if(contexts.Count>1)throw new IOException("Support address space is ambiguous");
   if(contexts.Count==1){var context=contexts[0];context.Managers=SupportManagers(pid,context.Root,context.ManagerClass);return context;}
  }
  throw new IOException("Could not reconstruct the support address space");
 }
 // Metadata catalogs can identify several old/new mappings in physical RAM.
 // Keep every physical copy until its paging root and live class are verified.
 public static ClassCandidate[] SupportClassCopies(int pid)=>ClassCopies(pid,GuestRegions(pid));
 public static SupportContext DiscoverSupport(int pid,ClassCandidate[] selected,Func<FgoGuestMemory.PagingRoot,ClassCandidate,FgoGuestMemory.ClassSpec> describeClass){
  var regions=GuestRegions(pid);
  var context=SelectSupportContext(selected,candidate=>{
   var region=regions.Single(r=>{ulong a=Convert.ToUInt64(r.Address.Substring(2),16);return candidate.HostAddress>=a&&candidate.HostAddress<a+r.Bytes;});
   return FgoGuestMemory.FindRoots(pid,Convert.ToUInt64(region.Address.Substring(2),16),region.Bytes,candidate.Address,new[]{candidate.HostAddress&~4095UL}).ToArray();
  },describeClass);
  context.Managers=SupportManagers(pid,context.Root,context.ManagerClass);return context;
 }
 // Delegate entry point tests stale mappings, scan order and real ambiguity
 // without opening a process or sending game input.
 public static SupportContext SelectSupportContext(ClassCandidate[] selected,Func<ClassCandidate,FgoGuestMemory.PagingRoot[]> findRoots,Func<FgoGuestMemory.PagingRoot,ClassCandidate,FgoGuestMemory.ClassSpec> describeClass){
  var contexts=new Dictionary<(ulong,ulong,ulong,ulong),SupportContext>();
  var checkedCopies=new HashSet<(ulong,ulong,ulong,ulong,ulong,uint)>();
  foreach(var candidate in selected){
   var roots=findRoots(candidate);if(roots.Length>16)continue;
   foreach(var root in roots){
    if(!checkedCopies.Add((root.RamHost,root.RamBytes,root.RootPhysical,candidate.Address,candidate.NamePointer,candidate.InstanceSize)))continue;
    FgoGuestMemory.ClassSpec named;try{named=describeClass(root,candidate);}catch(IOException){continue;}
    if(named.Name!="FollowerSelectItemListViewManager"||named.Address!=candidate.Address||named.InstanceSize!=candidate.InstanceSize)continue;
    var key=(root.RamHost,root.RamBytes,root.RootPhysical,named.Address);
    contexts[key]=new SupportContext{Root=root,ManagerClass=named.Address,ManagerCandidate=candidate};
   }
  }
  if(contexts.Count>1)throw new IOException("Support address space is ambiguous");
  if(contexts.Count==0)throw new IOException("Could not reconstruct the support address space");
  return contexts.Values.Single();
 }
 static bool Pointer(ulong p)=>p>=0x700000000000UL&&p<0x800000000000UL&&(p&7)==0;
 static byte[] Read(IntPtr h,ulong a,int n){var b=new byte[n];if(!ReadProcessMemory(h,(UIntPtr)a,b,(UIntPtr)n,out var actual)||actual.ToUInt64()!=(ulong)n)throw new IOException("Runtime discovery RAM read failed");return b;}
 public static ClassCandidate[] Classes(int pid,FgoMemoryProbe.Region[] regions)=>ClassCopies(pid,regions).GroupBy(c=>c.Address).Select(g=>g.Last()).ToArray();
 // Only inspect the portion of a header contained in its physical page.
 // The remaining virtual page can live anywhere in the guest RAM mapping.
 public static ClassCandidate PhysicalClassHeader(byte[] b,int p,ulong host){
  int remaining=4096-(int)(host&4095);
  if(p<0||remaining<80||p+80>b.Length)return null;
  ulong self=BitConverter.ToUInt64(b,p+64),name=BitConverter.ToUInt64(b,p+16);
  if(!Pointer(self)||BitConverter.ToUInt64(b,p+72)!=self||(self&4095)!=(host&4095)||name<0x700000000000UL||name>=0x800000000000UL)return null;
  uint size=0;
  if(remaining>=312){
   if(p+312>b.Length||BitConverter.ToUInt64(b,p+120)!=self)return null;
   size=BitConverter.ToUInt32(b,p+248);
   if(size<16||size>1048576||BitConverter.ToUInt16(b,p+292)>2048)return null;
  }
  // A zero size marks a partial physical header, never a usable runtime type.
  // LiveClasses must verify the full header through the selected paging root.
  return new ClassCandidate{Address=self,HostAddress=host,NamePointer=name,InstanceSize=size};
 }
 // Restarted Android processes can reuse virtual addresses while the previous
 // physical pages still remain in RAM. Keep each copy until paging is verified.
 public static ClassCandidate[] ClassCopies(int pid,FgoMemoryProbe.Region[] regions){
  var h=OpenProcess(0x410,false,pid);if(h==IntPtr.Zero)throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try {var found=new Dictionary<ulong,ClassCandidate>();
   foreach(var r in regions){ulong start=Convert.ToUInt64(r.Address.Substring(2),16);
    for(ulong offset=0;offset<r.Bytes;offset+=4*1024*1024){var b=Read(h,start+offset,(int)Math.Min(4*1024*1024UL+312,r.Bytes-offset));
     for(int p=0;p+80<=b.Length&&p<4*1024*1024;p+=8){
      ulong host=start+offset+(ulong)p;
      var candidate=PhysicalClassHeader(b,p,host);if(candidate==null)continue;
      found[host]=candidate;
      if(found.Count>100000)throw new IOException("Too many runtime class candidates");
     }
    }
   }return found.Values.ToArray();
  }finally{CloseHandle(h);}
 }
 public static ClassCandidate[] LiveClasses(FgoGuestMemory.ReadSession session,ClassCandidate[] candidates)=>LiveClasses(session.ReadVirtual,candidates);
 public static ClassCandidate[] LiveClasses(Func<ulong,int,byte[]> read,ClassCandidate[] candidates){
  var live=new List<ClassCandidate>();
  foreach(var group in candidates.GroupBy(c=>c.Address)){
   byte[] h;try{h=read(group.Key,312);}catch(IOException){continue;}
   if(h.Length!=312||BitConverter.ToUInt64(h,64)!=group.Key||BitConverter.ToUInt64(h,72)!=group.Key||BitConverter.ToUInt64(h,120)!=group.Key||BitConverter.ToUInt16(h,292)>2048)continue;
   ulong name=BitConverter.ToUInt64(h,16);uint size=BitConverter.ToUInt32(h,248);
   if(size<16||size>1048576)continue;
   var match=group.FirstOrDefault(c=>c.NamePointer==name&&c.InstanceSize==size);
   if(match!=null){live.Add(match);continue;}
   var partial=group.FirstOrDefault(c=>c.NamePointer==name&&c.InstanceSize==0);
   if(partial!=null)live.Add(new ClassCandidate{Address=partial.Address,HostAddress=partial.HostAddress,NamePointer=name,InstanceSize=size});
  }
  return live.ToArray();
 }
 public static ulong[] Objects(int pid,FgoMemoryProbe.Region[] regions,ulong[] types){
  var wanted=new HashSet<ulong>(types);var h=OpenProcess(0x410,false,pid);if(h==IntPtr.Zero)throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try {var found=new List<ulong>();foreach(var r in regions){ulong start=Convert.ToUInt64(r.Address.Substring(2),16);
   for(ulong offset=0;offset<r.Bytes;offset+=4*1024*1024){var b=Read(h,start+offset,(int)Math.Min(4*1024*1024UL+16,r.Bytes-offset));
    for(int p=0;p+16<=b.Length&&p<4*1024*1024;p+=8)if(wanted.Contains(BitConverter.ToUInt64(b,p))&&BitConverter.ToUInt64(b,p+8)==0){found.Add(start+offset+(ulong)p);if(found.Count>50000)throw new IOException("Too many runtime object candidates");}
   }
  }return found.ToArray();}finally{CloseHandle(h);}
 }
 // A class starting in the last 64 bytes of a physical page has neither self
 // reference in that page. Locate its name first, then validate the entire
 // header through the already verified guest page tables.
 public static ClassCandidate[] NamedClassReferences(int pid,FgoGuestMemory.PagingRoot root,ulong namePointer){
  if(namePointer<0x700000000000UL||namePointer>=0x800000000000UL)throw new IOException("Invalid runtime class name pointer");
  var hosts=new List<ulong>();var h=OpenProcess(0x410,false,pid);
  if(h==IntPtr.Zero)throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try{foreach(var region in GuestRegions(pid)){
   ulong start=Convert.ToUInt64(region.Address.Substring(2),16);
   for(ulong offset=0;offset<region.Bytes;offset+=4*1024*1024){
    var bytes=Read(h,start+offset,(int)Math.Min(4*1024*1024UL,region.Bytes-offset));
    for(int p=0;p+8<=bytes.Length;p+=8)if(offset+(ulong)p>=16&&BitConverter.ToUInt64(bytes,p)==namePointer){
     hosts.Add(start+offset+(ulong)p);if(hosts.Count>4096)throw new IOException("Runtime class name references are ambiguous");
    }
   }
  }}finally{CloseHandle(h);}
  if(hosts.Count==0)return Array.Empty<ClassCandidate>();
  // Subtract in virtual memory: the name field itself may be on the next page.
  var addresses=VirtualAddresses(pid,root,hosts.ToArray()).Values.SelectMany(v=>v).Where(a=>a>=16).Select(a=>a-16).Distinct().ToArray();
  using(var session=new FgoGuestMemory.ReadSession(pid,root))return ValidateNamedClassReferences(session.ReadVirtual,addresses,namePointer);
 }
 public static ClassCandidate[] ValidateNamedClassReferences(Func<ulong,int,byte[]> read,ulong[] addresses,ulong namePointer){
  var found=new List<ClassCandidate>();
  foreach(ulong address in addresses.Distinct()){
   byte[] h;try{h=read(address,312);}catch(IOException){continue;}
   if(h.Length!=312||BitConverter.ToUInt64(h,16)!=namePointer||BitConverter.ToUInt64(h,64)!=address||BitConverter.ToUInt64(h,72)!=address||BitConverter.ToUInt64(h,120)!=address||BitConverter.ToUInt16(h,292)>2048)continue;
   uint size=BitConverter.ToUInt32(h,248);if(size<16||size>1048576)continue;
   found.Add(new ClassCandidate{Address=address,NamePointer=namePointer,InstanceSize=size});
  }
  return found.ToArray();
 }
 public static FgoGuestMemory.ClassSpec[] NamedClasses(int pid,FgoGuestMemory.PagingRoot root,ulong[] candidates,string pattern){
  using(var session=new FgoGuestMemory.ReadSession(pid,root)){var found=new List<FgoGuestMemory.ClassSpec>();var regex=new System.Text.RegularExpressions.Regex(pattern);
   foreach(ulong a in candidates)try{var b=session.ReadVirtual(a,32);string name=FgoGuestMemory.ReadString(session.ReadVirtual,BitConverter.ToUInt64(b,16));if(regex.IsMatch(name))found.Add(FgoGuestMemory.DescribeClass(session.ReadVirtual,a));}catch(IOException){}
   return found.ToArray();
  }
 }
 public static Dictionary<ulong,ulong[]> VirtualAddresses(int pid,FgoGuestMemory.PagingRoot root,ulong[] hosts){
  const ulong mask=0x000ffffffffff000UL;var h=OpenProcess(0x410,false,pid);if(h==IntPtr.Zero)throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
  try {
   var result=hosts.Distinct().ToDictionary(x=>x,x=>new List<ulong>());var pages=hosts.Select(x=>x&~4095UL).ToHashSet();int tables=0;
   ulong Offset(ulong p)=>p<0xc0000000UL?p:p>=0x100000000UL?p-0x40000000UL:ulong.MaxValue;
   void Walk(ulong table,int shift,ulong prefix){if(++tables>100000)throw new IOException("Page table walk limit exceeded");ulong off=Offset(table);if(off>=root.RamBytes)return;var b=Read(h,root.RamHost+off,4096);
    for(int i=0;i<(shift==39?256:512);i++){ulong e=BitConverter.ToUInt64(b,i*8);if((e&5)!=5)continue;ulong va=prefix|((ulong)i<<shift),frame=e&mask;
     if(shift==12||(e&128)!=0){ulong length=1UL<<shift;frame&=~(length-1);ulong po=Offset(frame);if(po>=root.RamBytes)continue;ulong begin=root.RamHost+po;
      if(shift==12&&!pages.Contains(begin))continue;foreach(var host in hosts)if(host>=begin&&host<begin+length)result[host].Add(va+host-begin);
     }else Walk(frame,shift-9,va);
    }
   }Walk(root.RootPhysical,39,0);return result.ToDictionary(x=>x.Key,x=>x.Value.ToArray());
  }finally{CloseHandle(h);}
 }
}
