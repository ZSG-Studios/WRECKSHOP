#Requires -Version 7.2
[CmdletBinding()]
param([ValidateNotNullOrEmpty()][string] $CaseId, [hashtable] $Inputs = @{}, [switch] $Legacy)

$ErrorActionPreference = 'Stop'
if (!$IsWindows -or $null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process') -or
    $env:WRECKSHOP_FIXTURE_TASK -or $env:WRECKSHOP_FIXTURE_RUN) {
    throw 'The offline simulator requires the primary Windows workspace.'
}
if ($Inputs.Count -or ($Legacy -and $CaseId)) { throw 'Unexpected gameplay-simulator inputs.' }
. "$PSScriptRoot/../../suite-registry.ps1"
$inventory = Read-RegisteredSuite $PSScriptRoot
if ($inventory.Cases.Count -ne 12) { throw 'Expected twelve gameplay-simulator cases.' }
$selector = if ($CaseId) { "gameplay-simulator/$CaseId" } else { 'gameplay-simulator' }
$plan = Resolve-SuiteSelection @($inventory) @($selector)
. "$PSScriptRoot/../../../workspace.ps1"
. "$PSScriptRoot/../../../windows/toolchain.ps1"
. "$PSScriptRoot/../../../discovery.ps1"
. "$PSScriptRoot/native.ps1"
. "$PSScriptRoot/witness.ps1"
Assert-ValidationMain
# A focused case must never replace the legacy full-suite receipt.
$subject = if ($CaseId) { "verification/gameplay-simulator/$CaseId" } else { 'multiplayer/test-live-simulator' }
$startedAt = [DateTime]::UtcNow
$runId = New-RunId $startedAt @($subject)
$runPaths = Get-RunPaths $subject
$sourceIdentity = [ordered]@{
    commit = & $gitProgram -C $root rev-parse HEAD
    hostOs = [Runtime.InteropServices.RuntimeInformation]::OSDescription
    target = $pin.Target
    features = 'standalone std only'
}
if ($LASTEXITCODE -or $sourceIdentity.commit -cnotmatch '\A[0-9a-f]{40}\z') { throw 'Missing simulator source revision.' }
$invocation = @('tools/tests/suites/gameplay-simulator/run.ps1')
if ($Legacy) { $invocation = @('tools/xmake.ps1','--offline','test-live-simulator') }
elseif ($CaseId) { $invocation += '-CaseId',$CaseId }
$receipt = New-RunReceipt $subject $invocation
$receipt.scope = if ($CaseId) { 'case' } else { 'suite' }
$receipt.requested = @($plan.Cases.Id)
$receipt.completedCases = @()
$receipt.checks = @()
$receipt.commandExits = @{}
$receipt.units = [ordered]@{ expected=0; passed=0; cases=@(); exitCode=$null; duplicateRefused=$false }
$receipt.build.artifacts = @{}
$readerOnly = $CaseId -ceq 'unit-duplicate-refusal'
if ($readerOnly) {
    $receipt.build.role = 'Offline unit output reader regression only'
} else {
    $receipt.build.role = 'Windows offline test simulator'
    $receipt.required = 'compiler','linker','artifacts'
}
$receipt.inputPaths = @(
    'xmake.lua','tools/xmake.ps1','tools/workspace.ps1','tools/runs.ps1','tools/discovery.ps1',
    'tools/windows/toolchain.ps1','tools/windows/rust.psd1','tools/windows/packages.psd1',
    'tools/tests/multiplayer/simulator-cases.ps1','tools/tests/multiplayer/session-gates.psd1',
    'tools/tests/multiplayer/simulator','tools/tests/suite-registry.ps1','tools/tests/suites/gameplay-simulator'
)
if (!$Legacy) {
    $receipt.inputPaths += 'tools/tests/run.ps1','tools/tests/suite-dispatch.ps1','tools/tests/suite-runner.ps1'
}
$completed = [Collections.Generic.List[object]]::new()
try {
    foreach ($folder in $runPaths.logs,$runPaths.testing) {
        Assert-ValidationDirectory $folder -AllowMissing
        [void][IO.Directory]::CreateDirectory($folder)
    }
    Assert-ValidationDirectory $runPaths.validation -AllowMissing
    $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
    $reviewedInputs = Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/sources.psd1"
    if ($reviewedInputs.Count -ne 8) { throw 'Missing reviewed simulator source pins.' }
    foreach ($key in $reviewedInputs.Keys) {
        if ($receipt.inputs[$key] -cne $reviewedInputs[$key]) { throw "Unreviewed simulator input: $key" }
    }
    $compiler = "$rust/bin/rustc.exe"
    $state = @{
        Paths=$runPaths; Receipt=$receipt; Output=@{}; Single=[bool]$CaseId
        Source=Join-Path $root 'tools/tests/multiplayer/simulator/main.rs'
        Oracle=(Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/../../multiplayer/session-gates.psd1").Impairment
        Compiler=$compiler; Linker="$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe"
        Units=$null; Selected=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        NativeNames=@('cases::identity_and_empty','cases::fixed_seed_and_tie_order',
            'cases::total_loss_leaves_decisions_and_no_deliveries','cases::invalid_configuration_and_duplicate_ids')
    }
    Invoke-InWorkspace {
        if (!$readerOnly) {
            Assert-RecordedCompiler
            $toolHashes = @((Get-FileHash -LiteralPath $state.Compiler,$state.Linker).Hash)
            $version = @(& $state.Compiler -vV)
            if ($LASTEXITCODE -or "host: $($pin.Target)" -cnotin $version -or "release: $($pin.Version)" -cnotin $version) {
                throw 'Missing pinned Rust host identity.'
            }
            $receipt.build.compiler = $version -join [char]10
            $receipt.build.linker = 'toolchain rust-lld.exe'
            $receipt.build.toolSha256 = @{ rustc = $toolHashes[0]; linker = $toolHashes[1] }
        }
        foreach ($entry in $plan.Cases) {
            try {
                $state.CaseId = $entry.Id
                $parameters = @{
                    State=$state; RunDirectory=$runPaths.testing
                    CaseDirectory=Join-Path $runPaths.testing $entry.Id
                }
                [void][IO.Directory]::CreateDirectory($parameters.CaseDirectory)
                $observed = @(& $entry.File -Inputs $parameters)
                if ($observed.Count -ne 1 -or $observed[0] -isnot [string] -or $observed[0] -cne $entry.Id) {
                    throw "Unexpected case result '$observed'."
                }
                $outcome = @{ Id=$entry.Id; File=$entry.File; Result='pass' }
                if ($entry.Id.StartsWith('unit-', [StringComparison]::Ordinal) -and $entry.Id -cne 'unit-duplicate-refusal') {
                    $name = $entry.Id.Substring(5).Replace('-','_')
                    $outcome.NativeTest = "cases::$name"
                    $outcome.NativeSource = Join-Path $root "tools/tests/multiplayer/simulator/cases/$name.rs"
                    if (!$state.Selected.Contains($outcome.NativeTest)) { throw 'Native case selector differs from its source.' }
                }
                $completed.Add([pscustomobject]$outcome)
                $receipt.completedCases += $entry.Id
                if ($entry.Id -cin 'identity','baseline-witness','seeded-witness','unsupported-command-refusal') {
                    $receipt.checks += $entry.Id
                }
            } catch {
                throw "gameplay-simulator/$($entry.Id) [$($entry.File)] $($_.Exception.Message) at $($_.InvocationInfo.PositionMessage)"
            }
        }
        if (!$CaseId -and ($state.Selected.Count -ne 4 -or $receipt.units.passed -ne 4 -or
            !$receipt.units.duplicateRefused -or $receipt.checks.Count -ne 4 -or $receipt.build.artifacts.Count -ne 2)) {
            throw 'Incomplete simulator unit or CLI evidence.'
        }
        foreach ($name in $receipt.build.artifacts.Keys) {
            $path = Join-Path $runPaths.testing $name
            if ((Get-FileHash -LiteralPath $path).Hash -cne $receipt.build.artifacts[$name]) {
                throw "Simulator artifact changed: $name"
            }
        }
        if ($state.Units -and (Get-FileHash -LiteralPath $state.Units.Path).Hash -cne $receipt.units.logSha256) {
            throw 'Simulator unit results changed during observation.'
        }
        if (!$readerOnly -and ((Get-FileHash -LiteralPath $state.Compiler,$state.Linker).Hash -join '|') -cne ($toolHashes -join '|')) {
            throw 'Simulator compiler input changed during observation.'
        }
    }
    $stateCheck = Get-ResultState $root $receipt.inputs $receipt.inputPaths
    if ($stateCheck -cne 'current') { throw "Simulator inputs changed during observation: $stateCheck" }
    $response = [pscustomobject]@{
        Suite=$plan.Name; Scope=$receipt.scope; Result='pass'; Cases=$completed.ToArray()
    }
    Assert-SuiteResult $plan $response
    $receipt.exitCode = 0
    $receipt.result = 'pass'
} catch {
    $receipt.result = 'fail'
    if (!$receipt.exitCode) { $receipt.exitCode = 1 }
    $receipt.error = $_.Exception.Message
    throw
} finally {
    Write-RunReceipt $runPaths $receipt
}
if ($receipt.result -cne 'pass' -or $receipt.exitCode -ne 0) {
    throw "Simulator receipt $($receipt.result): $($receipt.error)"
}
$response
