# Every file this result depends on.
function Get-AbiInputs {
    Get-BuildInputs
    'game/runtime/addon-worker', 'game/runtime/bindings', 'engine/wasmtime', 'addons', 'sdk', 'tools/addons'
    'tools/tests/abi.ps1', 'tools/tests/suites/native-abi', 'tools/tests/expected.psd1'
}

# V and R run in every guest. The worker's own tests run the others.
function Get-WireCases([hashtable] $Inventory) {
    ($Inventory.Suites | Where-Object Id -ceq 'worker-abi').Cases -cmatch '^[VR]\d+$'
}

# The cases one guest passed, from the worker's log.
function Read-GuestCases([string[]] $Lines) {
    foreach ($line in $Lines -cmatch '^CASES ') { , @($line.Substring(6).Split(' ')) }
}

# The case ID at the start of a worker test name, such as N8 for n8_a_missing_case.
# A control, such as k1_control_a_counter, never stands in for its case.
function Get-TestCase([string] $Name) {
    if (($Name -split '::')[-1] -cmatch '^([a-z]\d+)_(?!control_)') { $Matches[1].ToUpperInvariant() }
}

function New-AbiGuestState([string] $Guest, [string[]] $Expected, [string[]] $Lines) {
    $refused = @($Expected -clike 'R*').Count
    @{
        Guest = $Guest; Expected = $Expected; Lines = $Lines
        Lists = @(Read-GuestCases $Lines)
        Totals = "$($Expected.Count - $refused) accepted, $refused refused, $refused recovered"
    }
}

# Keep the first failing condition per guest for existing discovery controls.
function Compare-GuestCases([string] $Guest, [string[]] $Expected, [string[]] $Lines) {
    $state = New-AbiGuestState $Guest $Expected $Lines
    foreach ($id in 'guest-wire-order','guest-recovery-totals','guest-terminal') {
        $problems = @(& "$PSScriptRoot/cases/$id.ps1" $state)
        if ($problems) { return $problems }
    }
}

function New-AbiRunState([hashtable] $Inventory, [object[]] $Guests, [string[]] $TestLines, [Collections.IDictionary] $Receipt) {
    $wire = @(Get-WireCases $Inventory)
    $suite = ($Inventory.Suites | Where-Object Id -ceq 'worker-abi').Cases
    @{
        Packages = @($Inventory.Packages | Where-Object State -eq 'current')
        Ran = @($Guests | Where-Object result -ne 'not run')
        Wire = $wire
        WorkerIds = @($suite | Where-Object { $_ -cnotin $wire })
        Own = @{ IgnoredTests = $Inventory.IgnoredTests; UnitTests = @{
            wreckshop_worker = $Inventory.UnitTests.wreckshop_worker; cli = $Inventory.UnitTests.cli } }
        TestLines = $TestLines; Receipt = $Receipt
    }
}

# The native launcher alone owns acquisition and writes the original receipt.
function Compare-AbiRun([hashtable] $Inventory, [object[]] $Guests, [string[]] $TestLines, [Collections.IDictionary] $Receipt) {
    $runId = $Receipt.run
    $matrix = Get-RunPaths 'game/runtime/addon-worker/abi'
    $Receipt.workerLogSha256 = Get-AbiWorkerLogDigest "$($matrix.logs)/test.log" $TestLines
    $state = New-AbiRunState $Inventory $Guests $TestLines $Receipt
    & "$PSScriptRoot/cases/guest-inventory.ps1" $state
    $passedGuests = 0
    $startedGuests = 0
    $executed = 0
    foreach ($guest in $state.Ran) {
        $package = @($state.Packages | Where-Object Id -ceq $guest.addon)
        if ($package.Count -ne 1) { continue } # Inventory reports the unmatched ID.
        try { Set-AbiGuestEvidence $Receipt $package[0] $guest $matrix }
        catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] { throw }
        catch { $_.Exception.Message; continue }
        if ($guest.entered -is [bool] -and $guest.entered) { $startedGuests++ }
        if ($guest.result -cne 'pass') { continue }
        $lists = @(Read-GuestCases $guest.log)
        if ($lists.Count -eq 1) { $executed += $lists[0].Count }
        $problems = @(Compare-GuestCases $guest.addon $state.Wire $guest.log)
        if ($problems) { $problems; continue }
        $passedGuests++
    }
    & "$PSScriptRoot/cases/worker-unit-tests.ps1" $state
    & "$PSScriptRoot/cases/worker-case-coverage.ps1" $state
    $Receipt.counts = @{
        expectedGuests = $state.Packages.Count
        guests = $startedGuests
        passedGuests = $passedGuests
        expected = $state.Packages.Count * $state.Wire.Count + $state.WorkerIds.Count
        executed = $executed + $state.WorkerExecuted
        passed = $passedGuests * $state.Wire.Count + $state.WorkerPassed
    }
}
