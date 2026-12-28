$ErrorActionPreference='Stop'
$p=$env:WRECKSHOP_PRIVATE_PATH
$mode=$env:WRECKSHOP_PRIVATE_MODE
$sid=[Security.Principal.WindowsIdentity]::GetCurrent().User
function Check-Private($path) {
 $item=Get-Item -LiteralPath $path -Force
 if($item.LinkType -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'nonordinary'}
 $acl=Get-Acl -LiteralPath $path
 $rules=@($acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier]))
 if(!$acl.AreAccessRulesProtected -or $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value -cne $sid.Value -or $rules.Count -ne 1 -or $rules[0].IdentityReference.Value -cne $sid.Value -or $rules[0].AccessControlType -ne 'Allow' -or $rules[0].FileSystemRights -ne 'FullControl'){throw 'nonprivate'}
}
if($mode -eq 'directory') {
 if(Test-Path -LiteralPath $p){throw 'exists'}
 $acl=[Security.AccessControl.DirectorySecurity]::new()
 $acl.SetOwner($sid);$acl.SetAccessRuleProtection($true,$false)
 $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
 [void][IO.Directory]::CreateDirectory($p,$acl)
 Check-Private $p
} elseif($mode -eq 'write') {
 Check-Private ([IO.Path]::GetDirectoryName($p))
 $acl=[Security.AccessControl.FileSecurity]::new()
 $acl.SetOwner($sid);$acl.SetAccessRuleProtection($true,$false)
 $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($sid,'FullControl','Allow'))
 $stream=[IO.FileStream]::new($p,[IO.FileMode]::CreateNew,[Security.AccessControl.FileSystemRights]::Write,[IO.FileShare]::None,4096,[IO.FileOptions]::None,$acl)
 try { [Console]::OpenStandardInput().CopyTo($stream);$stream.Flush($true) } finally {$stream.Dispose()}
 Check-Private $p
} elseif($mode -eq 'read') {
 Check-Private ([IO.Path]::GetDirectoryName($p));Check-Private $p
 $stream=[IO.File]::Open($p,'Open','Read','Read')
 try {if($stream.Length -gt 4096){throw 'oversized'};$stream.CopyTo([Console]::OpenStandardOutput())}finally{$stream.Dispose()}
} elseif($mode -eq 'remove') {
 Check-Private ([IO.Path]::GetDirectoryName($p));Check-Private $p
 [IO.File]::Delete($p)
} else {throw 'unsupported'}