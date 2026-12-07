using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Text;

// Version-pinned metadata identifiers only; never saved game values or offsets.
public static class FgoRuntimeCatalog {
 public static FgoSupportMetadata.NameEntry[] Load(string path,string sha256,int fileOffset,int length){
  if(fileOffset<0||length<1||length>8*1024*1024)throw new IOException("Invalid runtime name table bounds");
  byte[] bytes=new byte[length];
  using(var file=File.OpenRead(path))using(var gzip=new GZipStream(file,CompressionMode.Decompress)){
   gzip.ReadExactly(bytes);if(gzip.ReadByte()!=-1)throw new IOException("Runtime name table exceeds declared length");
  }
  return Decode(bytes,sha256,fileOffset);
 }
 public static FgoSupportMetadata.NameEntry[] Decode(byte[] bytes,string sha256,int fileOffset){
  if(bytes==null||bytes.Length==0||bytes.Length>8*1024*1024||fileOffset<0||fileOffset>int.MaxValue-bytes.Length||
     !string.Equals(Convert.ToHexString(SHA256.HashData(bytes)),sha256,StringComparison.OrdinalIgnoreCase))throw new IOException("Runtime name table hash/bounds mismatch");
  // Match the live metadata decoder, including opaque identifiers outside the
  // reader's known classes. The complete table is protected by its SHA-256.
  var utf8=Encoding.UTF8;var names=new List<FgoSupportMetadata.NameEntry>();
  for(int start=0;start<bytes.Length;){int end=Array.IndexOf(bytes,(byte)0,start);if(end<0)throw new IOException("Unterminated runtime metadata name");
   if(end-start<=511)names.Add(new FgoSupportMetadata.NameEntry{Offset=fileOffset+start,Value=utf8.GetString(bytes,start,end-start)});
   start=end+1;
  }
  return names.ToArray();
 }
}
