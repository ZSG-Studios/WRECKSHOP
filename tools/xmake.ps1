#Requires -Version 7.2
# Portable Windows entry point. Forward task arguments unchanged to Xmake, for this checkout only.
$ErrorActionPreference = 'Stop'
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'The portable Xmake bootstrap targets Windows x64.'
}
# PowerShell parses unquoted comma-separated values as a nested array.
$taskArgs = @(foreach ($arg in $args) { $arg -join ',' })
$Offline = $taskArgs -contains '--offline'
if ($taskArgs -cmatch '^(-P|-F|--project(=|$)|--file(=|$))') { throw 'This launcher chooses the project folder. Drop -P, -F, --project and --file.' }
. "$PSScriptRoot/windows/archives.ps1"
. "$PSScriptRoot/workspace.ps1"
$cache = "$data/cache/downloads"
[void][IO.Directory]::CreateDirectory($cache)
$package = $packages.xmake
Install-ToolArchive xmake $package.Url $package.Hash $paths.xmake $package.Probe $package.Strip
$previousGlobal = $env:XMAKE_GLOBALDIR
$previousConfig = $env:XMAKE_CONFIGDIR
Push-Location -LiteralPath $root
try {
    $env:XMAKE_GLOBALDIR = "$data/cache/xmake"
    $env:XMAKE_CONFIGDIR = "$data/build/xmake"
    $xmake = Join-Path $paths.xmake $package.Probe
    # Without -P, Xmake takes the outermost xmake.lua above the folder, so a nested checkout would run the outer one.
    $project = "$(& $xmake l -P $root -c 'print(os.projectdir())')".Trim()
    if ($LASTEXITCODE -or !$project -or [IO.Path]::GetFullPath($project) -ne $root) {
        throw "Xmake would use project folder '$project', not this checkout '$root'."
    }
    & $xmake ws -P $root @taskArgs
    if ($LASTEXITCODE) { throw "Xmake task failed with exit code $LASTEXITCODE" }
} finally {
    $env:XMAKE_GLOBALDIR = $previousGlobal
    $env:XMAKE_CONFIGDIR = $previousConfig
    Pop-Location
}
