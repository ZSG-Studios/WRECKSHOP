// DB105 source only: fixed owned Full leaves, same original handle/rename semantics.
using System;
using System.IO;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
namespace WreckshopOrdinaryFull {
 public sealed class DataScope:IDisposable {
  const uint Read=0x80000000, WriteDelete=0xC0010000, Reparse=0x00200000, Backup=0x02000000;
  [StructLayout(LayoutKind.Sequential)] struct Info { public uint attr,c1,c2,a1,a2,w1,w2,volume,sizeHi,sizeLo,links,indexHi,indexLo; }
  [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern SafeFileHandle CreateFileW(string p,uint a,uint s,IntPtr sec,uint mode,uint flags,IntPtr template);
  [DllImport("kernel32.dll",SetLastError=true)] static extern bool GetFileInformationByHandle(SafeFileHandle h,out Info i);
  [DllImport("kernel32.dll",SetLastError=true)] static extern bool SetFileInformationByHandle(SafeFileHandle h,int cls,IntPtr data,uint size);
  readonly List<IDisposable> held=new List<IDisposable>(); readonly string root,logs; bool disposed;
  DataScope(string r,string l){root=r;logs=l;}
  static Info Ordinary(SafeFileHandle h,bool dir){Info i;if(h.IsInvalid||!GetFileInformationByHandle(h,out i)||(i.attr&0x400)!=0||((i.attr&16)!=0)!=dir||(!dir&&i.links!=1))throw new IOException("Owned Full record is not ordinary");return i;}
  void Dirs(string p){var chain=new List<string>();for(var d=new DirectoryInfo(p);d!=null;d=d.Parent)chain.Add(d.FullName);chain.Reverse();foreach(var d in chain){var h=CreateFileW(d,Read,3,IntPtr.Zero,3,Reparse|Backup,IntPtr.Zero);try{Ordinary(h,true);held.Add(h);}catch{h.Dispose();throw;}}}
  public static DataScope Bind(string root,string runLabel){
   root=Path.GetFullPath(root);if(root.StartsWith("\\\\")||new DirectoryInfo(root).Name!=runLabel)throw new IOException("Full root differs");
   var parent=new DirectoryInfo(root);foreach(var name in new[]{"multiplayer","movement","experiences","testing",".data"}){parent=parent.Parent;if(parent==null||parent.Name!=name)throw new IOException("Full root outside existing testing area");}
   var logs=Path.Combine(parent.Parent.FullName,".data","logs","experiences","movement","multiplayer",runLabel);var s=new DataScope(root,logs);
   try{s.Dirs(root);s.Dirs(logs);foreach(var leaf in new[]{"full-display-request.json","full-display-request.pending","full-display-result.json","full-display-result.pending"})if(File.Exists(Path.Combine(root,leaf))||Directory.Exists(Path.Combine(root,leaf)))throw new IOException("Full fixture leaf already exists");return s;}catch{try{s.Dispose();}catch{}throw;}
  }
  byte[] ReadHeld(string path,int limit,Info? original=null){if(disposed)throw new ObjectDisposedException("Full data owner");var h=CreateFileW(path,Read,1,IntPtr.Zero,3,Reparse,IntPtr.Zero);FileStream f=null;try{var i=Ordinary(h,false);if(original.HasValue&&(i.volume!=original.Value.volume||i.indexHi!=original.Value.indexHi||i.indexLo!=original.Value.indexLo))throw new IOException("Full request physical identity changed");f=new FileStream(h,FileAccess.Read);if(f.Length<1||f.Length>limit)throw new IOException("Owned Full byte bound differs");var b=new byte[(int)f.Length];int n=0;while(n<b.Length){int got=f.Read(b,n,b.Length-n);if(got<=0)throw new IOException("Owned Full record incomplete");n+=got;}held.Add(f);return b;}catch{if(f!=null)f.Dispose();else h.Dispose();throw;}}
  public byte[] PublishRequest(byte[] bytes){
   if(disposed||bytes==null||bytes.Length<1||bytes.Length>4096)throw new IOException("Full request bound differs");
   var pending=Path.Combine(root,"full-display-request.pending");var final=Path.Combine(root,"full-display-request.json");
   var h=CreateFileW(pending,WriteDelete,1,IntPtr.Zero,1,Reparse,IntPtr.Zero);Info original;using(h){original=Ordinary(h,false);using(var f=new FileStream(h,FileAccess.ReadWrite)){f.Write(bytes,0,bytes.Length);f.Flush(true);
    var name=Encoding.Unicode.GetBytes(final);int ptr=IntPtr.Size==8?8:4;int count=ptr+IntPtr.Size;int offset=count+4;int size=checked(offset+name.Length+2); /* FILE_RENAME_INFO requires a trailing UTF-16 NUL outside FileNameLength. */var raw=Marshal.AllocHGlobal(size);try{for(int i=0;i<size;i++)Marshal.WriteByte(raw,i,0);Marshal.WriteIntPtr(raw,ptr,IntPtr.Zero);Marshal.WriteInt32(raw,count,name.Length);Marshal.Copy(name,0,IntPtr.Add(raw,offset),name.Length);if(!SetFileInformationByHandle(h,3,raw,(uint)size))throw new IOException("Full request exists or terminal rename failed");}finally{Marshal.FreeHGlobal(raw);}
   }}return ReadHeld(final,4096,original);
  }
  public byte[] ReadRequest(){return ReadHeld(Path.Combine(root,"full-display-request.json"),4096);}
  public byte[] ReadResult(){return ReadHeld(Path.Combine(root,"full-display-result.json"),4096);}
  public byte[] ReadClosedJournal(){return ReadHeld(Path.Combine(logs,"host.trace.jsonl.authority.jsonl"),67108864);}
  public void Dispose(){if(disposed)return;disposed=true;Exception failure=null;for(int i=held.Count-1;i>=0;i--){try{held[i].Dispose();}catch(Exception e){if(failure==null)failure=e;}}held.Clear();if(failure!=null)throw new IOException("Owned Full handles did not all close",failure);}
 }
}

