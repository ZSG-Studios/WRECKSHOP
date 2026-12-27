#Requires -Version 7.2
# 0B-REF checks. Dot-sourced by tools/wreckshop.ps1, which owns the run and its receipt.
# The frozen case IDs come from expected.psd1, never from the worker or a guest.

# Every file this result depends on.
function Get-AbiInputs {
    Get-BuildInputs
    'game/runtime/addon-worker', 'game/runtime/bindings', 'engine/wasmtime', 'addons', 'sdk', 'tools/addons'
    'tools/tests/abi.ps1', 'tools/tests/expected.psd1'
}

# V and R run in every guest. The worker's own tests run the others.
function Get-WireCases([hashtable] $Inventory) {
    ($Inventory.Suites | Where-Object Id -ceq 'worker-abi').Cases -cmatch '^[VR]\d+$'
}

# The cases one guest passed, from the worker's log.
function Read-GuestCases([string[]] $Lines) {
    foreach ($line in $Lines -cmatch '^CASES ') { , @($line.Substring(6).Split(' ')) }
}

function Compare-GuestCases([string] $Guest, [string[]] $Expected, [string[]] $Lines) {
    $lists = @(Read-GuestCases $Lines)
    if ($lists.Count -ne 1) { return "results: $Guest printed $($lists.Count) case lists" }
    $ran = $lists[0]
    $problems = @(Compare-Cases @($Expected | ForEach-Object { "${Guest}: $_" }) @($ran | ForEach-Object { "${Guest}: $_" }))
    if ($problems) { return $problems }
    for ($index = 0; $index -lt $Expected.Count; $index++) {
        if ($ran[$index] -cne $Expected[$index]) {
            return "results: $Guest ran $($ran[$index]) where $($Expected[$index]) belongs"
        }
    }
    # Every refusal is followed by one good exchange, which only the totals show.
    $refused = @($Expected -clike 'R*').Count
    $totals = "$($Expected.Count - $refused) accepted, $refused refused, $refused recovered"
    if (@($Lines -ceq $totals).Count -ne 1) { "results: $Guest did not report $totals" }
}

# The case ID at the start of a worker test name, such as N8 for n8_a_missing_case.
# A control, such as k1_control_a_counter, never stands in for its case.
function Get-TestCase([string] $Name) {
    if (($Name -split '::')[-1] -cmatch '^([a-z]\d+)_(?!control_)') { $Matches[1].ToUpperInvariant() }
}

# Fills the receipt and returns every problem. A guest without a passing child was not run.
function Compare-AbiRun([hashtable] $Inventory, [object[]] $Guests, [string[]] $TestLines, [Collections.IDictionary] $Receipt) {
    $wire = @(Get-WireCases $Inventory)
    $suite = ($Inventory.Suites | Where-Object Id -ceq 'worker-abi').Cases
    $packages = @($Inventory.Packages | Where-Object State -eq 'current')
    $passed = 0

    $ran = @($Guests | Where-Object result -ne 'not run')
    if ($ran) { Compare-Cases $packages.Id $ran.addon } else { 'results: no guest ran' }
    foreach ($guest in $ran) {
        if ($guest.result -cne 'pass') {
            # The worker names the case it stopped at. The child's own error gives only the exit code.
            $said = @($guest.log -clike 'Error: *')
            "results: $($guest.addon) $($guest.result): $(if ($said) { $said[0] } else { $guest.error })"
            continue
        }
        $problems = @(Compare-GuestCases $guest.addon $wire $guest.log)
        if ($problems) { $problems } else { $passed += $wire.Count }
    }

    # Exact names first, then every ID left in the suite needs a passing test.
    $own = @{ IgnoredTests = $Inventory.IgnoredTests; UnitTests = @{
        wreckshop_worker = $Inventory.UnitTests.wreckshop_worker; cli = $Inventory.UnitTests.cli } }
    $tests = Compare-CargoTests $TestLines $own
    $Receipt.unitTests = $tests.Counts
    $Receipt.skipped = $tests.Skipped
    $tests.Problems
    # Cargo can fail although every test it printed passed.
    if ($Receipt.exitCode) { "results: cargo test exited with code $($Receipt.exitCode)" }
    $expected = @($suite | Where-Object { $_ -cnotin $wire })
    # Another crate's test never stands in for a case, even when it is named like one.
    $read = Read-CargoTests $TestLines
    $covered = @(for ($index = 0; $index -lt $read.Blocks.Count; $index++) {
        if ($read.Binaries[$index] -cin $own.UnitTests.Keys) { $read.Blocks[$index].Tests }
    }) | Where-Object Status -ceq 'ok' | ForEach-Object { Get-TestCase $_.Name } | Select-Object -Unique
    Compare-Cases $expected $covered
    $passed += @($expected | Where-Object { $_ -cin $covered }).Count

    $Receipt.counts = @{ guests = $packages.Count; expected = $packages.Count * $wire.Count + $expected.Count; passed = $passed }
}
