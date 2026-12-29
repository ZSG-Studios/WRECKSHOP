param($copy)
. "$toolsDirectory/addons/dotnet/build.ps1"
# Stands in for dotnet and records what the build passes to it.
function Invoke-Compiler { $started.Add($args); throw 'started' }
$started = [Collections.Generic.List[object]]::new()
$packageRoot = "$copy/checkout/addon"
Add-File "$packageRoot/shared/src/Guest.csproj"
[void][IO.Directory]::CreateDirectory("$copy/checkout/stage")
Push-Location -LiteralPath "$copy/checkout/stage"
try {
    $build = { try { Build-ManagedPayload 'out' 'Guest.dll' } catch { $_.Exception.Message } }
    Assert-Findings (& $build) 'started'
    $closed = '-noAutoResponse', '-p:ImportDirectoryBuildProps=false', '-p:ImportDirectoryBuildTargets=false',
        '-p:ImportDirectoryPackagesProps=false'
    Assert-Findings @($closed | Where-Object { $_ -cnotin $started[0] }) @()
    if (!($started[0] -clike '-p:MSBuildUserExtensionsPath=*no-user-extensions')) { throw 'The user folder is still read.' }
    Add-File "$copy/global.json" '{}'
    $planted = [IO.Path]::GetFullPath("$copy/global.json")
    Assert-Findings (& $build) "The C# build would read $planted"
    Assert-Findings $started.Count 1
} finally { Pop-Location }
# The runtime build needs the pinned Mono, so read its call from the source.
$source = [IO.File]::ReadAllText("$toolsDirectory/addons/dotnet/build.ps1")
foreach ($option in $closed + '-p:MSBuildUserExtensionsPath=' + 'Assert-NoOutsideSdk $stage') {
    if (($source.Split($option).Count - 1) -ne 2) { throw "Not in both dotnet calls: $option" }
}
