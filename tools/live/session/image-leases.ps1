#Requires -Version 7.2
# Run-scoped full-digest leases for the fixed published Windows game roles.
function Get-LiveRoleImageBoundary {
    $project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../../..'))
    $boundary = Join-Path $project '.data/build/live'
    $chain = [Collections.Generic.List[string]]::new()
    for ($path=$boundary; $path; $path=[IO.Path]::GetDirectoryName($path)) { $chain.Add($path) }
    for ($index=$chain.Count-1; $index -ge 0; $index--) {
        $item = Get-Item -LiteralPath $chain[$index] -Force -ErrorAction Stop
        if (!$item.PSIsContainer -or $item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Published image ancestry is not ordinary'
        }
    }
    $boundary
}
function Open-LiveRoleImageLeases($Context) {
    if ($Context.ContainsKey('imageLeases')) { throw 'Image leases require one fresh run context' }
    $boundary = Get-LiveRoleImageBoundary
    $roles = [ordered]@{server='server/wreckshop.exe'; client='client/wreckshop.exe'}
    if ($Context.mode -ceq 'Protocol') { $roles.incompatible='client/wreckshop-client-incompatible.exe' }
    $Context.imageLeases = @{}
    $Context.imageVerification = [ordered]@{
        strategy='run-scoped-sha256-file-id'; runId=$Context.runId; sessionId=$Context.identity
        acquired=$false; released=$false; roles=[ordered]@{}
    }
    $source = @'
using System;
using System.IO;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using Microsoft.Win32.SafeHandles;
namespace __LIVE_IMAGE_NAMESPACE__ {
 public sealed class Lease : IDisposable {
  [StructLayout(LayoutKind.Sequential)] struct IdInfo { public ulong Volume, Low, High; }
  [StructLayout(LayoutKind.Sequential)] struct BasicInfo {
   public uint Attributes, C1, C2, A1, A2, W1, W2, Volume, SizeHigh, SizeLow, Links, IndexHigh, IndexLow;
  }
  [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
  static extern SafeFileHandle CreateFileW(string name,uint access,uint share,IntPtr security,uint creation,uint flags,IntPtr template);
  [DllImport("kernel32.dll", SetLastError=true)]
  static extern bool GetFileInformationByHandleEx(SafeFileHandle file,int info,out IdInfo value,uint size);
  [DllImport("kernel32.dll", SetLastError=true)]
  static extern bool GetFileInformationByHandle(SafeFileHandle file,out BasicInfo info);
  [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)]
  static extern uint GetFinalPathNameByHandleW(SafeFileHandle file,StringBuilder text,uint length,uint flags);
  sealed class Entry {
   public string Path, Identity;
   public bool Directory;
   public SafeFileHandle Handle;
  }
  readonly List<Entry> entries=new List<Entry>();
  bool closed;
  public string Identity { get { Ensure(); return entries[entries.Count-1].Identity; } }
  public string Digest { get; private set; }
  public bool Closed { get { return closed; } }
  static string Full(string path) { return System.IO.Path.GetFullPath(path).TrimEnd(System.IO.Path.DirectorySeparatorChar,System.IO.Path.AltDirectorySeparatorChar); }
  static Entry Open(string path,bool directory) {
   var h=CreateFileW(path,directory?0x80u:0x80000000u,1,IntPtr.Zero,3,0x00200000u|0x02000000u,IntPtr.Zero);
   if(h.IsInvalid) { int e=Marshal.GetLastWin32Error();h.Dispose();throw new Win32Exception(e,"Lease open refused"); }
   try {
    BasicInfo basic;
    if(!GetFileInformationByHandle(h,out basic)) throw new Win32Exception(Marshal.GetLastWin32Error());
    if((basic.Attributes&0x400)!=0 || ((basic.Attributes&0x10)!=0)!=directory || (!directory&&basic.Links!=1)) throw new IOException("Nonordinary lease entry");
    IdInfo id;
    if(!GetFileInformationByHandleEx(h,18,out id,(uint)Marshal.SizeOf<IdInfo>())) throw new Win32Exception(Marshal.GetLastWin32Error(),"Physical identity unavailable");
    var buffer=new StringBuilder(32768);
    uint count=GetFinalPathNameByHandleW(h,buffer,(uint)buffer.Capacity,0);
    if(count==0 || count>=buffer.Capacity) throw new IOException("Final path unavailable");
    string final=buffer.ToString();
    if(final.Length>4 && final[0]==(char)92 && final[1]==(char)92 && final[2]==(char)63 && final[3]==(char)92) final=final.Substring(4);
    if(!String.Equals(Full(path),Full(final),StringComparison.OrdinalIgnoreCase)) throw new IOException("Lease path changed");
    return new Entry { Path=path,Directory=directory,Identity=id.Volume.ToString("X16")+":"+id.High.ToString("X16")+id.Low.ToString("X16"),Handle=h };
   } catch { h.Dispose();throw; }
  }
  public static Lease Acquire(string reviewedBoundary,string relative,string expected) {
   if(!System.IO.Path.IsPathFullyQualified(reviewedBoundary)||String.IsNullOrEmpty(relative)||System.IO.Path.IsPathRooted(relative)||!System.Text.RegularExpressions.Regex.IsMatch(expected??"",@"\A[A-F0-9]{64}\z")) throw new IOException("Invalid lease coordinates");
   string[] parts=relative.Replace(System.IO.Path.AltDirectorySeparatorChar,System.IO.Path.DirectorySeparatorChar).Split(System.IO.Path.DirectorySeparatorChar);
   foreach(string part in parts) if(part=="."||part==".."||!System.Text.RegularExpressions.Regex.IsMatch(part,@"\A[a-zA-Z0-9_.-]+\z")) throw new IOException("Nonliteral lease component");
   var lease=new Lease();
   try {
    string path=Full(reviewedBoundary);
    lease.entries.Add(Open(path,true));
    for(int i=0;i<parts.Length;i++) { path=System.IO.Path.Combine(path,parts[i]);lease.entries.Add(Open(path,i<parts.Length-1)); }
    var handle=lease.entries[lease.entries.Count-1].Handle;
    bool added=false;
    try {
     handle.DangerousAddRef(ref added);
     using(var borrowed=new SafeFileHandle(handle.DangerousGetHandle(),false))
     using(var stream=new FileStream(borrowed,FileAccess.Read))
     using(var sha=SHA256.Create()) lease.Digest=Convert.ToHexString(sha.ComputeHash(stream));
    } finally { if(added) handle.DangerousRelease(); }
    if(lease.Digest!=expected) throw new IOException("Exact lease digest mismatch");
    lease.Assert();
    return lease;
   } catch { lease.Dispose();throw; }
  }
  void Ensure() { if(closed||entries.Count==0) throw new ObjectDisposedException("Lease"); }
  public void Assert() {
   Ensure();
   foreach(var entry in entries) {
    if(entry.Handle.IsClosed||entry.Handle.IsInvalid) throw new IOException("Lost lease handle");
    var current=Open(entry.Path,entry.Directory);
    try { if(current.Identity!=entry.Identity) throw new IOException("Lease physical identity changed"); }
    finally { current.Handle.Dispose(); }
   }
  }
  public void Dispose() { if(closed)return;closed=true;for(int i=entries.Count-1;i>=0;i--)entries[i].Handle.Dispose();entries.Clear(); }
 }
}
'@
    # A fresh type per run cannot reuse a previously loaded verification adapter.
    $namespace = 'Wreckshop.LiveImages_'+[Guid]::NewGuid().ToString('N')
    $leaseType = @(Add-Type -TypeDefinition ($source.Replace('__LIVE_IMAGE_NAMESPACE__',$namespace)) -PassThru |
        Where-Object FullName -CEQ ($namespace+'.Lease'))
    if ($leaseType.Count -ne 1) { throw 'Image identity adapter unavailable' }
    $leaseType = $leaseType[0]
    try {
        foreach ($role in $roles.Keys) {
            $path = [IO.Path]::GetFullPath((Join-Path $boundary $roles[$role]))
            $expected = $Context.artifacts[$role]
            if (![string]::Equals($path,[IO.Path]::GetFullPath($Context.images[$role]),[StringComparison]::OrdinalIgnoreCase) -or
                $expected -isnot [string] -or $expected -cnotmatch '\A[0-9A-F]{64}\z') {
                throw 'Published role differs from the reviewed image binding'
            }
            $timer = [Diagnostics.Stopwatch]::StartNew()
            $guard = $leaseType::Acquire($boundary,$roles[$role],$expected)
            $Context.imageLeases[$role] = @{Path=$path; Sha256=$expected; Guard=$guard}
            $Context.imageVerification.roles[$role] = [ordered]@{
                sha256=$expected; fullHashMilliseconds=$timer.Elapsed.TotalMilliseconds; finalVerified=$false
            }
        }
        $Context.imageVerification.acquired=$true
    } catch {
        foreach ($entry in $Context.imageLeases.Values) { $entry.Guard.Dispose() }
        $Context.imageLeases.Clear(); $Context.imageVerification.released=$true
        throw
    }
}
function Assert-LiveRoleImageLease($Context,[string]$Role) {
    if (!$Context.imageLeases -or !$Context.imageLeases.ContainsKey($Role) -or
        !$Context.imageVerification.acquired -or $Context.imageVerification.released -or
        $Context.imageVerification.runId -cne $Context.runId -or $Context.imageVerification.sessionId -ne $Context.identity) {
        throw 'Current run has no live reviewed image lease'
    }
    $null=Get-LiveRoleImageBoundary
    $entry=$Context.imageLeases[$Role]
    if ($entry.Sha256 -cne $Context.artifacts[$Role] -or
        ![string]::Equals($entry.Path,[IO.Path]::GetFullPath($Context.images[$Role]),[StringComparison]::OrdinalIgnoreCase)) {
        throw 'Reviewed image binding changed before launch'
    }
    $entry.Guard.Assert()
}
function Close-LiveRoleImageLeases($Context) {
    $errors=[Collections.Generic.List[string]]::new()
    if (!$Context.imageLeases) { return }
    try {
        foreach ($role in @($Context.imageLeases.Keys)) {
            $entry=$Context.imageLeases[$role]
            try {
                Assert-LiveRoleImageLease $Context $role
                if ((Get-FileHash -LiteralPath $entry.Path).Hash -cne $entry.Sha256) { throw 'Final role digest differs' }
                $Context.imageVerification.roles[$role].finalVerified=$true
            } catch { $errors.Add("Final reviewed image verification failed for $role") }
            finally {
                try { $entry.Guard.Dispose() }
                catch { $errors.Add("Reviewed image lease disposal failed for $role") }
            }
        }
    } finally {
        $Context.imageLeases.Clear()
        $Context.imageVerification.released=$true
    }
    $errors.ToArray()
}
function Close-LiveProcessesAndImages($Context) {
    $errors=[Collections.Generic.List[string]]::new()
    try {
        foreach ($errorText in @(Close-LiveProcesses $Context)) { $errors.Add($errorText) }
    } catch { $errors.Add('Owned process teardown failed before image lease release') }
    finally {
        foreach ($errorText in @(Close-LiveRoleImageLeases $Context)) { $errors.Add($errorText) }
    }
    $errors.ToArray()
}
