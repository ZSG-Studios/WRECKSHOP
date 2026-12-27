#Requires -Version 7.2
$ErrorActionPreference = 'Stop'

$toolsDirectory = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $toolsDirectory
. "$toolsDirectory/consumers.ps1"
$inventory = Get-Inventory

function Assert-SourceFile([string] $Path) {
    if (!(Test-Path -LiteralPath "$root/$Path" -PathType Leaf) -or
        (Get-Item -LiteralPath "$root/$Path").Length -eq 0) {
        throw "Missing or empty source file: $Path"
    }
}

function Assert-Content([string] $Path, [string] $Pattern) {
    Assert-SourceFile $Path
    if ((Get-Content -LiteralPath "$root/$Path" -Raw) -cnotmatch $Pattern) {
        throw "Unexpected contents in $Path (expected $Pattern)"
    }
}

foreach ($path in $inventory.Files) { Assert-SourceFile $path }

$legacyPath = '\b(?:game[\\/](?:host|src|worker|wasm|addons|experiences)|wasm[\\/]addons|libraries[\\/]wasmtime)(?![\w-])'
$upstreamScript = Join-Path $toolsDirectory 'upstream.ps1'
$toolSources = Get-ChildItem -LiteralPath $toolsDirectory -Recurse -File -Include '*.ps1','*.psd1','*.proj','*.mjs','*.rs' |
    Where-Object { $_.FullName -ne $PSCommandPath }
$stalePaths = $toolSources | Select-String -Pattern $legacyPath | Where-Object {
    # Wasmtime's original subtree trailer is still needed to identify its pinned revision.
    $_.Path -ne $upstreamScript -or
    $_.Line.Trim() -cne '$record = Invoke-SourceGit log -1 ''--grep=^git-subtree-dir: libraries/wasmtime/*$'' ''--format=%b'' HEAD'
}
if ($stalePaths) { throw "Stale tooling paths:`n$($stalePaths -join "`n")" }

$problems = @(Compare-Inventory $root $inventory)
if ($problems) { throw "Checkout differs from tools/tests/expected.psd1:`n$($problems -join "`n")" }

Assert-Content 'Cargo.toml' '(?m)^wasmtime\s*=\s*\{\s*path\s*=\s*"engine/wasmtime/crates/wasmtime"'
Assert-SourceFile 'engine/wasmtime/crates/wasmtime/Cargo.toml'
Assert-Content 'game/Cargo.toml' '(?s)\[\[bin\]\]\s*name\s*=\s*"wreckshop"\s*path\s*=\s*"main\.rs"'
Assert-Content 'game/main.rs' '"--catalog"'
Assert-Content 'game/runtime/mod.rs' '#\[path\s*=\s*"addon-host/mod\.rs"\]'
Assert-Content 'tools/wreckshop.ps1' '\$Command\s+-eq\s+''check-addon'''
Assert-Content 'tools/wreckshop.ps1' '\$PSScriptRoot[/\\]cargo\.ps1'
Assert-Content 'tools/wreckshop.ps1' 'game/runtime/addon-worker/build.*?''wreckshop-worker'''
Assert-Content 'tools/addons/build.ps1' '\$root[/\\]sdk\b'
Assert-SourceFile 'tools/addons/dotnet/build.ps1'
if (!(Test-RevisionSetting "$root/tools/addons/dotnet/build.ps1")) { throw 'The C# build does not turn off IncludeSourceRevisionInInformationalVersion' }

# The compiler catalog and the launcher must offer exactly the expected languages.
$ids = @((Import-PowerShellDataFile "$toolsDirectory/addons/catalog.psd1").Targets | ForEach-Object Id)
$launcher = "$toolsDirectory/wreckshop.ps1"
$listedIds = @(& $launcher list | ForEach-Object Id)
$expectedIds = ($inventory.Languages | Sort-Object) -join ','
foreach ($actualIds in @($ids, $listedIds)) {
    if ((($actualIds | Sort-Object) -join ',') -cne $expectedIds) {
        throw "Unexpected addon catalog: $($actualIds -join ', ')"
    }
}
foreach ($id in $inventory.Languages) {
    $selected = @(& $launcher list -Language $id | ForEach-Object Id)
    if ($selected.Count -ne 1 -or $selected[0] -cne $id) { throw "CLI cannot select $id" }
}

# Fixture links into the SDK.
foreach ($package in $inventory.Packages | Where-Object State -eq 'current') {
    $source = "$($package.Path)/$($package.Shared)"
    switch ($package.Language) {
        { $_ -in 'c', 'cpp' } {
            Assert-Content "$source/bridge.$_" '(?m)^\s*#include\s+"(?:\.\./){5}sdk/abi/abi\.h"'
        }
        'csharp' {
            $project = @($package.Sources -like '*.csproj' -notlike '*/*')[0]
            Assert-Content "$source/$project" '<ManagedSdkDirectory>(?:\.\./){5}sdk/languages/csharp</ManagedSdkDirectory>'
        }
    }
}

$packageCount = @($inventory.Packages | Where-Object State -eq 'current').Count
Write-Output "Layout verified for the platform, SDK, movement experience and $packageCount addon fixtures."
