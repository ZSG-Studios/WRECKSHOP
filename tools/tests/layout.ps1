#Requires -Version 7.2
$ErrorActionPreference = 'Stop'

$toolsDirectory = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $toolsDirectory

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

$layoutFiles = @(
    'xmake.lua', 'tools/xmake.ps1', 'tools/website/build.ps1',
    'editor/README.md', 'markdowns/plan/README.md', 'markdowns/team.md',
    'documents/index.md', 'documents/guides/check-an-addon.md',
    'website/astro.config.mjs', 'website/src/content.config.ts', 'website/package-lock.json',
    'game/main.rs', 'game/client/mod.rs', 'game/shared/mod.rs', 'game/server/mod.rs',
    'game/runtime/mod.rs', 'game/runtime/addon-host/mod.rs', 'game/runtime/bindings/mod.rs',
    'game/runtime/addon-worker/src/main.rs', 'game/runtime/addon-worker/src/check.rs',
    'sdk/abi/abi.h', 'sdk/languages/csharp/Bridge.cs', 'sdk/languages/csharp/Tick.cs',
    'sdk/languages/csharp/Egp.Managed.Sdk.csproj', 'sdk/runtimes/dotnet/reactor.c',
    'sdk/runtimes/luau/adapter.cpp', 'sdk/runtimes/quickjs/adapter.c',
    'tools/workspace.ps1', 'tools/cargo.ps1', 'tools/wreckshop.ps1'
)
foreach ($path in $layoutFiles) { Assert-SourceFile $path }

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

Assert-Content 'Cargo.toml' '(?s)\[workspace\].*?\bmembers\s*=\s*\[\s*"game"\s*,\s*"game/runtime/addon-worker"\s*,?\s*\]'
Assert-Content 'Cargo.toml' '(?m)^wasmtime\s*=\s*\{\s*path\s*=\s*"engine/wasmtime/crates/wasmtime"'
Assert-SourceFile 'engine/wasmtime/crates/wasmtime/Cargo.toml'
Assert-Content 'game/Cargo.toml' '(?s)\[\[bin\]\]\s*name\s*=\s*"wreckshop"\s*path\s*=\s*"main\.rs"'
Assert-Content 'game/runtime/addon-worker/Cargo.toml' '(?s)\[package\]\s*name\s*=\s*"wreckshop-worker"'
Assert-Content 'game/main.rs' '"--catalog"'
Assert-Content 'game/runtime/mod.rs' '#\[path\s*=\s*"addon-host/mod\.rs"\]'
Assert-Content 'game/runtime/addon-host/mod.rs' 'definition!\("experiences/movement",\s*"experience\.toml"\)'
Assert-Content 'tools/wreckshop.ps1' '\$Command\s+-eq\s+''check-addon'''
Assert-Content 'tools/wreckshop.ps1' '\$PSScriptRoot[/\\]cargo\.ps1'
Assert-Content 'tools/wreckshop.ps1' 'game/runtime/addon-worker/build.*?''wreckshop-worker'''
Assert-Content 'tools/addons/build.ps1' '\$root[/\\]sdk\b'

$movementSources = [ordered]@{
    rust = @('addon.rs', 'bridge.rs')
    c = @('addon.c', 'bridge.c')
    cpp = @('addon.cpp', 'bridge.cpp')
    zig = @('addon.zig', 'bridge.zig')
    odin = @('addon.odin')
    c3 = @('addon.c3')
    assemblyscript = @('addon.ts')
    csharp = @('Egp.Addon.csproj', 'addon.cs', 'FeatureChecks.cs', 'Gameplay/Egp.Gameplay.csproj', 'Gameplay/MovementRule.cs')
    luau = @('addon.luau')
    javascript = @('addon.js')
    typescript = @('addon.ts', 'tsconfig.json')
}

. "$toolsDirectory/addons/build.ps1"
$catalog = (Import-PowerShellDataFile "$toolsDirectory/addons/catalog.psd1").Targets
$ids = @($catalog | ForEach-Object Id)
$launcher = "$toolsDirectory/wreckshop.ps1"
$listedIds = @(& $launcher list | ForEach-Object Id)
$hostCatalog = Get-Content -LiteralPath "$root/game/runtime/addon-host/mod.rs" -Raw
$hostLanguages = [regex]::Match($hostCatalog, '(?s)\bmovement!\(([^)]+)\)').Groups[1].Value
$hostIds = @([regex]::Matches($hostLanguages, '"([a-z0-9]+)"') | ForEach-Object { $_.Groups[1].Value })
$expectedIds = ($movementSources.Keys | Sort-Object) -join ','
foreach ($actualIds in @($ids, $listedIds, $hostIds)) {
    if ((($actualIds | Sort-Object) -join ',') -cne $expectedIds) {
        throw "Unexpected addon catalog: $($actualIds -join ', ')"
    }
}

foreach ($id in $ids) {
    $subject = "addons/$id/movement"
    Confirm-MovementPackage "$root/$subject" $id
    foreach ($source in $movementSources[$id]) { Assert-SourceFile "$subject/shared/src/$source" }
    $selected = @(& $launcher list -Language $id | ForEach-Object Id)
    if ($selected.Count -ne 1 -or $selected[0] -cne $id) { throw "CLI cannot select $id" }
}

foreach ($bridge in 'addons/c/movement/shared/src/bridge.c', 'addons/cpp/movement/shared/src/bridge.cpp') {
    Assert-Content $bridge '(?m)^\s*#include\s+"(?:\.\./){5}sdk/abi/abi\.h"'
}
Assert-Content 'addons/csharp/movement/shared/src/Egp.Addon.csproj' '<ManagedSdkDirectory>(?:\.\./){5}sdk/languages/csharp</ManagedSdkDirectory>'
Assert-Content 'addons/typescript/movement/shared/src/tsconfig.json' '"files"\s*:\s*\[\s*"\./addon\.ts"\s*\]'

Assert-Content 'experiences/movement/experience.toml' '\A\s*id = "movement"\s+version = "0\.1\.0"\s+game_mode = "movement"\s+addons = \["movement-rust"\]\s*\z'
Assert-Content 'experiences/movement/shared/profile.toml' '\A\s*game_mode = "movement"\s*\z'
foreach ($realm in 'client','server') {
    Assert-Content "experiences/movement/$realm/profile.toml" ('\A\s*realm = "{0}"\s+addons = \["movement-rust"\]\s*\z' -f $realm)
}

Write-Output "Layout verified for the platform, SDK, movement experience and $($ids.Count) addon fixtures."
