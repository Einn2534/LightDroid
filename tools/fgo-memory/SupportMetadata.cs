using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

// Only metadata names may come from this version-specific catalog. Object
// headers, field descriptors/offsets, pointers and all candidate values stay live.
public sealed class FgoSupportMetadata : IDisposable {
 public sealed class NameEntry {public int Offset;public string Value;}
 public sealed class TypeEntry {public int NameOffset;public uint InstanceSize;public string Name;}
 public sealed class CachedClass {public FgoGuestMemory.ClassSpec Class;public ulong FieldsPointer,NamePointer,NamespacePointer;}
 public sealed class RuntimeMapping {public ulong MetadataBase;public ulong[] Anchors;public FgoRuntimeDiscovery.ClassCandidate[] Candidates;}
 readonly Dictionary<int,string> names;
 readonly TypeEntry[] types;
 readonly int pid;
 FgoGuestMemory.ReadSession session;
 Func<ulong,int,byte[]> read;
 readonly Dictionary<ulong,CachedClass> known=new();
 readonly Dictionary<ulong,CachedClass> captured=new();
 public ulong MetadataBase {get;private set;}
 public ulong[] Anchors {get;private set;}=Array.Empty<ulong>();
 public int VerifiedNames {get;private set;}
 public int RestoredNames {get;private set;}
 public int ReusedClasses {get;private set;}
 public FgoSupportMetadata(int pid,NameEntry[] names,TypeEntry[] types){
  this.pid=pid;this.types=types;this.names=names.ToDictionary(x=>x.Offset,x=>x.Value);
  if(this.names.Any(x=>x.Key<0||x.Value==null)||types.Any(t=>!this.names.TryGetValue(t.NameOffset,out var name)||name!=t.Name))throw new IOException("Invalid support metadata catalog");
 }
 public RuntimeMapping[] RuntimeMappings(FgoRuntimeDiscovery.ClassCandidate[] candidates){
  var votes=new Dictionary<ulong,HashSet<string>>();
  foreach(var c in candidates)foreach(var t in types){
   if(c.InstanceSize!=t.InstanceSize||c.NamePointer<(ulong)t.NameOffset)continue;
   ulong start=c.NamePointer-(ulong)t.NameOffset;
   if(start<0x700000000000UL||start>=0x800000000000UL||(start&4095)!=0)continue;
   if(!votes.TryGetValue(start,out var set))votes[start]=set=new();set.Add(t.Name);
  }
  return votes.Where(x=>x.Value.Count>=8).OrderByDescending(x=>x.Value.Count).Select(v=>{
   var matched=candidates.Where(c=>types.Any(t=>c.InstanceSize==t.InstanceSize&&c.NamePointer==v.Key+(ulong)t.NameOffset)).ToArray();
   // These are candidates only. Each mapping must still pass Bind/Verify against
   // its page tables; vote count never authorizes selecting a process.
   return new RuntimeMapping{MetadataBase=v.Key,Candidates=matched,Anchors=matched.GroupBy(c=>c.NamePointer).Select(g=>g.First().Address).ToArray()};
  }).ToArray();
 }
 public FgoRuntimeDiscovery.ClassCandidate[] SelectRuntimeAnchors(FgoRuntimeDiscovery.ClassCandidate[] candidates){
  var mappings=RuntimeMappings(candidates);
  if(mappings.Length!=1)throw new IOException("Support metadata mapping is missing or ambiguous");
  MetadataBase=mappings[0].MetadataBase;Anchors=mappings[0].Anchors;
  return mappings[0].Candidates;
 }
 public FgoRuntimeDiscovery.ClassCandidate[] SelectCandidates(FgoRuntimeDiscovery.ClassCandidate[] candidates){
  var matched=SelectRuntimeAnchors(candidates);
  var managers=matched.Where(c=>types.Any(t=>t.Name=="FollowerSelectItemListViewManager"&&c.NamePointer==MetadataBase+(ulong)t.NameOffset)).ToArray();
  if(managers.Length!=1)throw new IOException("Support manager metadata is ambiguous");return managers;
 }
 public void RestoreMapping(ulong metadataBase,ulong[] anchors){
  if(metadataBase<0x700000000000UL||metadataBase>=0x800000000000UL||(metadataBase&4095)!=0||anchors==null||anchors.Length<8||anchors.Length>256)throw new IOException("Invalid cached support metadata mapping");
  MetadataBase=metadataBase;Anchors=anchors;
 }
 public void Bind(FgoGuestMemory.PagingRoot root){
  session?.Dispose();session=new FgoGuestMemory.ReadSession(pid,root);read=session.ReadVirtual;
  Verify(read);
 }
 // Separate delegate entry point permits meaningful non-process regression tests.
 public void Verify(Func<ulong,int,byte[]> read){
  VerifiedNames=0;RestoredNames=0;this.read=read;var verified=new HashSet<ulong>();var pages=new HashSet<ulong>();var matchedTypes=new HashSet<string>();
  void Check(ulong p){
   if(p<MetadataBase||p-MetadataBase>int.MaxValue||!names.TryGetValue((int)(p-MetadataBase),out var expected))return;
   string actual;try{actual=FgoGuestMemory.ReadString(read,p);}catch(IOException){return;}
   if(actual!=expected)throw new IOException("Installed/runtime support metadata names disagree");
   verified.Add(p);pages.Add(p>>12);
  }
  foreach(ulong a in Anchors){
   byte[] b;try{b=read(a,312);}catch(IOException){continue;}
   if(BitConverter.ToUInt64(b,64)!=a||BitConverter.ToUInt64(b,72)!=a||BitConverter.ToUInt64(b,120)!=a)continue;
   ulong p=BitConverter.ToUInt64(b,16);uint size=BitConverter.ToUInt32(b,248);
   var type=types.SingleOrDefault(t=>p==MetadataBase+(ulong)t.NameOffset&&size==t.InstanceSize);if(type==null)continue;
   matchedTypes.Add(type.Name);Check(p);Check(BitConverter.ToUInt64(b,24));
   ulong fields=BitConverter.ToUInt64(b,128);int count=BitConverter.ToUInt16(b,292);if(count>2048)throw new IOException("Invalid metadata anchor field count");
   if(fields==0)continue;
   for(int i=0;i<count;i++){
    byte[] f;try{f=read(fields+(ulong)i*32,32);}catch(IOException){continue;}
    if(BitConverter.ToUInt64(f,16)!=a)throw new IOException("Support metadata anchor field owner mismatch");Check(BitConverter.ToUInt64(f,0));
   }
  }
  if(matchedTypes.Count<8||verified.Count<8||pages.Count<2)throw new IOException("Insufficient live support metadata anchors; refresh the support list and retry");
  VerifiedNames=verified.Count;RestoredNames=0;
 }
 public string Name(ulong pointer){
  if(VerifiedNames<8)throw new IOException("Support metadata mapping has not been verified");
  string expected=null;
  if(pointer>=MetadataBase&&pointer-MetadataBase<=int.MaxValue)names.TryGetValue((int)(pointer-MetadataBase),out expected);
  string actual;
  try{actual=FgoGuestMemory.ReadString(read,pointer);}catch(IOException){if(expected==null)throw;RestoredNames++;return expected;}
  if(expected!=null&&actual!=expected)throw new IOException("Support metadata name changed during read");return actual;
 }
 // Caller accepts these only after matching both process lifetimes, build and
 // schema hash. Every reusable descriptor is checked against the current header
 // and every readable field tuple. Candidate data is never accepted here.
 public void Seed(CachedClass[] classes){foreach(var c in classes){if(c?.Class==null)throw new IOException("Invalid cached support class");known[c.Class.Address]=c;}}
 public CachedClass[] CapturedClasses()=>captured.Values.ToArray();
 // Unity's Il2CppClass/Il2CppType and the three live build-500 vector classes
 // agree on SZARRAY=0x1d, rank=1 and System.Array. Reference elements use
 // eight bytes; System.Int32 additionally requires the I4 type and four bytes.
 // Their generated name buffers can be paged out independently of metadata.
 public static FgoGuestMemory.ClassSpec DescribeVector(Func<ulong,int,byte[]> read,Func<ulong,string> name,ulong address,byte[] h){
  ulong element=BitConverter.ToUInt64(h,64),parent=BitConverter.ToUInt64(h,88);
  if(h[42]!=0x1d||h[58]!=0x1d||h[306]!=1||BitConverter.ToUInt32(h,248)!=32||BitConverter.ToUInt16(h,292)!=0||BitConverter.ToUInt64(h,128)!=0||BitConverter.ToUInt64(h,120)!=address||element==address||element==0||BitConverter.ToUInt64(h,72)!=element||BitConverter.ToUInt64(h,32)!=element+32||BitConverter.ToUInt64(h,48)!=element+32)throw new IOException("Invalid support reference vector metadata");
  var e=read(element,312);if(BitConverter.ToUInt64(e,64)!=element||BitConverter.ToUInt64(e,72)!=element||BitConverter.ToUInt64(e,120)!=element)throw new IOException("Invalid support vector element class");
  var p=read(parent,32);if(name(BitConverter.ToUInt64(p,16))!="Array"||name(BitConverter.ToUInt64(p,24))!="System")throw new IOException("Invalid support vector parent");
  string elementName=name(BitConverter.ToUInt64(e,16)),ns=name(BitConverter.ToUInt64(e,24));
  bool int32=elementName=="Int32"&&ns=="System";
  if(BitConverter.ToUInt32(h,260)!=(int32?4U:8U)||(int32&&(e[42]!=0x08||e[58]!=0x08)))throw new IOException("Invalid vector element size/type");
  string expected=elementName+"[]";
  void Check(ulong pointer,string value){string live;try{live=FgoGuestMemory.ReadString(read,pointer);}catch(IOException){return;}if(live!=value)throw new IOException("Support vector name disagrees with element class");}
  Check(BitConverter.ToUInt64(h,16),expected);Check(BitConverter.ToUInt64(h,24),ns);
  return new FgoGuestMemory.ClassSpec{Address=address,Parent=parent,StaticFields=BitConverter.ToUInt64(h,184),Name=expected,Namespace=ns,InstanceSize=32};
 }
 public static FgoGuestMemory.ClassSpec ValidateCached(Func<ulong,int,byte[]> read,CachedClass cached){
  var c=cached.Class;var h=read(c.Address,312);bool array=c.Name.EndsWith("[]",StringComparison.Ordinal)&&c.InstanceSize==32&&c.Fields.Count==0;
  if(array&&(h[42]!=0x1d||h[58]!=0x1d||h[306]!=1||BitConverter.ToUInt32(h,260)!=(c.Name=="Int32[]"&&c.Namespace=="System"?4U:8U)||BitConverter.ToUInt64(h,32)!=BitConverter.ToUInt64(h,64)+32||BitConverter.ToUInt64(h,48)!=BitConverter.ToUInt64(h,64)+32))throw new IOException("Support cached vector shape changed");
  bool links=array?BitConverter.ToUInt64(h,64)!=0&&BitConverter.ToUInt64(h,64)==BitConverter.ToUInt64(h,72):BitConverter.ToUInt64(h,64)==c.Address&&BitConverter.ToUInt64(h,72)==c.Address;
  if(!links||BitConverter.ToUInt64(h,120)!=c.Address||BitConverter.ToUInt64(h,88)!=c.Parent||BitConverter.ToUInt64(h,184)!=c.StaticFields||BitConverter.ToUInt32(h,248)!=c.InstanceSize||BitConverter.ToUInt16(h,292)!=c.Fields.Count||BitConverter.ToUInt64(h,128)!=cached.FieldsPointer||BitConverter.ToUInt64(h,16)!=cached.NamePointer||BitConverter.ToUInt64(h,24)!=cached.NamespacePointer)throw new IOException("Support metadata cache header mismatch");
  void CheckName(ulong p,string expected){string value;try{value=FgoGuestMemory.ReadString(read,p);}catch(IOException){return;}if(expected!=null&&value!=expected)throw new IOException("Support metadata cache name mismatch");}
  CheckName(cached.NamePointer,c.Name);CheckName(cached.NamespacePointer,c.Namespace);
  if(c.Fields.Count>0&&cached.FieldsPointer==0)throw new IOException("Support metadata field table missing");
  for(int i=0;i<c.Fields.Count;i++){
   byte[] f;try{f=read(cached.FieldsPointer+(ulong)i*32,32);}catch(IOException){continue;}
   var expected=c.Fields[i];
   if(BitConverter.ToUInt64(f,16)!=c.Address||BitConverter.ToUInt64(f,0)!=expected.NamePointer||BitConverter.ToUInt64(f,8)!=expected.Type||BitConverter.ToInt32(f,24)!=expected.Offset)throw new IOException("Support metadata cache field mismatch");
   CheckName(expected.NamePointer,expected.Name);
  }
  return c;
 }
 public FgoGuestMemory.ClassSpec Describe(ulong address){
  if(known.TryGetValue(address,out var cached)){var c=ValidateCached(read,cached);captured[address]=cached;ReusedClasses++;return c;}
  try{
   var h=read(address,312);
   var c=h[42]==0x1d?DescribeVector(read,Name,address,h):FgoGuestMemory.DescribeClass(read,address,false,Name);
   var item=new CachedClass{Class=c,FieldsPointer=BitConverter.ToUInt64(h,128),NamePointer=BitConverter.ToUInt64(h,16),NamespacePointer=BitConverter.ToUInt64(h,24)};
   ValidateCached(read,item);captured[address]=item;return c;
  }catch(IOException e){
   string type="unknown";try{type=Name(BitConverter.ToUInt64(read(address,32),16));}catch(IOException){}
   throw new IOException("Support metadata unavailable for "+type+" at 0x"+address.ToString("X")+": "+e.Message+". Refresh the support list and retry.",e);
  }
 }
 public FgoGuestMemory.ClassSpec DescribeForDiscovery(FgoGuestMemory.PagingRoot root,ulong address){Bind(root);return Describe(address);}
 public FgoRuntimeDiscovery.ClassCandidate[] DiscoveryCandidates(FgoRuntimeDiscovery.ClassCandidate[] candidates){
  var mappings=RuntimeMappings(candidates);
  if(mappings.Length==0)throw new IOException("Support metadata mapping is missing");
  var manager=types.Single(t=>t.Name=="FollowerSelectItemListViewManager");
  var selected=mappings.SelectMany(m=>m.Candidates.Where(c=>c.NamePointer==m.MetadataBase+(ulong)manager.NameOffset&&c.InstanceSize==manager.InstanceSize)).ToArray();
  if(selected.Length==0)throw new IOException("Support manager metadata is missing");return selected;
 }
 public FgoRuntimeDiscovery.SupportContext Discover(){
  var all=FgoRuntimeDiscovery.SupportClassCopies(pid);
  var mappings=RuntimeMappings(all).ToDictionary(m=>m.MetadataBase);
  var manager=types.Single(t=>t.Name=="FollowerSelectItemListViewManager");
  void BindCandidate(FgoGuestMemory.PagingRoot root,FgoRuntimeDiscovery.ClassCandidate candidate){
   var mapping=mappings[candidate.NamePointer-(ulong)manager.NameOffset];
   RestoreMapping(mapping.MetadataBase,mapping.Anchors);Bind(root);
   if(FgoRuntimeDiscovery.LiveClasses(session,new[]{candidate}).Length!=1)throw new IOException("Support manager class changed during discovery");
  }
  var context=FgoRuntimeDiscovery.DiscoverSupport(pid,DiscoveryCandidates(all),(root,candidate)=>{
   BindCandidate(root,candidate);return Describe(candidate.Address);
  });
  // The final probe may have inspected a rejected stale mapping. Leave the
  // reader bound to the uniquely verified current context, never that probe.
  BindCandidate(context.Root,context.ManagerCandidate);return context;
 }
 public FgoSupportReader CreateReader(FgoGuestMemory.ClassSpec[] schema)=>new(read,a=>FgoSupportReader.RestoreFieldNames(Describe(a),schema));
 public void Dispose(){session?.Dispose();session=null;read=null;VerifiedNames=0;}
}
