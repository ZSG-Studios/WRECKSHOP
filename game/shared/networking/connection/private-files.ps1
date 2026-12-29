$ErrorActionPreference='Stop'
# Optional numeric observation of this existing child body, not a new operation or clock-domain proof.
$privateBodyClock=$null
try {
 if($env:WRECKSHOP_PRIVATE_BODY_OBSERVER -ceq '1' -and
    (($env:WRECKSHOP_PRIVATE_MODE -ceq 'write-read' -and [IO.Path]::GetFileName($env:WRECKSHOP_PRIVATE_PATH) -cmatch '\Aissue-[1-8]\.request\z') -or
     ($env:WRECKSHOP_PRIVATE_MODE -ceq 'read' -and [IO.Path]::GetFileName($env:WRECKSHOP_PRIVATE_PATH) -cmatch '\Aissued-[1-8]\.token\z'))){
  $privateBodyClock=[Diagnostics.Stopwatch]::StartNew()
 }
} catch {}
try {
$p=$env:WRECKSHOP_PRIVATE_PATH
$mode=$env:WRECKSHOP_PRIVATE_MODE
$sid=[Security.Principal.WindowsIdentity]::GetCurrent().User
function Check-Private($path) {
 $item=Get-Item -LiteralPath $path -Force
 if($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'nonordinary'}
 $acl=if($item.PSIsContainer){[IO.Directory]::GetAccessControl($path)}else{[IO.File]::GetAccessControl($path)}
 $rules=@($acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier]))
 if(!$acl.AreAccessRulesProtected -or $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value -cne $sid.Value -or $rules.Count -ne 1 -or $rules[0].IdentityReference.Value -cne $sid.Value -or $rules[0].AccessControlType -ne 'Allow' -or $rules[0].FileSystemRights -ne 'FullControl'){throw 'nonprivate'}
}
function OrdinaryReread([string]$Path, [switch]$AbsentLeaf) {
        if (!([IO.Path]::IsPathRooted($Path) -and [IO.Path]::GetPathRoot($Path).Length -gt 1 -and [IO.Path]::GetPathRoot($Path) -notmatch '\A[A-Za-z]:\z') -or $Path -match '(^|[\\/])\.\.?([\\/]|$)') { throw 'Nonordinary development path' }
        $full = [IO.Path]::GetFullPath($Path)
        $chain = [Collections.Generic.List[string]]::new()
        for ($part=$full; $part; $part=[IO.Path]::GetDirectoryName($part)) { $chain.Add($part) }
        for ($i=$chain.Count-1; $i -ge 0; $i--) {
            if ($AbsentLeaf -and $i -eq 0 -and !(Test-Path -LiteralPath $chain[$i])) { continue }
            $item = Get-Item -LiteralPath $chain[$i] -Force
            if ($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Linked development path refused' }
        }
        return $full
    }
function Read-PrivateOriginal {
 Check-Private ([IO.Path]::GetDirectoryName($p));Check-Private $p
 $stream=[IO.File]::Open($p,'Open','Read','Read')
 try {if($stream.Length -gt 4096){throw 'oversized'};$stream.CopyTo([Console]::OpenStandardOutput())}finally{$stream.Dispose()}
}
if($mode -eq 'directory') {
 if(Test-Path -LiteralPath $p){throw 'exists'}
 $acl=[Security.AccessControl.DirectorySecurity]::new()
 $acl.SetOwner($sid);$acl.SetAccessRuleProtection($true,$false)
 $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
 [void][IO.Directory]::CreateDirectory($p,$acl)
 Check-Private $p
} elseif($mode -in @('write','write-read')) {
 Check-Private ([IO.Path]::GetDirectoryName($p))
 $acl=[Security.AccessControl.FileSecurity]::new()
 $acl.SetOwner($sid);$acl.SetAccessRuleProtection($true,$false)
 $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($sid,'FullControl','Allow'))
 # Only the existing fixed control namespace has a concurrent final-name reader.
 # Keep the original final name absent until the private file is complete and closed.
 $publishControl=$mode -eq 'write' -and [IO.Path]::GetFileName($p) -cmatch '\Acontrol-([1-9]|10)\.(request|reply)\z'
 $writePath=if($publishControl){$p+'.pending'}else{$p}
 if($publishControl){
  if(Test-Path -LiteralPath $p){throw 'exists'}
  $null=OrdinaryReread $writePath -AbsentLeaf
 }
 $stream=[IO.FileStream]::new($writePath,[IO.FileMode]::CreateNew,[Security.AccessControl.FileSystemRights]::Write,[IO.FileShare]::None,4096,[IO.FileOptions]::None,$acl)
 try { [Console]::OpenStandardInput().CopyTo($stream);$stream.Flush($true) } finally {$stream.Dispose()}
 if($publishControl){
  # A refusal leaves private partial evidence; never overwrite/reuse or publish it as ready.
  $null=OrdinaryReread $writePath
  Check-Private $writePath
  $null=OrdinaryReread $p -AbsentLeaf
  Check-Private ([IO.Path]::GetDirectoryName($p))
  [IO.File]::Move($writePath,$p)
 }
 Check-Private $p
 if($mode -eq 'write-read') {
  $null=OrdinaryReread $p
  $sid=[Security.Principal.WindowsIdentity]::GetCurrent().User
  Read-PrivateOriginal
 }
} elseif($mode -eq 'read') {
 Read-PrivateOriginal
} elseif($mode -eq 'remove') {
 Check-Private ([IO.Path]::GetDirectoryName($p));Check-Private $p
 [IO.File]::Delete($p)
} else {throw 'unsupported'}

} finally {
 if($privateBodyClock){
  try {
   $privateBodyClock.Stop()
   $bodyTicks=$privateBodyClock.ElapsedTicks.ToString([Globalization.CultureInfo]::InvariantCulture)
   $bodyFrequency=[Diagnostics.Stopwatch]::Frequency.ToString([Globalization.CultureInfo]::InvariantCulture)
   [Console]::Error.WriteLine('WS_PRIVATE_BODY_V1|'+$bodyTicks+'|'+$bodyFrequency)
  } catch { # Optional observation cannot change the original result or failure.
  }
 }
}