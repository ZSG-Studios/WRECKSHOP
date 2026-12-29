# Run each control in its own scope. Its temporary copy belongs to this suite's
# private fixture and is removed by the coordinator's guarded cleanup.
function Invoke-DiscoveryControl([string] $CasePath, [scriptblock] $Control) {
    $caseName = [IO.Path]::GetFileNameWithoutExtension($CasePath)
    if ($caseName -cnotmatch '\A[a-z0-9]+(?:-[a-z0-9]+)*\z') { throw 'Invalid discovery case name.' }
    $root = $discoveryCheckout
    $toolsDirectory = $discoveryTools
    $paths = $discoveryToolPaths
    $rust = 'addons/rust/movement'
    & $Control (New-DiscoveryCopy $caseName) (Get-Inventory)
}

function New-DiscoveryCopy([string] $Case) {
    $copy = "$discoveryFixture/$Case"
    foreach ($source in $discoverySources) {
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
function Get-ArtifactHash { 'AB' * 32 }
'@
    # The copy has no toolchain to check.
    Add-Content -LiteralPath "$Copy/tools/windows/toolchain.ps1" -Value 'function Assert-RecordedCompiler { }'
    Invoke-Git $Copy init -q
    Invoke-Git $Copy add -A
    Invoke-Git $Copy commit -q -m control
}

# Require the receipt created by this launch, even when several controls share a copy.
function Invoke-Launcher([string] $Copy, [string] $Subject, [string[]] $Arguments) {
    $folder = "$Copy/.data/validation/$Subject"
    $before = @(if ($Subject -and (Test-Path -LiteralPath $folder)) {
        Get-ChildItem -LiteralPath $folder -Directory | ForEach-Object Name
    })
    $output = & pwsh -NoProfile -File "$Copy/tools/wreckshop.ps1" @Arguments 2>&1 | Out-String
    $exit = $LASTEXITCODE
    $receipt = if ($Subject) {
        $created = @(Get-ChildItem -LiteralPath $folder -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -cnotin $before })
        if ($created.Count -ne 1) { throw "Expected one new $Subject run, found $($created.Count). $output" }
        $record = Get-Content -LiteralPath "$($created[0].FullName)/result.json" -Raw | ConvertFrom-Json -NoEnumerate
        if ($record -isnot [pscustomobject] -or $record -is [array] -or
            $record.run -isnot [string] -or $record.run -cne $created[0].Name -or
            $record.subject -isnot [string] -or $record.subject -cne $Subject) {
            throw "Wrong receipt for $Subject/$($created[0].Name). $output"
        }
        $record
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
            "CASES $($wire -join ' ')", '16 accepted, 35 refused, 35 recovered',
            'PASS  ABI v2 movement, permissions, malformed inputs and recovery')
    }
    Set-Content -LiteralPath "$Copy/tools/addons/build.ps1" -Value @'
function Build-Addons($Packages, $Targets, $Inventory, [switch] $Verify) {
    foreach ($package in $Packages) {
        $log = "$PSScriptRoot/../stub-guests/$($package.Id).log"
        if (!(Test-Path -LiteralPath $log)) { continue }
        $paths = Get-RunPaths $package.Path
        $receipt = New-RunReceipt $package.Path $launcherInvocation
        $receipt.result = 'pass'
        $target = $Targets | Where-Object Id -ceq $package.Language
        $direct = $target.Profile -ceq 'direct'
        $receipt.addon = $package.Id
        $receipt.language = $package.Language
        $receipt.profile = $target.Profile
        $receipt.suite = $package.Suite
        $receipt.realm = 'shared'
        $receipt.stage = 'complete'
        $receipt.counts = @{ fixtures = 1; started = 1; passed = 1 }
        [void][IO.Directory]::CreateDirectory($paths.testing)
        $payload = Join-Path $paths.testing $(if ($direct) { 'addon.wasm' } else { $target.File })
        $module = if ($direct) { $payload } else { "$data/exports/addons/runtimes/$($target.Profile).wasm" }
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $module))
        Set-Content -LiteralPath $payload -Value $package.Id
        if (!$direct) { Set-Content -LiteralPath $module -Value $target.Profile }
        $receipt.artifactSha256 = (Get-FileHash -LiteralPath $payload).Hash
        $receipt.moduleSha256 = (Get-FileHash -LiteralPath $module).Hash
        if ($package.Id -ceq 'movement-c') {
            if (Test-Path "$PSScriptRoot/../stub-swap") { $receipt.addon = 'movement-zig' }
            if (Test-Path "$PSScriptRoot/../stub-stale") { $receipt.run = 'previous' }
            if (Test-Path "$PSScriptRoot/../stub-time") {
                $receipt.startedAt = ([datetimeoffset]$receipt.startedAt).UtcDateTime.AddSeconds(-1).ToString('o')
            }
            if (Test-Path "$PSScriptRoot/../stub-start") { $receipt.counts.started = 0 }
            if (Test-Path "$PSScriptRoot/../stub-bytes") { Add-Content -LiteralPath $payload -Value 'changed' }
        }
        $receipt.exitCode = 0
        if ((Get-Content -LiteralPath $log -Raw) -clike 'broken*') { $receipt.result = 'fail'; $receipt.error = 'wreckshop-worker.exe failed with code 1' }
        [void][IO.Directory]::CreateDirectory($paths.logs)
        Copy-Item -LiteralPath $log -Destination "$($paths.logs)/test.log"
        $receipt.workerSha256 = Get-ArtifactHash "$data/build/debug/wreckshop-worker.exe"
        $receipt.testLogSha256 = (Get-FileHash -LiteralPath "$($paths.logs)/test.log").Hash
        if ($package.Id -ceq 'movement-c' -and (Test-Path "$PSScriptRoot/../stub-log")) {
            Add-Content -LiteralPath "$($paths.logs)/test.log" -Value 'later output'
        }
        Write-RunReceipt $paths $receipt
        $entry = [ordered]@{ addon = $package.Id; result = $receipt.result
            receipt = Get-RunRelativePath $matrixPaths.validation "$($paths.validation)/result.json" }
        $entry
        if ($package.Id -ceq 'movement-c' -and (Test-Path "$PSScriptRoot/../stub-repeat")) { $entry }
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
