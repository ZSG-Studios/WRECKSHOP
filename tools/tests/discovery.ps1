#Requires -Version 7.2
# Negative controls for discovery. Each case changes one thing in a disposable copy and
# requires the exact findings. Expected messages are written here, not read from the code.
$ErrorActionPreference = 'Stop'

$toolsDirectory = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $toolsDirectory
. "$toolsDirectory/workspace.ps1"
. "$toolsDirectory/discovery.ps1"
. "$toolsDirectory/addons/build.ps1"

$fixtureParent = Join-Path $data 'tmp'
if ([IO.Directory]::CreateDirectory($fixtureParent).Attributes -band [IO.FileAttributes]::ReparsePoint) {
    throw "Refusing a linked fixture parent: $fixtureParent"
}
$fixture = Join-Path $fixtureParent "n0reg-$([guid]::NewGuid().ToString('N'))"
if (Test-Path -LiteralPath $fixture) { throw "Fixture already exists: $fixture" }
[void][IO.Directory]::CreateDirectory($fixture)

# Controls make real commits, so the user's and the system's Git settings must not reach them.
$gitEnvironment = $env:GIT_CONFIG_GLOBAL, $env:GIT_CONFIG_NOSYSTEM
Set-Content -LiteralPath "$fixture/gitignore" -Value '' -NoNewline
Set-Content -LiteralPath "$fixture/gitconfig" -Value "[core]`nexcludesFile = `"$($fixture.Replace('\', '/'))/gitignore`"`nattributesFile = `"$($fixture.Replace('\', '/'))/gitignore`""
$env:GIT_CONFIG_GLOBAL = "$fixture/gitconfig"
$env:GIT_CONFIG_NOSYSTEM = '1'

$sources = @(git -C $root ls-files --cached --others --exclude-standard -- Cargo.toml Cargo.lock README.md .cargo xmake.lua markdowns/plan/delivery.md game addons experiences sdk tools |
    Where-Object { Test-Path -LiteralPath "$root/$_" -PathType Leaf })
if (!$sources) { throw 'No sources to copy.' }

function New-Copy([string] $Case) {
    $copy = "$fixture/$Case"
    foreach ($source in $sources) {
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent "$copy/$source"))
        [IO.File]::Copy("$root/$source", "$copy/$source")
    }
    # Stands for the vendored engine, which is too large to copy.
    [void][IO.Directory]::CreateDirectory("$copy/engine/wasmtime/crates/wasmtime/src")
    Set-Content -LiteralPath "$copy/engine/wasmtime/crates/wasmtime/Cargo.toml" -Value "[package]`nname = `"wasmtime`"`nversion = `"0.0.0`"`n[workspace]"
    Set-Content -LiteralPath "$copy/engine/wasmtime/crates/wasmtime/src/lib.rs" -Value ''
    return $copy
}

function Invoke-Git([string] $Path) {
    git -C $Path -c core.autocrlf=false -c user.name=control -c user.email=control@example.invalid @args 2>&1 | Out-Null
    if ($LASTEXITCODE) { throw "git $args failed in $Path" }
}

# What Cargo prints for one test binary whose tests all pass.
function Get-StubBlock([string] $Binary, [string[]] $Names) {
    "     Running unittests main.rs (.data\build\debug\deps\$Binary-0123456789abcdef.exe)"
    "running $($Names.Count) tests"
    foreach ($name in $Names) { "test $name ... ok" }
    "test result: ok. $($Names.Count) passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.01s"
}

# A copy whose launcher runs for real while Cargo and the version tools are stand-ins.
# The worker count comes from the frozen list, so adding a test changes one file.
$workers = @((Get-Inventory).UnitTests.wreckshop_worker).Count

function New-Launcher([string] $Copy) {
    $inventory = Get-Inventory
    $names = if ($inventory.UnitTests -is [hashtable]) { $inventory.UnitTests.Clone() } else { @{} }
    if ($IsWindows) {
        $names.wreckshop = @($names.wreckshop) + @($inventory.WindowsContactDenialStartupUnitTests) +
            @($inventory.WindowsClientPeerObservationUnitTests) +
            @($inventory.WindowsClientScriptLoadWitnessUnitTests) + @($inventory.WindowsSharedScriptLoadWireUnitTests)
    }
    $names.wreckshop = @($names.wreckshop) + @($inventory.SharedPeerWireUnitTests)
    $lines = foreach ($binary in 'wreckshop', 'wreckshop_worker', 'cli', 'wreckshop_dotnet_pack', 'wreckshop_world', 'world') { Get-StubBlock $binary $names[$binary] }
    Set-Content -LiteralPath "$Copy/tools/stub-test.txt" -Value $lines
    Set-Content -LiteralPath "$Copy/tools/stub-catalog.txt" -Value (Get-Inventory).Catalog
    Set-Content -LiteralPath "$Copy/tools/cargo.ps1" -Value @'
if ($args -contains 'run') {
    if (Test-Path "$PSScriptRoot/stub-catalog-throws") { throw 'catalog cannot start' }
    # Cargo takes an option before '--' as its own.
    $separator = [array]::IndexOf($args, '--')
    if ($separator -lt 0 -or [array]::IndexOf($args, '--catalog') -le $separator) {
        [Console]::Error.WriteLine("error: unexpected argument '--catalog' found")
        exit 1
    }
    Get-Content "$PSScriptRoot/stub-catalog.txt"
    if (Test-Path "$PSScriptRoot/stub-catalog-exit") { exit 3 }
} elseif ($args -contains 'test') {
    # The abi stand-in prints the whole workspace unless the command names the worker's package.
    $whole = "$PSScriptRoot/stub-test-workspace.txt"
    $worker = "$args" -cmatch '(^| )-p wreckshop-worker( |$)'
    Get-Content $(if ($worker -or !(Test-Path $whole)) { "$PSScriptRoot/stub-test.txt" } else { $whole })
    if (Test-Path "$PSScriptRoot/stub-test-exit") { exit 101 }
}
exit 0
'@
    Add-Content -LiteralPath "$Copy/tools/runs.ps1" -Value @'

function Get-ToolVersion { 'stub 1.0' }
function Get-ArtifactHash { 'AB' }
'@
    # The copy has no toolchain to check.
    Add-Content -LiteralPath "$Copy/tools/windows/toolchain.ps1" -Value 'function Assert-RecordedCompiler { }'
    Invoke-Git $Copy init -q
    Invoke-Git $Copy add -A
    Invoke-Git $Copy commit -q -m control
}

# Runs the copied launcher and reads back the newest receipt of one subject.
function Invoke-Launcher([string] $Copy, [string] $Subject, [string[]] $Arguments) {
    $output = & pwsh -NoProfile -File "$Copy/tools/wreckshop.ps1" @Arguments 2>&1 | Out-String
    $exit = $LASTEXITCODE
    $receipt = if ($Subject) {
        Get-ChildItem -LiteralPath "$Copy/.data/validation/$Subject" -Recurse -Filter result.json -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTimeUtc | Select-Object -Last 1 | Get-Content -Raw | ConvertFrom-Json
    }
    return [pscustomobject]@{ Exit = $exit; Output = $output; Receipt = $receipt }
}

# Changes the stand-in test output, runs 'test' and requires the verdict and message.
function Assert-TestRun([string] $Copy, [string] $Old, [string[]] $New, [string] $Message) {
    New-Launcher $Copy
    if ($Old) { Edit-WorkerBlock $Copy $Old ($New -join "`n") }
    $run = Invoke-Launcher $Copy 'workspace/test' 'test'
    if (!$Message) {
        if ($run.Exit -or $run.Receipt.result -ne 'pass') { throw "expected a pass: $($run.Output)" }
    } elseif (!$run.Exit -or $run.Receipt.result -ne 'fail' -or !"$($run.Receipt.error)".Contains($Message)) {
        throw "expected '$Message', exit $($run.Exit), receipt $($run.Receipt.result): $($run.Receipt.error)"
    }
}

function Add-ToWorkerBlock([string] $Copy, [string] $Line) {
    $last = 'test check::tests::separate_stores_do_not_share_memory_or_fuel ... ok'
    Edit-WorkerBlock $Copy $last "$last`n$Line"
    Edit-WorkerBlock $Copy "running $workers tests" "running $($workers + 1) tests"
}

# Binaries can share a count line: "6 passed;" is also the end of "16 passed;".
function Edit-WorkerBlock([string] $Copy, [string] $Old, [string] $New) {
    $path = "$Copy/tools/stub-test.txt"
    $text = Get-Content -LiteralPath $path -Raw
    $block = [regex]::Match($text, '(?s)deps\\wreckshop_worker-.*?(?=\s+Running |\z)')
    if (!$block.Success -or !$block.Value.Contains($Old)) { throw "Fixture edit found nothing in the worker block: $Old" }
    $text = $text.Remove($block.Index, $block.Length).Insert($block.Index, $block.Value.Replace($Old, $New))
    Set-Content -LiteralPath $path -Value $text -NoNewline
}

# What a failed control saw, so a failure that does not repeat still explains itself.
function Format-Run($Run) {
    return "exit $($Run.Exit)`nreceipt $($Run.Receipt | ConvertTo-Json -Depth 8 -Compress)`n$($Run.Output)"
}

# A launcher whose stand-in builder leaves a receipt and a worker log per guest, both ready to edit.
# Its Cargo prints only the worker's binaries, and only for 'test -p wreckshop-worker'. -Foreign adds another
# crate's tests before, between and after them, each named like the worker's case C6.
function New-AbiLauncher([string] $Copy, [switch] $Foreign) {
    New-Launcher $Copy
    $names = (Get-Inventory).UnitTests
    Copy-Item -LiteralPath "$Copy/tools/stub-test.txt" -Destination "$Copy/tools/stub-test-workspace.txt"
    Set-Content -LiteralPath "$Copy/tools/stub-test.txt" -Value @(
        if ($Foreign) { Get-StubBlock 'foreign_before' 'c6_lent' }
        Get-StubBlock 'wreckshop_worker' $names.wreckshop_worker
        if ($Foreign) { Get-StubBlock 'foreign_between' 'c6_lent' }
        Get-StubBlock 'cli' $names.cli
        if ($Foreign) { Get-StubBlock 'foreign_after' 'c6_lent' })
    [void][IO.Directory]::CreateDirectory("$Copy/tools/stub-guests")
    $wire = @(1..16 | ForEach-Object { "V$_" }) + @(1..35 | ForEach-Object { "R$_" })
    foreach ($package in (Get-Inventory).Packages | Where-Object State -eq 'current') {
        Set-Content -LiteralPath "$Copy/tools/stub-guests/$($package.Id).log" -Value @(
            "CASES $($wire -join ' ')", '16 accepted, 35 refused, 35 recovered')
    }
    Set-Content -LiteralPath "$Copy/tools/addons/build.ps1" -Value @'
function Build-Addons($Packages, $Targets, $Inventory, [switch] $Verify) {
    foreach ($package in $Packages) {
        $log = "$PSScriptRoot/../stub-guests/$($package.Id).log"
        if (!(Test-Path -LiteralPath $log)) { continue }
        $paths = Get-RunPaths $package.Path
        $receipt = New-RunReceipt $package.Path $launcherInvocation
        $receipt.result = 'pass'
        $receipt.exitCode = 0
        if ((Get-Content -LiteralPath $log -Raw) -clike 'broken*') { $receipt.result = 'fail'; $receipt.error = 'wreckshop-worker.exe failed with code 1' }
        [void][IO.Directory]::CreateDirectory($paths.logs)
        Copy-Item -LiteralPath $log -Destination "$($paths.logs)/test.log"
        Write-RunReceipt $paths $receipt
        [ordered]@{ addon = $package.Id; result = $receipt.result }
    }
}
'@
}

$foreignFindings = 'before', 'between', 'after' | ForEach-Object { "results: unexpected case foreign_${_}: c6_lent" }

# Runs 'abi' and requires exactly these problems, or a pass when there are none.
function Assert-AbiRun([string] $Copy, [string[]] $Problems) {
    $run = Invoke-Launcher $Copy 'game/runtime/addon-worker/abi' 'abi'
    if ([bool]$run.Exit -ne [bool]$Problems -or $run.Receipt.result -cne $(if ($Problems) { 'fail' } else { 'pass' })) {
        throw "wrong verdict: $(Format-Run $run)"
    }
    Assert-Findings @("$($run.Receipt.error)" -split "`n") $Problems
    return $run.Receipt
}

# A refused toolchain must leave a failed receipt, or an older pass stays the newest one.
function Assert-RefusedReceipt([string] $Copy, [string] $Subject, [string[]] $Command) {
    New-Launcher $Copy
    Add-Content -LiteralPath "$Copy/tools/windows/toolchain.ps1" -Value "function Assert-RecordedCompiler { throw 'toolchain refused' }"
    Add-Content -LiteralPath "$Copy/tools/runs.ps1" -Value "function Get-ToolVersion { Assert-RecordedCompiler; 'stub 1.0' }"
    $run = Invoke-Launcher $Copy $Subject $Command
    if (!$run.Exit -or $run.Receipt.result -cne 'fail' -or "$($run.Receipt.error)$($run.Receipt.problems)" -cnotmatch 'toolchain refused') {
        throw (Format-Run $run)
    }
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
    Set-Content -LiteralPath "$Copy/game/extra/Cargo.toml" -Value "[package]`nname = `"extra`"`nversion = `"0.0.0`""
    [void][IO.Directory]::CreateDirectory("$Copy/game/extra/src")
    Set-Content -LiteralPath "$Copy/game/extra/src/lib.rs" -Value ''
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
        $paths = if ($path -eq 'experiences') { @('experiences') } else { @(Get-CaseInputs $path) }
        "${path}: $(Get-ResultState $Copy $Before[$path] $paths)"
    }
}

function Get-CaseInputs([string] $Path) {
    Get-AddonInputs ((Get-Inventory).Packages | Where-Object Path -ceq $Path) 'direct'
}

function Get-Snapshot([string] $Copy) {
    $before = @{ experiences = Get-InputHashes $Copy 'experiences' }
    foreach ($path in 'addons/c/movement', 'addons/rust/movement') {
        $before[$path] = Get-InputHashes $Copy (Get-CaseInputs $path)
    }
    return $before
}

$rust = 'addons/rust/movement'
# Read fixture case declarations without running their scripts.
function Read-Stage1FixtureCases([string] $Root, [string] $File, [string] $Pattern) {
    $text = Get-Content -LiteralPath "$Root/tools/tests/multiplayer/$File" -Raw
    [regex]::Matches($text, $Pattern) | ForEach-Object { $_.Groups[1].Value }
}

function Confirm-RejoinFixtureDeclarations([string] $Text, [hashtable] $Expected) {
    $plans = @([regex]::Matches($Text, '(?m)^foreach \(\$proof in ''([^'']+)'',''([^'']+)''\)') | ForEach-Object {
        $_.Groups[1].Value
        $_.Groups[2].Value
    })
    $legacy = @([regex]::Matches($Text, "(?m)^    @\{Proof='([^']+)'; Expected='([^']+)'") | ForEach-Object {
        $_.Groups[1].Value + '|' + $_.Groups[2].Value
    })
    $native = @([regex]::Matches($Text, "(?m)^    @\{Expected='([^']+)'; Change=") | ForEach-Object {
        $_.Groups[1].Value
    })
    $receiptBlocks = [regex]::Matches($Text, '(?ms)^\$receiptCases\s*=\s*@\(\r?\n(?<rows>.*?)^\)\r?$')
    if ($receiptBlocks.Count -ne 1) { throw 'Expected one rejoin receipt declaration block.' }
    $receipts = @([regex]::Matches($receiptBlocks[0].Groups['rows'].Value, "(?mi)^\s*@\{\s*Id\s*=\s*'([^']+)'") | ForEach-Object {
        $_.Groups[1].Value
    })
    if (($plans -join [char]10) -cne ($Expected.Cases -join [char]10) -or
        ($legacy -join [char]10) -cne ($Expected.LegacyDisproofs -join [char]10) -or
        ($native -join [char]10) -cne ($Expected.NativeDisproofs -join [char]10) -or
        ($receipts -join [char]10) -cne ($Expected.ReceiptCases -join [char]10) -or
        [regex]::Matches($Text, '(?m)^[''"]' + [regex]::Escape($Expected.ReceiptSummary) + '[''"]\r?$').Count -ne 1) {
        throw 'Rejoin declarations differ from the frozen inventory.'
    }
}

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
    'experience-no-suite' = { param($copy, $inventory)
        ($inventory.Experiences | Where-Object Id -ceq 'movement').Remove('SuitePending')
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: experience movement needs exactly one of Suite or SuitePending' }
    'experience-both-suites' = { param($copy, $inventory)
        $record = $inventory.Experiences | Where-Object Id -ceq 'movement'
        $record.Suite = 'movement-live'
        [void][IO.Directory]::CreateDirectory("$copy/experiences/movement/tests")
        Set-Content -LiteralPath "$copy/experiences/movement/tests/validation.toml" -Value 'suite = "movement-live"'
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: experience movement needs exactly one of Suite or SuitePending' }
    'pending-member-early' = { param($copy, $inventory)
        ($inventory.Experiences | Where-Object Id -ceq 'blank').State = 'pending'
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unexpected experience blank at experiences/blank' }
    'member-single-quoted' = { param($copy, $inventory)
        Edit-File "$copy/Cargo.toml" '"game/runtime/addon-worker",' "'game/extra', `"game/runtime/addon-worker`","
        [void][IO.Directory]::CreateDirectory("$copy/game/extra/src")
        Set-Content -LiteralPath "$copy/game/extra/Cargo.toml" -Value "[package]`nname = `"extra`"`nversion = `"0.0.0`""
        Set-Content -LiteralPath "$copy/game/extra/src/lib.rs" -Value ''
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unexpected member game/extra' }
    'member-path-dependency' = { param($copy, $inventory)
        [void][IO.Directory]::CreateDirectory("$copy/game/shared/extra/src")
        Set-Content -LiteralPath "$copy/game/shared/extra/Cargo.toml" -Value "[package]`nname = `"wreckshop-extra`"`nversion = `"0.0.0`""
        Set-Content -LiteralPath "$copy/game/shared/extra/src/lib.rs" -Value ''
        Add-Content -LiteralPath "$copy/game/Cargo.toml" -Value "`n[dependencies.wreckshop-extra]`npath = `"shared/extra`""
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unexpected member game/shared/extra' }
    'member-renamed' = { param($copy, $inventory)
        Edit-File "$copy/game/Cargo.toml" "[package]`nname = `"wreckshop`"" "[package]`nname = `"renamed`""
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: mismatch game/Cargo.toml: name' }
    'empty-source' = { param($copy, $inventory)
        Set-Content -LiteralPath "$copy/$rust/shared/src/bridge.rs" -Value '' -NoNewline
        Assert-Findings (Compare-Inventory $copy $inventory) "inventory: empty input $rust/shared/src/bridge.rs" }
    'validation-extra-key' = { param($copy, $inventory)
        Add-Content -LiteralPath "$copy/$rust/tests/validation.toml" -Value 'cases = ["skip-me"]'
        Assert-Findings (Compare-Inventory $copy $inventory) "inventory: mismatch $rust/tests/validation.toml: cases" }
    'extra-source' = { param($copy, $inventory)
        Set-Content -LiteralPath "$copy/$rust/shared/src/extra.rs" -Value '// extra'
        Assert-Findings (Compare-Inventory $copy $inventory) "inventory: unexpected file $rust/shared/src/extra.rs" }
    'extra-tests-file' = { param($copy, $inventory)
        Set-Content -LiteralPath "$copy/$rust/tests/more.toml" -Value 'suite = "nope"'
        Assert-Findings (Compare-Inventory $copy $inventory) "inventory: unexpected file $rust/tests/more.toml" }
    'duplicate-record' = { param($copy, $inventory)
        $inventory.Packages = @($inventory.Packages) + ($inventory.Packages | Where-Object Id -ceq 'movement-zig')
        Assert-Findings (Compare-Inventory $copy $inventory) @(
            'inventory: duplicate record package ID movement-zig'
            'inventory: duplicate record package path addons/zig/movement') }
    'commands-drift' = { param($copy, $inventory)
        Edit-File "$copy/xmake.lua" 'run-history, upstream' 'upstream'
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: mismatch xmake.lua: commands' }
    'checks-drift' = { param($copy, $inventory)
        ($inventory.Checks | Where-Object Id -ceq 'N0').Lead = 'Nobody'
        $found = @(Compare-Inventory $copy $inventory)
        if (!($found -clike 'inventory: unexpected check N0|Nobody|*') -or !($found -clike 'inventory: missing check N0|*')) {
            throw "found:`n$($found -join "`n")"
        } }
    'test-expected-run' = { param($copy)
        Assert-TestRun $copy '' @() '' }
    'test-listed-should-panic' = { param($copy)
        Assert-TestRun $copy 'test tests::accepts_an_empty_wasm_module ... ok' 'test tests::accepts_an_empty_wasm_module - should panic ... ok' '' }
    'test-ignored-extra' = { param($copy)
        New-Launcher $copy
        Add-ToWorkerBlock $copy 'test tests::sneaky ... ignored'
        Edit-WorkerBlock $copy "$workers passed; 0 failed; 0 ignored" "$workers passed; 0 failed; 1 ignored"
        $run = Invoke-Launcher $copy 'workspace/test' 'test'
        if (!$run.Exit -or !"$($run.Receipt.error)".Contains('results: ignored case wreckshop_worker: tests::sneaky') -or
            $run.Receipt.skipped[0].reason -ne 'missing: Cargo printed no reason') { throw "passed or unexplained: $(Format-Run $run)" } }
    'test-should-panic-extra' = { param($copy)
        New-Launcher $copy
        Add-ToWorkerBlock $copy 'test tests::boom - should panic ... ok'
        Edit-WorkerBlock $copy "$workers passed;" "$($workers + 1) passed;"
        $run = Invoke-Launcher $copy 'workspace/test' 'test'
        if (!$run.Exit -or !"$($run.Receipt.error)".Contains('results: unexpected case wreckshop_worker: tests::boom')) { throw $run.Output } }
    'test-doc-extra' = { param($copy)
        New-Launcher $copy
        Add-Content -LiteralPath "$copy/tools/stub-test.txt" -Value @(
            '   Doc-tests wreckshop_world', 'running 1 test', 'test game/shared/world/src/lib.rs - f (line 3) ... ok'
            'test result: ok. 1 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out')
        $run = Invoke-Launcher $copy 'workspace/test' 'test'
        if (!$run.Exit -or !"$($run.Receipt.error)".Contains('results: unexpected case doc:wreckshop_world: game/shared/world/src/lib.rs - f (line 3)')) { throw $run.Output } }
    'test-shared-name' = { param($copy)
        foreach ($binary in 'wreckshop = @(', 'wreckshop_worker = @(') {
            Edit-File "$copy/tools/tests/expected.psd1" $binary "$binary`n            'tests::same'"
        }
        New-Launcher $copy
        Add-ToWorkerBlock $copy 'test tests::same ... ok'
        Edit-WorkerBlock $copy "$workers passed;" "$($workers + 1) passed;"
        $run = Invoke-Launcher $copy 'workspace/test' 'test'
        if (!$run.Exit -or !"$($run.Receipt.error)".Contains('results: missing case wreckshop: tests::same')) { throw $run.Output } }
    'test-total-mismatch' = { param($copy)
        Assert-TestRun $copy "$workers passed;" "$($workers + 1) passed;" "results: wreckshop_worker lists $workers tests, Cargo announced $workers and totalled $($workers + 1)" }
    'catalog-arguments' = { param($copy)
        New-Launcher $copy
        $run = Invoke-Launcher $copy 'workspace/test' 'test'
        if ($run.Exit -or $run.Receipt.result -cne 'pass') { throw "catalog not run: $(Format-Run $run)" } }
    'catalog-step-failure' = { param($copy)
        New-Launcher $copy
        Set-Content -LiteralPath "$copy/tools/stub-catalog-throws" -Value 'x'
        $run = Invoke-Launcher $copy 'workspace/test' 'test'
        if (!$run.Exit -or $run.Receipt.result -ne 'fail' -or !"$($run.Receipt.error)".Contains('catalog cannot start')) {
            throw "no failed receipt: $($run.Output)"
        } }
    'receipt-missing-tool' = { param($copy)
        New-Launcher $copy
        Add-Content -LiteralPath "$copy/tools/runs.ps1" -Value "function Get-ToolVersion { 'missing: stub has no tool' }"
        $run = Invoke-Launcher $copy 'workspace/test' 'test'
        if (!$run.Exit -or !"$($run.Receipt.error)".Contains('build.compiler') -or
            $run.Receipt.build.compiler -ne 'missing: stub has no tool') { throw $run.Output } }
    'receipt-refused-abi' = { param($copy)
        Assert-RefusedReceipt $copy 'game/runtime/addon-worker/abi' 'abi' }
    'receipt-refused-startup' = { param($copy)
        Assert-RefusedReceipt $copy 'experiences/blank/startup' 'startup', 'blank' }
    'receipt-refused-world' = { param($copy)
        Assert-RefusedReceipt $copy 'game/platform/world' 'world' }
    'receipt-refused-toolchain' = { param($copy)
        New-Launcher $copy
        # Asking a program for its version starts it, so a refused toolchain must not be asked.
        Add-Content -LiteralPath "$copy/tools/windows/toolchain.ps1" -Value "function Assert-RecordedCompiler { throw 'toolchain refused' }"
        Add-Content -LiteralPath "$copy/tools/runs.ps1" -Value "function Get-ToolVersion { [IO.File]::WriteAllText('$copy/started', ''); 'stub 1.0' }"
        $run = Invoke-Launcher $copy 'workspace/test' 'test'
        if (!$run.Exit -or $run.Receipt.result -cne 'fail' -or $run.Receipt.error -cne 'toolchain refused' -or
            (Test-Path -LiteralPath "$copy/started")) { throw (Format-Run $run) } }
    'check-missing-target' = { param($copy)
        New-Launcher $copy
        Edit-File "$copy/tools/addons/catalog.psd1" "Id = 'zig';" "Id = 'gone';"
        $run = Invoke-Launcher $copy 'workspace/addons' 'addons'
        if (!$run.Exit -or $run.Receipt.counts.expected -ne 9 -or
            $run.Output -cnotmatch 'No compiler target for movement-zig') { throw $run.Output } }
    'guest-timeout' = { param($copy)
        New-Launcher $copy
        Add-Content -LiteralPath "$copy/tools/addons/direct.ps1" -Value @'

function Build-DirectGuest([string] $Id, [string] $OutputPath) { Set-Content -LiteralPath $OutputPath -Value 'guest' }
'@
        # The real matrix and limit, with a program that never finishes in place of the worker.
        Edit-File "$copy/tools/addons/build.ps1" '$workerSeconds = 600' '$workerSeconds = 3'
        Edit-File "$copy/tools/addons/build.ps1" 'Invoke-Bounded $workerSeconds $worker $fixtureArgs' `
            'Invoke-Bounded $workerSeconds (Get-Process -Id $PID).Path @(''-NoProfile'', ''-c'', ''Start-Sleep 120'')'
        $run = Invoke-Launcher $copy 'addons/rust/movement' 'check-addon', 'movement-rust'
        if (!$run.Exit -or $run.Receipt.result -cne 'fail' -or !$run.Receipt.exitCode -or
            !"$($run.Receipt.error)".Contains('did not finish within 3 seconds and was stopped')) {
            throw "no timeout failure: exit $($run.Exit), $($run.Receipt.result), $($run.Receipt.error)"
        } }
    'stale-report' = { param($copy)
        New-Launcher $copy
        $null = Invoke-Launcher $copy '' 'test'
        $state = { (Invoke-Launcher $copy '' 'stale').Output.Trim() }
        $now = & $state
        if ($now -cnotmatch '^workspace/test/\S+ current$') { throw "fresh receipt: $now" }
        foreach ($file in 'engine/wasmtime/crates/wasmtime/src/lib.rs', '.cargo/config.toml', 'tools/cargo.ps1', 'tools/wreckshop.ps1',
                'tools/addons/dotnet/pack/src/main.rs') {
            $original = [IO.File]::ReadAllBytes("$copy/$file")
            Add-Content -LiteralPath "$copy/$file" -Value '# changed'
            $now = & $state
            $expected = if ($file -clike 'engine/*') { 'engine' }
                elseif ($file -clike 'tools/addons/dotnet/pack/*') { 'tools/addons/dotnet/pack' }
                else { $file }
            if ($now -cnotmatch " stale: $([regex]::Escape($expected))") { throw "after $file changed: $now" }
            [IO.File]::WriteAllBytes("$copy/$file", $original)
        }
        $now = & $state
        if ($now -cnotmatch ' current$') { throw "restored: $now" } }
    'diff-unicode-name' = { param($copy)
        . "$toolsDirectory/runs.ps1"
        Invoke-Git $copy init -q
        Invoke-Git $copy add -A
        Invoke-Git $copy commit -q -m control
        $clean = Get-DiffIdentity $copy
        $name = "caf$([char]0xE9).txt"
        Set-Content -LiteralPath "$copy/$name" -Value 'one'
        $one = Get-DiffIdentity $copy
        Set-Content -LiteralPath "$copy/$name" -Value 'two'
        $two = Get-DiffIdentity $copy
        if ($one -ceq $clean -or $two -ceq $one) { throw 'An untracked file did not change the identity.' } }
    'diff-git-failure' = { param($copy)
        . "$toolsDirectory/runs.ps1"
        Set-Content -LiteralPath "$copy/.git" -Value 'gitdir: nowhere'
        try { $null = Get-DiffIdentity $copy } catch { return }
        throw 'A failing Git looked like a clean tree.' }
    'unknown-package-language' = { param($copy, $inventory)
        ($inventory.Packages | Where-Object Id -ceq 'movement-zig').Language = 'zog'
        Edit-File "$copy/addons/zig/movement/addon.toml" 'language = "zig"' 'language = "zog"'
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unknown language zog for package movement-zig' }
    'layout-inputs-stale' = { param($copy, $inventory)
        foreach ($file in $inventory.Files | Where-Object { !(Test-Path -LiteralPath "$copy/$_") }) {
            [void][IO.Directory]::CreateDirectory((Split-Path -Parent "$copy/$file"))
            Set-Content -LiteralPath "$copy/$file" -Value 'stand-in'
        }
        Invoke-Git $copy init -q
        Invoke-Git $copy add -A
        Invoke-Git $copy commit -q -m control
        $paths = @(Get-LayoutInputs $inventory)
        $inputs = Get-InputHashes $copy $paths
        Assert-Findings (Get-ResultState $copy $inputs $paths) 'current'
        $manifest = 'engine/wasmtime/crates/wasmtime/Cargo.toml'
        foreach ($file in $manifest, '.cargo/config.toml', 'Cargo.lock') {
            $original = [IO.File]::ReadAllBytes("$copy/$file")
            if ($file -ceq $manifest) { Remove-Item -LiteralPath "$copy/$file" }
            else { Add-Content -LiteralPath "$copy/$file" -Value '# changed' }
            $expected = if ($file -ceq $manifest) { 'stale: engine' } else { "stale: $file" }
            Assert-Findings (Get-ResultState $copy $inputs $paths) $expected
            [IO.File]::WriteAllBytes("$copy/$file", $original)
        } }
    'stale-failed-receipt' = { param($copy)
        New-Launcher $copy
        Add-ToWorkerBlock $copy 'test tests::sneaky ... ignored'
        $null = Invoke-Launcher $copy '' 'test'
        $now = (Invoke-Launcher $copy '' 'stale').Output.Trim()
        if ($now -cnotmatch '^workspace/test/\S+ current, receipt result fail$') { throw "failure hidden: $now" } }
    'stale-broken-receipt' = { param($copy)
        New-Launcher $copy
        $null = Invoke-Launcher $copy '' 'test'
        $runs = "$copy/.data/validation/workspace/test"
        # One cut off and one empty, sorted before and after the good run.
        foreach ($name in '2000-01-01_00-00-00', '2999-01-01_00-00-00') { [void][IO.Directory]::CreateDirectory("$runs/$name") }
        Set-Content -LiteralPath "$runs/2000-01-01_00-00-00/result.json" -Value '{ "subject": "work'
        Set-Content -LiteralPath "$runs/2999-01-01_00-00-00/result.json" -Value ''
        $run = Invoke-Launcher $copy '' 'stale'
        $lines = @($run.Output.Trim() -split '\r?\n' | Sort-Object)
        if ($run.Exit -or $lines.Count -ne 3 -or
            $lines[0] -cne 'workspace/test/2000-01-01_00-00-00 invalid: the receipt cannot be read' -or
            $lines[1] -cnotmatch '^workspace/test/\S+ current$' -or
            $lines[2] -cne 'workspace/test/2999-01-01_00-00-00 invalid: the receipt cannot be read') {
            throw "broken receipts: exit $($run.Exit), $($run.Output)"
        } }
    'receipt-replaced-whole' = { param($copy)
        # A second name for the old file keeps its bytes only if the new receipt is renamed
        # over it. Writing into the file, which a stop can cut off, would change both.
        $folder = "$copy/receipt"
        [void][IO.Directory]::CreateDirectory($folder)
        Set-Content -LiteralPath "$folder/result.json" -Value 'old'
        New-Item -ItemType HardLink -Path "$folder/before.json" -Target "$folder/result.json" | Out-Null
        . "$toolsDirectory/runs.ps1"
        $diskSampler = $null
        Write-RunReceipt @{ validation = $folder; logs = "$folder/logs"; testing = "$folder/testing" } ([ordered]@{
                subject = 'x'; run = 'x'; startedAt = [DateTime]::UtcNow.ToString('o'); source = 'x'; platform = 'x'
                command = 'x'; exitCode = 0; result = 'pass'; required = @(); build = @{} })
        $old = (Get-Content -LiteralPath "$folder/before.json" -Raw).Trim()
        $new = Get-Content -LiteralPath "$folder/result.json" -Raw | ConvertFrom-Json
        if ($old -cne 'old' -or $new.result -cne 'pass' -or (Test-Path -LiteralPath "$folder/result.json.tmp")) {
            throw "receipt written in place: old '$old', new '$($new.result)'"
        } }
    'catalog-nonzero-exit' = { param($copy)
        New-Launcher $copy
        Set-Content -LiteralPath "$copy/tools/stub-catalog-exit" -Value 'x'
        $run = Invoke-Launcher $copy 'workspace/test' 'test'
        if (!$run.Exit -or "$($run.Receipt.error)" -cne 'results: --catalog exited with code 3') {
            throw "unclear: $($run.Receipt.error)"
        } }
    'pin-unknown' = { param($copy, $inventory)
        # The QuickJS pin as it was before its removal.
        Edit-File "$copy/tools/windows/packages.psd1" '    xmake = @{' "    quickjs = @{ Directory = 'quickjs/old' }`n    xmake = @{"
        Assert-Findings (Compare-Inventory $copy $inventory) 'inventory: unexpected pin quickjs in tools/windows/packages.psd1' }
    'pin-renamed' = { param($copy, $inventory)
        Edit-File "$copy/tools/windows/packages.psd1" '    zig = @{' '    zigg = @{'
        Edit-File "$copy/tools/windows/rust.psd1" 'rustfmt = ' 'clippy = '
        Assert-Findings (Compare-Inventory $copy $inventory) @(
            'inventory: unexpected pin zigg in tools/windows/packages.psd1'
            'inventory: missing pin zig in tools/windows/packages.psd1'
            'inventory: unexpected pin clippy in tools/windows/rust.psd1'
            'inventory: missing pin rustfmt in tools/windows/rust.psd1') }
    'line-endings-fixed' = { param($copy)
        # Under core.autocrlf=true a file converts unless its attributes say -text or eol=lf.
        $converted = @(git -C $root ls-files --eol | Where-Object { $_ -cnotmatch 'attr/(-text|[^\t]*eol=lf)' })
        if ($LASTEXITCODE -or $converted) {
            throw "a clone could change $($converted.Count) files, such as $($converted | Select-Object -First 3)"
        } }
    'large-disk-use' = { param($copy)
        New-Launcher $copy
        # A sampler that saw 5 GiB go. PowerShell once bound Max to Int32 and threw above 2 GiB.
        # The low is under any real free space, so what the disk does during the run cannot count.
        @'
function Start-DiskSampler([string] $Path) {
    $volume = [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Path))
    return @{ State = @{ volume = $volume; start = [long]5GB; low = [long]0; stop = $false } }
}
'@ | Add-Content -LiteralPath "$copy/tools/runs.ps1"
        $run = Invoke-Launcher $copy 'workspace/test' 'test'
        if ($run.Exit -or $run.Receipt.result -cne 'pass' -or $run.Receipt.peakVolumeBytesAdded -lt 4GB) {
            throw "no sound receipt: $(Format-Run $run)"
        } }
    'failed-receipt-exit-code' = { param($copy)
        New-Launcher $copy
        "function Get-ToolVersion { 'missing: control' }" | Add-Content -LiteralPath "$copy/tools/runs.ps1"
        $run = Invoke-Launcher $copy 'workspace/test' 'test'
        if (!$run.Exit -or $run.Receipt.result -cne 'fail' -or $run.Receipt.exitCode -ne 1 -or
            !"$($run.Receipt.error)".StartsWith('Receipt lacks a required field: build.compiler')) {
            throw "a failed receipt recorded success: $(Format-Run $run)"
        } }
    'nested-checkout' = { param($copy)
        $xmake = $toolPackages.xmake.Directory
        if (!(Test-Path -LiteralPath (Join-Path $paths.xmake $toolPackages.xmake.Probe) -PathType Leaf)) {
            throw 'Missing Xmake in the selected data root. Run tools/xmake.ps1 once.'
        }
        $inner = "$copy/inner"
        [void][IO.Directory]::CreateDirectory($inner)
        Copy-Item -LiteralPath "$copy/tools", "$copy/xmake.lua" -Destination $inner -Recurse
        foreach ($tree in $copy, $inner) {
            $name = if ($tree -ceq $inner) { 'INNER' } else { 'OUTER' }
            Edit-File "$tree/tools/addons/catalog.psd1" "Name = 'C#';" "Name = '$name';"
            # A layout run only has to write its receipt here.
            foreach ($stub in 'layout', 'discovery') { Set-Content -LiteralPath "$tree/tools/tests/$stub.ps1" -Value '' }
            [void][IO.Directory]::CreateDirectory("$tree/.data/tools/$xmake")
            Copy-Item -Path "$($paths.xmake)/*" -Destination "$tree/.data/tools/$xmake" -Recurse -Force
            Set-Content -LiteralPath "$tree/.gitignore" -Value '/.data/', '/inner/'
            git -C $tree init --quiet
            git -C $tree add --all 2>$null
            git -C $tree -c user.name=control -c user.email=control@example.invalid commit --quiet -m $name
            if ($LASTEXITCODE) { throw "git commit failed in $name" }
        }
        # Called from the outer folder, the inner launcher must still work on the inner checkout.
        Push-Location -LiteralPath $copy
        try {
            $output = & pwsh -NoProfile -File "$inner/tools/xmake.ps1" list 2>&1 | Out-String
            if ($LASTEXITCODE -or $output -cnotmatch 'INNER' -or $output -cmatch 'OUTER') { throw "ran another checkout: $output" }
            $output = & pwsh -NoProfile -File "$inner/tools/xmake.ps1" layout 2>&1 | Out-String
            $receipt = Get-ChildItem -LiteralPath "$inner/.data/validation" -Recurse -Filter result.json -ErrorAction SilentlyContinue |
                Select-Object -First 1 | Get-Content -Raw | ConvertFrom-Json
            if ($receipt.source.commit -cne (git -C $inner rev-parse HEAD)) { throw "receipt names another commit: $output" }
            $output = & pwsh -NoProfile -File "$inner/tools/xmake.ps1" -P $copy list 2>&1 | Out-String
            if (!$LASTEXITCODE -or $output -cnotmatch 'This launcher chooses the project folder') { throw "project override accepted: $output" }
            Rename-Item -LiteralPath "$inner/.git" -NewName 'no-git'
            $output = & pwsh -NoProfile -File "$inner/tools/xmake.ps1" layout 2>&1 | Out-String
            if (!$LASTEXITCODE -or $output -cnotmatch 'is not the top of a Git checkout') { throw "borrowed a commit: $output" }
            Rename-Item -LiteralPath "$inner/xmake.lua" -NewName 'no-xmake.lua'
            $output = & pwsh -NoProfile -File "$inner/tools/xmake.ps1" list 2>&1 | Out-String
            if (!$LASTEXITCODE -or $output -cnotmatch 'Xmake would use project folder') { throw "used a parent project: $output" }
        } finally { Pop-Location } }
    'unknown-addon-cli' = { param($copy)
        # In a copy, so another run in this checkout cannot add or retire a folder.
        New-Launcher $copy
        $run = Invoke-Launcher $copy '' 'check-addon', 'movement-nope'
        if (!$run.Exit -or $run.Output -cnotmatch 'unknown addon movement-nope') { throw "not refused: $($run.Output)" }
        if (Test-Path -LiteralPath "$copy/.data/validation") { throw 'A refused addon created a run.' } }
    'removed-language' = { param($copy, $inventory)
        foreach ($id in 'javascript', 'typescript') {
            $path = "addons/$id/movement"
            [void][IO.Directory]::CreateDirectory("$copy/addons/$id")
            Copy-Item -LiteralPath "$copy/$rust" -Destination "$copy/$path" -Recurse
            Edit-File "$copy/$path/addon.toml" 'movement-rust' "movement-$id"
            Edit-File "$copy/$path/addon.toml" 'language = "rust"' "language = `"$id`""
            $record = @($inventory.Packages | Where-Object Id -ceq 'movement-rust')[0].Clone()
            $record.Id = "movement-$id"
            $record.Language = $id
            $record.Path = $path
            $inventory.Packages = @($inventory.Packages) + $record
            foreach ($command in @('check-addon', "movement-$id"), @('list', '-Language', $id)) {
                $output = & pwsh -NoProfile -File "$copy/tools/wreckshop.ps1" @command 2>&1 | Out-String
                $message = if ($command[0] -eq 'list') { "Unknown language '$id'" } else { "unknown addon movement-$id" }
                if (!$LASTEXITCODE -or !$output.Contains($message)) { throw "not refused: $output" }
            }
        }
        Assert-Findings (Compare-Inventory $copy $inventory) @(
            'inventory: unknown language javascript for package movement-javascript'
            'inventory: unknown language typescript for package movement-typescript') }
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
            "${rust}: current"
            'experiences: current') }
    'unrelated-change' = { param($copy)
        $before = Get-Snapshot $copy
        Add-Content -LiteralPath "$copy/README.md" -Value 'changed'
        Add-Content -LiteralPath "$copy/sdk/languages/csharp/README.md" -Value 'changed'
        $inventory = Get-Inventory
        $hash = Get-RecordHash $inventory 'movement-rust'
        ($inventory.Packages | Where-Object Id -ceq 'movement-c').Version = '9.9.9'
        if ((Get-RecordHash $inventory 'movement-rust') -cne $hash) { throw 'Another package row changed this record.' }
        Assert-Findings (Get-States $copy $before) @(
            'addons/c/movement: current', "${rust}: current", 'experiences: current') }
    'runtime-key-refresh' = { param($copy)
        $keys = { foreach ($name in 'luau', 'dotnet') { Get-RuntimeKey $copy $name } }
        $before = @(& $keys)
        $header = "$copy/sdk/abi/abi.h"
        $original = [IO.File]::ReadAllBytes($header)
        Add-Content -LiteralPath $header -Value '// changed'
        $changed = @(& $keys)
        if ($changed[0] -ceq $before[0]) { throw 'A consumed header kept the cached build.' }
        if ($changed[1] -cne $before[1]) { throw 'The managed runtime does not consume abi.h.' }
        [IO.File]::WriteAllBytes($header, $original)
        if ((@(& $keys) -join ',') -cne ($before -join ',')) { throw 'Restoring the header did not restore the key.' } }
    'abi-expected-run' = { param($copy, $inventory)
        New-AbiLauncher $copy
        $receipt = Assert-AbiRun $copy @()
        # 51 cases in each guest, then the 35 worker cases: N1-8, A1-3, B1-6, C1-6, D1-7, E1-4 and K1.
        $guests = @($inventory.Packages | Where-Object State -eq 'current').Count
        $counts = $receipt.counts
        if ($counts.guests -ne $guests -or $counts.expected -ne 51 * $guests + 35 -or $counts.passed -ne $counts.expected -or
            @($receipt.guests).Count -ne $guests -or @($receipt.guests.log).Where({ $_ })) { throw ($receipt | ConvertTo-Json -Depth 6) } }
    'abi-case-missing' = { param($copy)
        New-AbiLauncher $copy
        Edit-File "$copy/tools/stub-guests/movement-c.log" ' R3 ' ' '
        [void](Assert-AbiRun $copy 'results: missing case movement-c: R3') }
    'abi-case-extra' = { param($copy)
        New-AbiLauncher $copy
        Edit-File "$copy/tools/stub-guests/movement-luau.log" ' R35' ' R35 R36'
        [void](Assert-AbiRun $copy 'results: unexpected case movement-luau: R36') }
    'abi-case-repeated' = { param($copy)
        New-AbiLauncher $copy
        Edit-File "$copy/tools/stub-guests/movement-zig.log" ' V8 ' ' V8 V8 '
        [void](Assert-AbiRun $copy 'results: duplicate case movement-zig: V8') }
    'abi-case-reordered' = { param($copy)
        New-AbiLauncher $copy
        Edit-File "$copy/tools/stub-guests/movement-csharp.log" ' R4 R5 ' ' R5 R4 '
        [void](Assert-AbiRun $copy 'results: movement-csharp ran R5 where R4 belongs') }
    'abi-list-missing' = { param($copy)
        New-AbiLauncher $copy
        Set-Content -LiteralPath "$copy/tools/stub-guests/movement-cpp.log" -Value '16 accepted, 35 refused, 35 recovered'
        [void](Assert-AbiRun $copy 'results: movement-cpp printed 0 case lists') }
    'abi-totals-changed' = { param($copy)
        New-AbiLauncher $copy
        Edit-File "$copy/tools/stub-guests/movement-odin.log" '35 recovered' '34 recovered'
        [void](Assert-AbiRun $copy 'results: movement-odin did not report 16 accepted, 35 refused, 35 recovered') }
    'abi-guest-not-run' = { param($copy)
        New-AbiLauncher $copy
        Remove-Item -LiteralPath "$copy/tools/stub-guests/movement-c3.log"
        $receipt = Assert-AbiRun $copy 'results: missing case movement-c3'
        if (($receipt.guests | Where-Object addon -ceq 'movement-c3').result -cne 'not run') { throw 'The receipt hides the guest.' } }
    'abi-guest-failed' = { param($copy)
        New-AbiLauncher $copy
        Set-Content -LiteralPath "$copy/tools/stub-guests/movement-rust.log" -Value 'broken', 'Error: R7: the guest accepted it'
        [void](Assert-AbiRun $copy 'results: movement-rust fail: Error: R7: the guest accepted it') }
    'abi-worker-case-missing' = { param($copy)
        # The name is gone from the list too, so only the frozen case ID can show the gap.
        Edit-File "$copy/tools/tests/expected.psd1" "            'check::faults::c6_a_looping_load_ends_on_its_own_budget'`n" ''
        New-AbiLauncher $copy
        $gone = 'test check::faults::c6_a_looping_load_ends_on_its_own_budget ... ok'
        $stub = "$copy/tools/stub-test.txt"
        Set-Content -LiteralPath $stub -Value (@(Get-Content -LiteralPath $stub) -cne $gone)
        Edit-File $stub "running $workers tests" "running $($workers - 1) tests"
        Edit-File $stub "$workers passed;" "$($workers - 1) passed;"
        [void](Assert-AbiRun $copy 'results: missing case C6') }
    'abi-worker-case-extra' = { param($copy)
        Edit-File "$copy/tools/tests/expected.psd1" "'E4', 'K1')" "'E4')"
        New-AbiLauncher $copy
        [void](Assert-AbiRun $copy 'results: unexpected case K1') }
    'abi-worker-control-only' = { param($copy)
        # K1's own test is gone from the list too, and only its control is left.
        $gone = 'check::checkpoint::k1_a_peer_and_a_replacement_continue_after_another_guest_fails'
        Edit-File "$copy/tools/tests/expected.psd1" "            '$gone'`n" ''
        New-AbiLauncher $copy
        $stub = "$copy/tools/stub-test.txt"
        Set-Content -LiteralPath $stub -Value (@(Get-Content -LiteralPath $stub) -cne "test $gone ... ok")
        Edit-File $stub "running $workers tests" "running $($workers - 1) tests"
        Edit-File $stub "$workers passed;" "$($workers - 1) passed;"
        [void](Assert-AbiRun $copy 'results: missing case K1') }
    'abi-package-missing' = { param($copy, $inventory)
        New-AbiLauncher $copy
        Edit-File "$copy/tools/wreckshop.ps1" "@('test', '-p', 'wreckshop-worker', '--locked')" "@('test', '--locked')"
        $unexpected = @(foreach ($binary in $inventory.UnitTests.Keys | Where-Object { $_ -cnotin 'wreckshop_worker', 'cli' }) {
            $inventory.UnitTests[$binary] | ForEach-Object { "results: unexpected case ${binary}: $_" }
        })
        $hostCases = @($inventory.SharedPeerWireUnitTests)
        if ($IsWindows) {
            $hostCases += @($inventory.WindowsContactDenialStartupUnitTests) + @($inventory.WindowsClientPeerObservationUnitTests) +
                @($inventory.WindowsClientScriptLoadWitnessUnitTests) + @($inventory.WindowsSharedScriptLoadWireUnitTests)
        }
        $unexpected += @($hostCases | ForEach-Object { "results: unexpected case wreckshop: $_" })
        [void](Assert-AbiRun $copy $unexpected) }
    'abi-foreign-tests' = { param($copy)
        New-AbiLauncher $copy -Foreign
        [void](Assert-AbiRun $copy $foreignFindings)
        # Without the worker's own C6, the three foreign tests must not replace it.
        $gone = 'check::faults::c6_a_looping_load_ends_on_its_own_budget'
        Edit-File "$copy/tools/tests/expected.psd1" "            '$gone'`n" ''
        Edit-WorkerBlock $copy "test $gone ... ok" 'test tests::other ... ok'
        [void](Assert-AbiRun $copy ($foreignFindings + 'results: missing case C6' + 'results: unexpected case wreckshop_worker: tests::other')) }
    'abi-worker-block-missing' = { param($copy, $inventory)
        New-AbiLauncher $copy -Foreign
        $stub = "$copy/tools/stub-test.txt"
        $text = Get-Content -LiteralPath $stub -Raw
        $block = [regex]::Match($text, '(?s) +Running [^\n]*\\wreckshop_worker-.*?(?= +Running )')
        if (!$block.Success) { throw 'No worker block to remove.' }
        Set-Content -LiteralPath $stub -Value $text.Remove($block.Index, $block.Length) -NoNewline
        [void](Assert-AbiRun $copy ($foreignFindings + 'results: no cases executed' + @(
            $inventory.UnitTests.wreckshop_worker | ForEach-Object { "results: missing case wreckshop_worker: $_" }))) }
    'abi-cargo-failed' = { param($copy)
        # Every test passes, but Cargo itself does not.
        New-AbiLauncher $copy
        Set-Content -LiteralPath "$copy/tools/stub-test-exit" -Value ''
        [void](Assert-AbiRun $copy 'results: cargo test exited with code 101') }
    'stage1-role-commands-drift' = { param($copy, $inventory)
        Edit-File "$copy/xmake.lua" 'role-graph, live-session,' 'role-graph,'
        Edit-File "$copy/tools/wreckshop.ps1" "'play-server','role-graph'," "'play-server',"
        Assert-Findings (Compare-Inventory $copy $inventory) @(
            'inventory: mismatch xmake.lua: commands'
            'inventory: mismatch tools/wreckshop.ps1: commands') }
    'stage1-fixture-case-drift' = { param($copy, $inventory)
        $graph = ($inventory.Suites | Where-Object Id -ceq 'live-role-graph-fixture').Cases
        $graphPattern = "(?m)^    '([^']+)' = \{"
        $fixtureSources = @(
            @{ Id = 'live-role-graph-fixture'; File = 'graph-cases.ps1'; Pattern = $graphPattern }
            @{ Id = 'live-observation-fixture'; File = 'compare-cases.ps1'; Pattern = "(?m)^(?:'PASS |    @\{ Id=')([^']+)'" }
            @{ Id = 'live-normalizer-positive'; File = 'observations.ps1'; Pattern = "(?m)(?:^    Positive = @\(|\G,[ \t]*)'([^']+)'" }
            @{ Id = 'live-normalizer-negative'; File = 'observations.ps1'; Pattern = "(?m)^    @\{ Name='([^']+)'" }
            @{ Id = 'live-performance-fixture'; File = 'performance-cases.ps1'; Pattern = '(?m)^    (\w+) = @\(' }
            @{ Id = 'live-impairment-fixture'; File = 'impairment-cases.ps1'; Pattern = "(?m)^(?:'PASS |    @\{ Id = ')([^']+)'" }
            @{ Id = 'live-trace-positive'; File = 'trace-cases.ps1'; Pattern = "(?m)(?:Positive\s*=\s*@\(|\G,[ \t]*)'([^']+)'" }
            @{ Id = 'live-trace-negative'; File = 'trace-cases.ps1'; Pattern = "(?m)^    @\{id='([^']+)'" }
            @{ Id = 'live-rejoin-fixture'; File = 'rejoin-cases.ps1'; Pattern = '(?m)(?:^foreach \(\$proof in |\G,)''([^'']+)''' }
            @{ Id = 'live-offline-fixtures'; File = 'runner-cases.ps1'; Pattern = '(?m)^    (\w+) = @\{' }
        )
        foreach ($source in $fixtureSources) {
            $expected = ($inventory.Suites | Where-Object Id -ceq $source.Id).Cases
            $actual = @(Read-Stage1FixtureCases $copy $source.File $source.Pattern)
            $problems = @(Compare-Cases $expected $actual)
            if ($problems) { throw "$($source.Id): $($problems -join ', ')" }
        }
        $replacement = $inventory.Suites | Where-Object Id -ceq 'live-replacement-fixture'
        $replacementPass = "(?m)(?:^\s*Positive\s*=\s*@\(|\G,[ \t]*)'([^']+)'"
        $replacementRefused = "(?m)^    @\{id='([^']+)'"
        Assert-Findings (Compare-Cases $replacement.Pass @(Read-Stage1FixtureCases $copy 'replacement-cases.ps1' $replacementPass)) @()
        Assert-Findings (Compare-Cases $replacement.Refused @(Read-Stage1FixtureCases $copy 'replacement-cases.ps1' $replacementRefused)) @()

        $variants = $inventory.Suites | Where-Object Id -ceq 'live-variants-fixture'
        $variantSource = Get-Content -LiteralPath "$copy/tools/tests/multiplayer/variants-cases.ps1" -Raw
        $variantCases = [regex]::Matches($variantSource, "(?m)^    '([^']+)'\s*=\s*@\{Proof=[^\r\n]+")
        $expectedRefusals = @($variantCases | Where-Object Value -cmatch '\bError\s*=')
        $expectedPasses = @($variantCases | Where-Object Value -cnotmatch '\bError\s*=')
        Assert-Findings (Compare-Cases $variants.Pass @($expectedPasses | ForEach-Object { $_.Groups[1].Value })) @()
        Assert-Findings (Compare-Cases $variants.Refused @($expectedRefusals | ForEach-Object { $_.Groups[1].Value })) @()

        $runner = Get-Content -LiteralPath "$copy/tools/tests/multiplayer/runner-cases.ps1" -Raw
        $runnerRows = [regex]::Matches($runner, "(?m)^    (\w+) = @\{\s*File = '([^']+)'")
        foreach ($entry in $runnerRows) {
            $suite = $entry.Groups[1].Value
            $file = $entry.Groups[2].Value
            $expectedFile = $suite -ceq 'observations' ? 'observations.ps1' : "$suite-cases.ps1"
            if ($file -cne $expectedFile) { throw "Offline fixture target $suite expected $expectedFile, found $file." }
        }
        $pinFixture = $inventory.Suites | Where-Object Id -ceq 'live-pin-fixture'
        $pinRefusals = "(?m)^[ \t]*Assert-PinFailure '([^']+)'"
        $pinVectors = "(?m)^    '([^']+)' = '[0-9A-F]{64}'"
        Assert-Findings (Compare-Cases $pinFixture.RefusalFragments @(Read-Stage1FixtureCases $copy 'pins-cases.ps1' $pinRefusals)) @()
        Assert-Findings (Compare-Cases $pinFixture.MovementVectors @(Read-Stage1FixtureCases $copy 'pins-cases.ps1' $pinVectors)) @()
        $rejoin = $inventory.Suites | Where-Object Id -ceq 'live-rejoin-fixture'
        $rejoinSource = Get-Content -LiteralPath "$copy/tools/tests/multiplayer/rejoin-cases.ps1" -Raw
        Confirm-RejoinFixtureDeclarations $rejoinSource $rejoin

        Edit-File "$copy/tools/tests/multiplayer/graph-cases.ps1" "'protocol-missing' = {" "'protocol-unexpected' = {"
        Assert-Findings (Compare-Cases $graph @(Read-Stage1FixtureCases $copy 'graph-cases.ps1' $graphPattern)) @(
            'results: missing case protocol-missing'
            'results: unexpected case protocol-unexpected') }
}

$executed = @()
$failed = @()
$fixtureSlot = [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', 'Process')
try {
    # Synthetic launchers own their local .data and cannot inherit a main validation slot.
    [Environment]::SetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', [NullString]::Value, 'Process')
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
    [Environment]::SetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT', ($fixtureSlot ?? [NullString]::Value), 'Process')
    $env:GIT_CONFIG_GLOBAL, $env:GIT_CONFIG_NOSYSTEM = $gitEnvironment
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
