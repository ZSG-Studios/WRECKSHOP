#Requires -Version 7.2
[CmdletBinding()]
param([switch] $Offline)

$ErrorActionPreference = 'Stop'

function Assert-SimulatorIdentity([Collections.IDictionary] $Identity) {
    if ($Identity.name -isnot [string] -or $Identity.name -cne 'wreckshop-test-simulator' -or $Identity.version -isnot [string] -or $Identity.version -cne '0.1.0' -or
        ($Identity.schemaVersion -isnot [long] -and $Identity.schemaVersion -isnot [int]) -or
        $Identity.schemaVersion -ne 1) {
        throw 'Simulator identity or configuration schema differs from the reviewed fixture.'
    }
}

function Assert-SimulatorRows([object[]] $Observed, [object[]] $Expected, [string] $Label) {
    if ($Observed.Count -ne $Expected.Count) { throw "$Label count differs from QA4." }
    for ($i = 0; $i -lt $Expected.Count; $i++) {
        $actual = $Observed[$i]
        $expectedRow = $Expected[$i]
        if ($actual -isnot [Collections.IDictionary] -or $actual.Count -ne $expectedRow.Count) {
            throw "$Label row $i has a different shape."
        }
        foreach ($key in $expectedRow.Keys) {
            $value = $actual[$key]
            $wanted = $expectedRow[$key]
            if ($key -cnotin $actual.Keys -or (($null -eq $value) -ne ($null -eq $wanted)) -or
                ($wanted -is [string] -and ($value -isnot [string] -or $value -cne $wanted)) -or
                ($wanted -is [bool] -and ($value -isnot [bool] -or $value -ne $wanted)) -or
                ($wanted -is [int] -and (($value -isnot [int] -and $value -isnot [long]) -or $value -ne $wanted))) {
                throw "$Label row $i field $key differs from QA4."
            }
        }
    }
}

function Assert-SimulatorWitness([Collections.IDictionary] $Witness, [Collections.IDictionary] $Oracle) {
    Assert-SimulatorIdentity $Witness
    if ($Witness.Count -ne 5 -or $Witness.baseline -isnot [Collections.IDictionary] -or
        $Witness.seeded -isnot [Collections.IDictionary]) { throw 'Simulator must witness both profiles.' }
    if (($Oracle.EventIds -join ',') -cne 'e0,e1,e2,e3,e4' -or ($Oracle.Dropped -join ',') -cne 'e2') {
        throw 'The QA4 fixture must retain its five distinct IDs and seeded drop.'
    }
    foreach ($profile in 'baseline', 'seeded') {
        $report = $Witness[$profile]
        if ($report.Count -ne 5 -or $report.tickRateHz -ne 60 -or
            ($report.tickRateHz -isnot [int] -and $report.tickRateHz -isnot [long])) {
            throw "$profile must use the logical QA4 tick rate and exact report shape."
        }
        $config = @{ seed = $Oracle.Policy.Seed }
        foreach ($key in 'LatencyTicks','JitterTicks','ReorderDelayTicks','LossPer10000','DuplicatePer10000','ReorderPer10000') {
            $field = $key.Substring(0,1).ToLowerInvariant() + $key.Substring(1)
            $config[$field] = if ($profile -ceq 'seeded') { $Oracle.Policy[$key] } else { 0 }
        }
        Assert-SimulatorRows @($report.config) @($config) "$profile config"
        if ($report.inputs -isnot [array] -or $report.inputs.Count -ne $Oracle.EventIds.Count) {
            throw "$profile input ID count differs from QA4."
        }
        for ($i = 0; $i -lt $report.inputs.Count; $i++) {
            if (($report.inputs[$i] -isnot [int] -and $report.inputs[$i] -isnot [long]) -or $report.inputs[$i] -ne $i) {
                throw "$profile input IDs differ from QA4."
            }
        }
        $deliveries = if ($profile -ceq 'baseline') {
            @(for ($i = 0; $i -lt $Oracle.EventIds.Count; $i++) {
                @{ deliveryTick = $i; eventId = $i; sourceTick = $i; copy = 0 }
            })
        } else {
            @($Oracle.Deliveries | ForEach-Object {
                @{ deliveryTick = $_.DeliveryTick; eventId = [array]::IndexOf($Oracle.EventIds, $_.EventId)
                    sourceTick = $_.SourceTick; copy = $_.Copy }
            })
        }
        # Independent QA4 jitter/reorder cases and the combined loss ledger.
        $expectedJitter = if ($profile -ceq 'seeded') { @(0,2,2,0,2) } else { @(0,0,0,0,0) }
        $reordered = if ($profile -ceq 'seeded') { @(0,4) } else { @() }
        $decisions = @(for ($i = 0; $i -lt $Oracle.EventIds.Count; $i++) {
            $original = $deliveries | Where-Object { $_.eventId -eq $i -and $_.copy -eq 0 }
            $copy = @($deliveries | Where-Object { $_.eventId -eq $i -and $_.copy -eq 1 }).Count -eq 1
            $drop = $profile -ceq 'seeded' -and $Oracle.EventIds[$i] -cin $Oracle.Dropped
            @{ eventId = $i; sourceTick = $i; dropped = $drop
                jitterTicks = $expectedJitter[$i]; duplicateSelected = ($copy -or $drop)
                reorderSelected = ($i -in $reordered)
                reorderDelayTicks = $(if ($i -in $reordered) { $Oracle.Policy.ReorderDelayTicks } else { 0 })
                deliveryTick = $(if ($original) { $original.deliveryTick } else { $null }) }
        })
        if ($report.decisions -isnot [array] -or $report.deliveries -isnot [array]) {
            throw "$profile requires decision and delivery arrays."
        }
        Assert-SimulatorRows $report.decisions $decisions "$profile decisions"
        Assert-SimulatorRows $report.deliveries $deliveries "$profile deliveries"
    }
}

if (!$Offline -or !$IsWindows -or $null -ne [Environment]::GetEnvironmentVariable('WRECKSHOP_VALIDATION_SLOT','Process')) {
    throw 'Use --offline test-live-simulator on the primary Windows workspace.'
}
. "$PSScriptRoot/../../workspace.ps1"
. "$PSScriptRoot/../../windows/toolchain.ps1"
. "$PSScriptRoot/../../discovery.ps1"
Assert-ValidationMain
$subject = 'multiplayer/test-live-simulator'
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
$receipt = New-RunReceipt $subject @('tools/xmake.ps1','--offline','test-live-simulator')
$receipt.required = 'compiler','linker','artifacts'
$receipt.build.role = 'Windows offline test simulator'
$receipt.inputPaths = @(
    'xmake.lua','tools/xmake.ps1','tools/workspace.ps1','tools/runs.ps1','tools/discovery.ps1',
    'tools/windows/toolchain.ps1','tools/windows/rust.psd1','tools/windows/packages.psd1',
    'tools/tests/multiplayer/simulator-cases.ps1','tools/tests/multiplayer/session-gates.psd1',
    'tools/tests/multiplayer/simulator/main.rs','tools/tests/multiplayer/simulator/simulator.rs',
    'tools/tests/multiplayer/simulator/cases.rs'
)
try {
    foreach ($folder in $runPaths.logs,$runPaths.testing) {
        Assert-ValidationDirectory $folder -AllowMissing
        [void][IO.Directory]::CreateDirectory($folder)
    }
    Assert-ValidationDirectory $runPaths.validation -AllowMissing
    $receipt.inputs = Get-InputHashes $root $receipt.inputPaths
    $reviewedInputs = @{
        'tools/tests/multiplayer/session-gates.psd1' = '95905B7DFDFB9D1B0CE5070B63A1FC568B0913BAA0A337D07F938DED33A04428'
        'tools/tests/multiplayer/simulator/main.rs' = 'FBBCD1CC51D601825CB871074EA17766266478B4A775EFE755AF0878EF32CB7C'
        'tools/tests/multiplayer/simulator/simulator.rs' = 'B0FCB4A91513E5705B9FE32DB0172BF9FF3F97FD06E4B1E63E8347E64A9A4C99'
        'tools/tests/multiplayer/simulator/cases.rs' = '0B88835219F4BE5AF9CAA6884ED8A409565EDA3C446976FEC5B0F3EC26750131'
    }
    foreach ($key in $reviewedInputs.Keys) {
        if ($receipt.inputs[$key] -cne $reviewedInputs[$key]) { throw "Unreviewed simulator input: $key" }
    }
    $oracle = (Import-PowerShellDataFile -LiteralPath "$PSScriptRoot/session-gates.psd1").Impairment
    Invoke-InWorkspace {
        Assert-RecordedCompiler
        $compiler = "$rust/bin/rustc.exe"
        $linker = "$rust/lib/rustlib/$($pin.Target)/bin/rust-lld.exe"
        $compilerLog = "$($runPaths.logs)/compile.log"
        $program = "$($runPaths.testing)/wreckshop-test-simulator.exe"
        $toolHashes = @((Get-FileHash -LiteralPath $compiler,$linker).Hash)
        $version = @(& $compiler -vV)
        if ($LASTEXITCODE -or "host: $($pin.Target)" -cnotin $version -or "release: $($pin.Version)" -cnotin $version) { throw 'Missing pinned Rust host identity.' }
        $receipt.build.compiler = $version -join [char]10
        $receipt.build.linker = 'toolchain rust-lld.exe'
        $receipt.build.toolSha256 = @{ rustc = $toolHashes[0]; linker = $toolHashes[1] }
        Invoke-Compiler $compiler --edition=2021 --target $pin.Target -C "linker=$linker" -C link-self-contained=yes "$PSScriptRoot/simulator/main.rs" -o $program
        $artifact = (Get-FileHash -LiteralPath $program).Hash
        $receipt.build.artifacts = @{ 'wreckshop-test-simulator.exe' = $artifact }
        foreach ($command in 'identity','self-test','unsupported') {
            $stdout = "$($runPaths.logs)/$command.log"
            & $program $command > $stdout 2> "$($runPaths.logs)/$command-stderr.log"
            $exitCode = $LASTEXITCODE
            if ($command -ceq 'unsupported') {
                if ($exitCode -ne 2 -or (Get-Item -LiteralPath $stdout).Length -ne 0) { throw 'Unsupported simulator command did not refuse with exit 2 and empty stdout.' }
                continue
            }
            if ($exitCode -ne 0 -or (Get-Item -LiteralPath "$($runPaths.logs)/$command-stderr.log").Length) {
                throw "Simulator $command failed or emitted unexpected diagnostics."
            }
            $report = Get-Content -LiteralPath $stdout -Raw | ConvertFrom-Json -AsHashtable
            if ($report -isnot [Collections.IDictionary]) { throw "Simulator $command did not produce one JSON object." }
            if ($command -ceq 'identity') {
                if ($report.Count -ne 3) { throw 'Simulator identity has unexpected fields.' }
                Assert-SimulatorIdentity $report
                $receipt.simulator = $report
            } else { Assert-SimulatorWitness $report $oracle }
        }
        if ((Get-FileHash -LiteralPath $program).Hash -cne $artifact -or
            ((Get-FileHash -LiteralPath $compiler,$linker).Hash -join '|') -cne ($toolHashes -join '|')) {
            throw 'Simulator artifact or compiler input changed during observation.'
        }
    }
    $after = Get-InputHashes $root $receipt.inputPaths
    foreach ($key in $receipt.inputs.Keys) {
        if ($after[$key] -cne $receipt.inputs[$key]) { throw "Simulator input changed during execution: $key" }
    }
    $receipt.checks = @('identity','baseline-witness','seeded-witness','unsupported-command-refusal')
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
