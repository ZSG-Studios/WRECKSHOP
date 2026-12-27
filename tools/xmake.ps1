#Requires -Version 7.2
# Portable Windows entry point. Forward all task arguments unchanged to Xmake.
$ErrorActionPreference = 'Stop'
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64') {
    throw 'The portable Xmake bootstrap targets Windows x64.'
}
# PowerShell parses unquoted comma-separated values as a nested array.
$taskArgs = @(foreach ($arg in $args) { $arg -join ',' })
$Offline = $taskArgs -contains '--offline'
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
    & (Join-Path $paths.xmake $package.Probe) ws @taskArgs
    if ($LASTEXITCODE) { throw "Xmake task failed with exit code $LASTEXITCODE" }
} finally {
    $env:XMAKE_GLOBALDIR = $previousGlobal
    $env:XMAKE_CONFIGDIR = $previousConfig
    Pop-Location
}
