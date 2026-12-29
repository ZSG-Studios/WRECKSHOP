#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

. "$toolsDirectory/consumers.ps1"
Assert-Content 'game/runtime/mod.rs' '#\[path\s*=\s*"addon-host/mod\.rs"\]'
Assert-Content 'tools/wreckshop.ps1' '\$Command\s+-eq\s+''check-addon'''
Assert-Content 'tools/wreckshop.ps1' '\$PSScriptRoot[/\\]cargo\.ps1'
Assert-Content 'tools/wreckshop.ps1' 'game/runtime/addon-worker/build.*?''wreckshop-worker'''
Assert-Content 'tools/addons/build.ps1' '\$root[/\\]sdk\b'
Assert-SourceFile 'tools/addons/dotnet/build.ps1'
if (!(Test-RevisionSetting "$root/tools/addons/dotnet/build.ps1")) { throw 'The C# build does not turn off IncludeSourceRevisionInInformationalVersion' }
