#Requires -Version 7.2
# 0A checks. Dot-sourced by tools/wreckshop.ps1, which owns the run and its receipt.
# Expected values are written here or in world.txt, never read from the package.

$worldExpected = 'game/shared/world/tests/expected/world.txt'
$worldRequired = 'compiler', 'linker', 'artifacts'
$worldDependencies = 'bevy_app', 'bevy_ecs', 'bevy_tasks', 'bevy_transform'
# The hierarchy must run without rendering, assets, addons, storage or other engine parts.
$worldForbidden = '^(?:bevy_(?:render|window|winit|asset|scene|world_serialization|reflect|audio|replicon|rapier.*)|' +
    'wgpu.*|naga|winit|ash|serde|toml|wreckshop|wreckshop-worker|wasmtime.*|cranelift.*|' +
    'duckdb|libduckdb-sys|rusqlite|libsqlite3-sys|lightyear.*|rapier.*|steamworks.*)$'
$worldForbiddenModules = '^(?:vulkan-1|d3d11|d3d12|dxgi|opengl32|duckdb|steam_api64)\.dll$'

# Every file this result depends on. N3 reads the game's graph, which spans all engines.
function Get-WorldInputs {
    Get-BuildInputs
    'game/Cargo.toml', 'game/runtime/addon-worker/Cargo.toml', 'game/shared/world', 'engine'
    'tools/tests/world.ps1', 'tools/tests/expected.psd1', 'tools/tests/suite-registry.ps1'
    'tools/tests/suites/native-world', 'tools/addons/catalog.psd1', 'tools/retention.ps1'
    if ($worldRequest) { 'tools/tests/run.ps1', 'tools/tests/suite-dispatch.ps1', 'tools/tests/suite-runner.ps1' }
}

# The suite coordinator dot-sources the real launcher in its own scope. A normal
# world launch never consumes a selector inherited from an enclosing caller.
$worldRequest = Get-Variable -Scope Local -Name nativeWorldSuiteRequest -ValueOnly -ErrorAction Ignore
if ($worldRequest.CaseId) {
    # Focused results and retention must never displace the full 0A receipt.
    $subjects = 'game/platform/world-focused'
}

# Counts the cases, writes the receipt and throws unless every expected case passed.
function Complete-WorldRun([hashtable] $Run, [Collections.IDictionary] $Receipt, [string[]] $Expected,
    [Collections.IDictionary] $Cases, [string[]] $Problems) {
    $Problems += @(Compare-Cases $Expected @($Cases.Keys))
    $Problems += @($Cases.Keys | Where-Object { $Cases[$_] } | ForEach-Object { "$_ $($Cases[$_])" })
    # Write-RunReceipt checks the build fields. Inputs are what 'stale' compares later.
    if (!$Receipt.inputPaths -or !$Receipt.inputs.Count) { $Problems += 'Receipt lacks a required field: inputs' }
    $passed = @($Cases.Values | Where-Object { !$_ }).Count
    $Receipt.cases = $Cases
    $Receipt.counts = @{
        expected = $Expected.Count; executed = $Cases.Count; passed = $passed; failed = $Cases.Count - $passed
    }
    $Receipt.exitCode = 0
    $Receipt.result = 'pass'
    Set-CaseResult $Receipt @($Problems | Where-Object { $_ })
    Write-RunReceipt $Run $Receipt
    if ($Receipt.result -ne 'pass') {
        throw "World $($Receipt.result). $($Receipt.error) See .data/logs/$($Receipt.subject)/$($Receipt.run)."
    }
}

function Invoke-WorldCheck([hashtable] $Inventory) {
    $subject = if ($worldRequest.CaseId) { 'game/platform/world-focused' } else { 'game/platform/world' }
    $run = Get-RunPaths $subject
    # Older launchers check only the full subject when allocating the global run ID.
    if ($worldRequest.CaseId) {
        foreach ($path in $run.logs, $run.testing, $run.validation) {
            if (Test-Path -LiteralPath $path) { throw "Focused world output already exists at $path." }
        }
    }
    $receipt = New-RunReceipt $subject $launcherInvocation
    $receipt.required = $worldRequired
    $receipt.build.role = 'object world library and its probe'
    [void][IO.Directory]::CreateDirectory($run.logs)
    $testAssetsPath = $run.testing
    $allExpected = @(($Inventory.Suites | Where-Object Id -ceq 'world').Cases)
    $expected = $allExpected
    $cases = [ordered]@{}
    $problems = @()
    $source = "$PSScriptRoot/suites/native-world"
    $label = if ($worldRequest.CaseId) { $worldRequest.CaseId } else { 'suite' }
    if ($worldRequest.CaseId) {
        $receipt.focused = @{ suite = 'native-world'; caseId = $label }
        $receipt.launcherCommand = $launcherInvocation
        $receipt.command = @('tools/tests/suites/native-world/run.ps1', '-CaseId', $label)
        $receipt.build.role = "focused object world check $label"
        $expected = @($label)
    }
    try {
        try {
            $receipt.inputPaths = @(Get-WorldInputs)
            $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
            $receipt.build.compiler = Get-ToolVersion "$rust/bin/rustc.exe" '--version'
            $receipt.build.linker = Get-ToolVersion "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe" '-flavor', 'gnu', '--version'
            . "$PSScriptRoot/suite-registry.ps1"
            . "$source/dispatch.ps1"
            $plan = @(Get-WorldPlan $source $allExpected $worldRequest.CaseId)
            if ($worldRequest.CaseId) {
                $expected = @($plan[0].Code)
                $receipt.focused.code = $expected[0]
            }
            Invoke-WorldCases $plan $cases $receipt $run $Inventory $allExpected
        } catch [Management.Automation.PipelineStoppedException], [OperationCanceledException] { throw }
        catch { $problems += "native-world/$label [$source] $($_.Exception.Message)" }
        Complete-WorldRun $run $receipt $expected $cases $problems
        if ($worldRequest) {
            $receiptDigest = (Get-FileHash -LiteralPath "$($run.validation)/result.json").Hash
            $worldRequest.Result = [pscustomobject]@{
                Suite = 'native-world'
                Scope = if ($worldRequest.CaseId) { 'case' } else { 'suite' }
                Result = 'pass'
                Cases = @(foreach ($entry in $plan) {
                    if (!$cases.Contains($entry.Code) -or $cases[$entry.Code]) { throw "Missing pass for $($entry.File)" }
                    $row = [ordered]@{
                        Id = $entry.Id; File = $entry.File; Result = 'pass'
                        Run = $receipt.run; Subject = $subject; ReceiptSha256 = $receiptDigest
                    }
                    if ($entry.Code -clike '0A-W*') {
                        $row.NativeTest = $entry.NativeTest
                        $row.NativeSource = $entry.NativeSource
                    }
                    [pscustomobject]$row
                })
            }
        }
    } finally {
        if ($receipt.result -eq 'interrupted') { Write-RunReceipt $run $receipt }
    }
}
