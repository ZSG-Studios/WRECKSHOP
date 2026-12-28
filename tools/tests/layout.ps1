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
Assert-Content 'game/runtime/launch/mod.rs' '"--catalog"'
Assert-Content 'game/runtime/launch/mod.rs' '"--startup"'
Assert-Content 'game/runtime/launch/mod.rs' '"--host"'
Assert-Content 'game/runtime/launch/mod.rs' '"--join"'
Assert-Content 'tools/live/session.ps1' '\$subject\s*=\s*''experiences/movement/multiplayer'''
foreach ($role in $inventory.Roles | Where-Object State -eq 'current') {
    Assert-Content 'game/Cargo.toml' "(?m)^$([regex]::Escape($role.Id))\s*=\s*\["
}
Assert-Content 'game/Cargo.toml' '(?m)^default\s*=\s*\[\s*"client"\s*\]\s*$'
Assert-Content 'game/server/sessions/mod.rs' '(?m)^#\[cfg\(feature = "server"\)\]\r?\n[^\r\n]*\bmod stop;'
Assert-Content 'game/server/mod.rs' '(?m)^#\[cfg\(feature = "server"\)\]\r?\n[^\r\n]*\bmod authority;'
$serverTestSources = @(
    @{ File = 'game/server/sessions/stop.rs'; Module = 'server::sessions::stop::tests'; Cases = $inventory.ServerSessionUnitTests }
    @{ File = 'game/server/authority/tests.rs'; Module = 'server::authority::tests'; Cases = $inventory.ServerAuthorityUnitTests }
)
foreach ($source in $serverTestSources) {
    Assert-SourceFile $source.File
    $cases = @([regex]::Matches((Get-Content -LiteralPath "$root/$($source.File)" -Raw),
        '(?m)^[ \t]*#\[test\]\r?\n[ \t]*fn (\w+)\(') | ForEach-Object {
        "$($source.Module)::$($_.Groups[1].Value)"
    })
    $problems = @(Compare-Cases $source.Cases $cases)
    if ($problems) { throw "$($source.File) test inventory differs:`n$($problems -join "`n")" }
}

# Compare the actual dispatch targets as well as the public command lists.
$liveTargets = @{
    'live-stage' = 'live/stage.ps1'
    'live-normalize' = 'wreckshop.ps1'
    'live-compare' = 'tests/multiplayer/compare.ps1'
    'live-performance' = 'live/performance.ps1'
    'live-frames' = 'tests/multiplayer/frames.ps1'
    'test-live-graph' = 'tests/multiplayer/graph-cases.ps1'
    'test-live-compare' = 'tests/multiplayer/compare-cases.ps1'
    'test-live-observations' = 'tests/multiplayer/observations.ps1'
    'test-live-performance' = 'tests/multiplayer/performance-cases.ps1'
    'test-live-impairment' = 'tests/multiplayer/impairment-cases.ps1'
    'test-live-pins' = 'tests/multiplayer/pins-cases.ps1'
    'test-live-rejoin' = 'tests/multiplayer/rejoin-cases.ps1'
    'test-live-replacement' = 'tests/multiplayer/replacement-cases.ps1'
    'test-live-variants' = 'tests/multiplayer/variants-cases.ps1'
    'test-live-trace' = 'tests/multiplayer/trace-cases.ps1'
    'test-live-fixtures' = 'tests/multiplayer/runner-cases.ps1'
}
$xmakeSource = Get-Content -LiteralPath "$root/xmake.lua" -Raw
# The native Linux menu can appear before ws. Check each declaration within its task.
$xmakeTasks = @(
    @{ Name = 'ws'; Default = '"list"'; Commands = $inventory.Commands.Xmake }
    @{ Name = 'linux'; Default = 'nil'; Commands = $inventory.Commands.XmakeLinux }
)
foreach ($task in $xmakeTasks) {
    $body = [regex]::Match($xmakeSource, '(?ms)^task\("' + $task.Name + '"\)\s*(.*?)(?=^task\(|\z)').Groups[1].Value
    $menus = [regex]::Matches($body, '\{nil, "command", "v", ' + $task.Default + ', "([^"]+)"\}')
    if ($menus.Count -ne 1 -or $menus[0].Groups[1].Value -cne ($task.Commands -join ', ')) {
        throw "Xmake $($task.Name) command inventory differs."
    }
}
Assert-Content 'tools/xmake.ps1' '&\s+\$xmake\s+ws\s+-P\s+\$root\b'
$routes = @([regex]::Matches($xmakeSource, '(?m)^\s*\["((?:test-)?live-[^"]+)"\]\s*=\s*\{path\.join\(tools,\s*([^)]+)\)'))
$actualTargets = @($routes | ForEach-Object {
    $path = ($_.Groups[2].Value -split ',\s*' | ForEach-Object { $_.Trim('"') }) -join '/'
    "$($_.Groups[1].Value)=$path"
})
$expectedTargets = @($liveTargets.Keys | ForEach-Object { "$_=$($liveTargets[$_])" })
$problems = @(Compare-Cases $expectedTargets $actualTargets)
if ($problems) { throw "Xmake live script targets differ:`n$($problems -join "`n")" }

Assert-Content 'xmake.lua' 'local pins_script = path\.join\(tools,\s*"live",\s*"pins\.ps1"\)'
Assert-Content 'xmake.lua' '\["live-pin-snapshot"\]\s*=\s*\{pins_script,\s*mode\s*=\s*"-Snapshot"'
Assert-Content 'xmake.lua' '\["live-pin-verify"\]\s*=\s*\{pins_script,\s*mode\s*=\s*"-VerifySource"'
Assert-Content 'xmake.lua' '\["live-project-identity"\]\s*=\s*\{pins_script,\s*"-StageManifest",\s*mode\s*=\s*"-ProjectIdentity"'
Assert-Content 'xmake.lua' '\["live-pin-capture"\]\s*=\s*\{pins_script,\s*"-StageManifest",\s*required'
Assert-Content 'tools/wreckshop.ps1' '\$Command\s+-eq\s+''live-normalize'''
$sessionModeGuard = ($inventory.LiveSessionModes | ForEach-Object { 'mode ~= "' + $_ + '"' }) -join ' and '
Assert-Content 'xmake.lua' ('(?m)^\s*if mode and ' + [regex]::Escape($sessionModeGuard) + ' then\s*$')
$sessionModeSet = ($inventory.LiveSessionModes | ForEach-Object { "'$_'" }) -join ','
Assert-Content 'tools/live/session.ps1' ('(?m)^\s*\[ValidateSet\(' + [regex]::Escape($sessionModeSet) +
    '\)\]\[string\] \$Mode = ''Full'',\s*$')
Assert-Content 'xmake.lua' '\{nil, "incompatible-sha256", "kv", nil,'
Assert-Content 'xmake.lua' 'if mode == "Protocol" then\s+if not incompatible_digest or #incompatible_digest ~= 64 or not incompatible_digest:match\("\^%x\+\$"\) then'
Assert-Content 'xmake.lua' '(?m)^\s*elseif incompatible_digest then\r?\n\s*raise\("--incompatible-sha256 requires --mode=Protocol\."\)'
Assert-Content 'xmake.lua' 'if incompatible_digest then raise\("--incompatible-sha256 applies only to live-session\."\) end'
Assert-Content 'xmake.lua' 'if mode == "Protocol" then\s+table\.insert\(args, "-IncompatibleSha256"\)\s+table\.insert\(args, incompatible_digest:upper\(\)\)'
Assert-Content 'tools/live/session.ps1' '\[ValidatePattern\(''\\A\[0-9A-Fa-f\]\{64\}\\z''\)\]\[string\] \$IncompatibleSha256,'
Assert-Content 'tools/live/session.ps1' '\$modeIsProtocol -ne \[bool\]\$IncompatibleSha256'
Assert-Content 'tools/tests/multiplayer/frames.ps1' '\[ValidateSet\(''Blank'', ''A'', ''B'', ''BClean'', ''BCrash'', IgnoreCase = \$false\)\]'
Assert-Content 'xmake.lua' 'command\s*==\s*"build-incompatible-client"'
Assert-Content 'tools/wreckshop.ps1' '\$Command\s+-eq\s+''build-incompatible-client'''
Assert-Content 'tools/live/roles.ps1' 'client/wreckshop-client-incompatible\.exe'
Assert-Content 'game/Cargo.toml' '(?m)^test-incompatible-client\s*=\s*\["client"\]'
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
