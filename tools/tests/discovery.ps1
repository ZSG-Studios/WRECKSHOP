#Requires -Version 7.2
# Negative controls for discovery. Each case changes one thing in a disposable copy and
# requires the exact findings. Expected messages are written here, not read from the code.
$ErrorActionPreference = 'Stop'

$toolsDirectory = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $toolsDirectory
. "$toolsDirectory/discovery.ps1"
. "$toolsDirectory/addons/build.ps1"

$fixtureParent = Join-Path $root '.data/tmp'
if ([IO.Directory]::CreateDirectory($fixtureParent).Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw "Refusing a linked fixture parent: $fixtureParent"
}
$fixture = Join-Path $fixtureParent "n0reg-$([guid]::NewGuid().ToString('N'))"
if (Test-Path -LiteralPath $fixture) { throw "Fixture already exists: $fixture" }
[void][IO.Directory]::CreateDirectory($fixture)

$sources = @(git -C $root ls-files --cached --others --exclude-standard -- Cargo.toml Cargo.lock README.md game addons experiences sdk tools |
    Where-Object { Test-Path -LiteralPath "$root/$_" -PathType Leaf })
if (!$sources) { throw 'No sources to copy.' }

function New-Copy([string] $Case) {
    $copy = "$fixture/$Case"
    foreach ($source in $sources) {
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent "$copy/$source"))
        [IO.File]::Copy("$root/$source", "$copy/$source")
    }
    return $copy
}

function Edit-File([string] $Path, [string] $Old, [string] $New) {
    $text = Get-Content -LiteralPath $Path -Raw
    if (!$text.Contains($Old)) { throw "Fixture edit found nothing in ${Path}: $Old" }
    Set-Content -LiteralPath $Path -Value $text.Replace($Old, $New) -NoNewline
}

function Assert-Findings([object[]] $Actual, [string[]] $Expected) {
    $got = @($Actual | Where-Object { $_ } | Sort-Object -Unique) -join "`n"
    $want = @($Expected | Sort-Object -Unique) -join "`n"
    if ($got -cne $want) { throw "expected:`n$want`nfound:`n$got" }
}

function Add-ExtraMember([string] $Copy) {
    Edit-File "$Copy/Cargo.toml" '"game/runtime/addon-worker",' '"game/runtime/addon-worker", "game/extra",'
    [void][IO.Directory]::CreateDirectory("$Copy/game/extra")
    Set-Content -LiteralPath "$Copy/game/extra/Cargo.toml" -Value "[package]`nname = `"extra`""
}

function Add-ProbePackage([string] $Copy, [hashtable] $Inventory) {
    $path = "$Copy/addons/rust/probe"
    Copy-Item -LiteralPath "$Copy/addons/rust/movement" -Destination $path -Recurse
    Edit-File "$path/addon.toml" 'movement-rust' 'probe-rust'
    Edit-File "$path/tests/validation.toml" 'movement-abi-v2' 'probe-v1'
    $record = @(($Inventory.Packages | Where-Object Id -ceq 'movement-rust'))[0].Clone()
    $record.Id = 'probe-rust'
    $record.Path = 'addons/rust/probe'
    $record.Suite = 'probe-v1'
    $Inventory.Packages = @($Inventory.Packages) + $record
}

function Get-States([string] $Copy, [hashtable] $Before) {
    foreach ($path in $Before.Keys | Sort-Object) {
        $paths = if ($path -eq 'experiences') { @('experiences') } else { @(Get-SharedAddonInputs) + $path }
        "${path}: $(Get-ResultState $Copy $Before[$path] $paths)"
    }
}

function Get-Snapshot([string] $Copy) {
    $before = @{ experiences = Get-InputHashes $Copy 'experiences' }
    foreach ($path in 'addons/c/movement', 'addons/rust/movement') {
        $before[$path] = Get-InputHashes $Copy (@(Get-SharedAddonInputs) + $path)
    }
    return $before
}

$rust = 'addons/rust/movement'
$cases = [ordered]@{
    'positive-control' = { param($copy, $inventory)
        Assert-Findings (Compare-Inventory $copy $inventory) @() }
    'extra-member-undeclared' = { param($copy, $inventory)
        Add-ExtraMember $copy
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unexpected member game/extra' }
    'extra-member-declared' = { param($copy, $inventory)
        Add-ExtraMember $copy
        $inventory.Members = @($inventory.Members) + @{ Path = 'game/extra'; Name = 'extra'; State = 'current' }
        Assert-Findings (Compare-Inventory $copy $inventory) @() }
    'missing-member' = { param($copy, $inventory)
        Edit-File "$copy/Cargo.toml" '"game/runtime/addon-worker",' ''
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: missing member game/runtime/addon-worker' }
    'package-moved-declared' = { param($copy, $inventory)
        Rename-Item -LiteralPath "$copy/$rust" -NewName 'walk'
        ($inventory.Packages | Where-Object Id -ceq 'movement-rust').Path = 'addons/rust/walk'
        Assert-Findings (Compare-Inventory $copy $inventory) @() }
    'package-moved-undeclared' = { param($copy, $inventory)
        Rename-Item -LiteralPath "$copy/$rust" -NewName 'walk'
        Assert-Findings (Compare-Inventory $copy $inventory) @(
            'inventory: unexpected package movement-rust at addons/rust/walk'
            'inventory: missing package movement-rust at addons/rust/movement') }
    'second-suite-declared' = { param($copy, $inventory)
        Add-ProbePackage $copy $inventory
        $inventory.Suites = @($inventory.Suites) + @{ Id = 'probe-v1'; State = 'current'; Runner = 'worker'; Cases = @('probe') }
        Assert-Findings (Compare-Inventory $copy $inventory) @() }
    'second-suite-undeclared' = { param($copy, $inventory)
        Add-ProbePackage $copy $inventory
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unknown suite probe-v1 in addons/rust/probe/tests/validation.toml' }
    'unknown-suite' = { param($copy, $inventory)
        Edit-File "$copy/$rust/tests/validation.toml" 'movement-abi-v2' 'nope'
        Assert-Findings (Compare-Inventory $copy $inventory) "inventory: unknown suite nope in $rust/tests/validation.toml" }
    'missing-suite' = { param($copy, $inventory)
        Remove-Item -LiteralPath "$copy/$rust/tests/validation.toml"
        Assert-Findings (Compare-Inventory $copy $inventory) "inventory: missing input $rust/tests/validation.toml" }
    'missing-source' = { param($copy, $inventory)
        Remove-Item -LiteralPath "$copy/$rust/shared/src/bridge.rs"
        Assert-Findings (Compare-Inventory $copy $inventory) "inventory: missing input $rust/shared/src/bridge.rs" }
    'omitted-language' = { param($copy, $inventory)
        Remove-Item -LiteralPath "$copy/addons/zig/movement" -Recurse
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: missing package movement-zig at addons/zig/movement' }
    'duplicate-package' = { param($copy, $inventory)
        Copy-Item -LiteralPath "$copy/$rust" -Destination "$copy/addons/rust/second" -Recurse
        Assert-Findings (Compare-Inventory $copy $inventory) @(
            'inventory: unexpected package movement-rust at addons/rust/second'
            'inventory: duplicate package movement-rust') }
    'duplicate-case' = { param($copy, $inventory)
        ($inventory.Suites | Where-Object Id -ceq 'movement-abi-v2').Cases = 'shared-worker-fixture', 'shared-worker-fixture'
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: duplicate case movement-abi-v2/shared-worker-fixture' }
    'unreadable-manifest' = { param($copy, $inventory)
        Add-Content -LiteralPath "$copy/$rust/addon.toml" -Value 'extra = 1'
        Assert-Findings (Compare-Inventory $copy $inventory) @(
            "inventory: unreadable line in $rust/addon.toml: extra = 1"
            "inventory: missing package movement-rust at $rust") }
    'changed-experience' = { param($copy, $inventory)
        Edit-File "$copy/experiences/movement/experience.toml" '0.1.0' '0.2.0'
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: mismatch experiences/movement/experience.toml: version' }
    'pending-member-early' = { param($copy, $inventory)
        [void][IO.Directory]::CreateDirectory("$copy/experiences/blank")
        Set-Content -LiteralPath "$copy/experiences/blank/experience.toml" -Value 'id = "blank"'
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unexpected experience blank at experiences/blank' }
    'unknown-addon-cli' = {
        $validation = "$root/.data/validation"
        $before = @(Get-ChildItem -LiteralPath $validation -Recurse -Directory -ErrorAction SilentlyContinue).Count
        $output = & pwsh -NoProfile -File "$toolsDirectory/wreckshop.ps1" check-addon movement-nope 2>&1 | Out-String
        if (!$LASTEXITCODE -or $output -cnotmatch 'unknown addon movement-nope') { throw "not refused: $output" }
        $after = @(Get-ChildItem -LiteralPath $validation -Recurse -Directory -ErrorAction SilentlyContinue).Count
        if ($after -ne $before) { throw 'A refused addon created a run.' } }
    'result-duplicate' = {
        Assert-Findings (Compare-Cases 'a', 'b' 'a', 'a', 'b') 'results: duplicate case a' }
    'result-missing' = {
        Assert-Findings (Compare-Cases 'a', 'b' 'a') 'results: missing case b' }
    'result-unexpected' = {
        Assert-Findings (Compare-Cases 'a' 'a', 'z') 'results: unexpected case z' }
    'result-none' = {
        Assert-Findings (Compare-Cases 'a' @()) 'results: no cases executed' }
    'changed-package-input' = { param($copy)
        $before = Get-Snapshot $copy
        Add-Content -LiteralPath "$copy/$rust/shared/src/addon.rs" -Value '// changed'
        Assert-Findings (Get-States $copy $before) @(
            'addons/c/movement: current'
            "${rust}: stale: $rust/shared/src/addon.rs"
            'experiences: current') }
    'changed-shared-input' = { param($copy)
        $before = Get-Snapshot $copy
        Add-Content -LiteralPath "$copy/sdk/abi/abi.h" -Value '// changed'
        Assert-Findings (Get-States $copy $before) @(
            'addons/c/movement: stale: sdk/abi/abi.h'
            "${rust}: stale: sdk/abi/abi.h"
            'experiences: current') }
    'unrelated-change' = { param($copy)
        $before = Get-Snapshot $copy
        Add-Content -LiteralPath "$copy/README.md" -Value 'changed'
        Assert-Findings (Get-States $copy $before) @(
            'addons/c/movement: current', "${rust}: current", 'experiences: current') }
    'runtime-key-refresh' = { param($copy)
        $keys = { foreach ($name in 'quickjs', 'luau', 'dotnet') { Get-RuntimeKey $copy $name } }
        $before = @(& $keys)
        $header = "$copy/sdk/abi/abi.h"
        $original = [IO.File]::ReadAllBytes($header)
        Add-Content -LiteralPath $header -Value '// changed'
        $changed = @(& $keys)
        if ($changed[0] -ceq $before[0] -or $changed[1] -ceq $before[1]) { throw 'A consumed header kept the cached build.' }
        if ($changed[2] -cne $before[2]) { throw 'The managed runtime does not consume abi.h.' }
        [IO.File]::WriteAllBytes($header, $original)
        if ((@(& $keys) -join ',') -cne ($before -join ',')) { throw 'Restoring the header did not restore the key.' } }
}

$executed = @()
$failed = @()
try {
    foreach ($name in $cases.Keys) {
        try {
            & $cases[$name] (New-Copy $name) (Get-Inventory)
            Write-Output "PASS $name"
        } catch {
            $failed += $name
            Write-Output "FAIL $name"
            Write-Output $_.Exception.Message
        }
        $executed += $name
    }
} finally {
    $item = Get-Item -LiteralPath $fixture
    if ($item.Parent.FullName -ne [IO.Path]::GetFullPath($fixtureParent) -or
        $item.Name -cnotmatch '^n0reg-[0-9a-f]{32}$' -or
        ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Refusing to remove unverified fixture: $fixture"
    }
    Remove-Item -LiteralPath $item.FullName -Recurse -Force
}

$expected = @((Get-Inventory).Suites | Where-Object Id -ceq 'discovery').Cases
$problems = @(Compare-Cases $expected $executed)
if ($failed -or $problems) { throw "Discovery controls failed: $(@($failed) + $problems -join ', ')" }
Write-Output "Discovery verified: $($executed.Count) of $($expected.Count) controls."
