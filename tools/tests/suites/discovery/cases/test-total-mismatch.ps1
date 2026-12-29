#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    Assert-TestRun $copy "$workers passed;" "$($workers + 1) passed;" "results: wreckshop_worker lists $workers tests, Cargo announced $workers and totalled $($workers + 1)"
    $sample = @{ UnitTests = @{ demo = @('one') }; IgnoredTests = @() }
    $valid = @(Get-StubBlock 'demo' 'one')
    $summary = $valid[-1]
    Assert-Findings (Compare-CargoTests $valid $sample).Problems @()
    foreach ($invalid in @(
        $summary.Replace('ok.', 'FAILED.')
        $summary.Replace('1 passed; 0 failed', '0 passed; 1 failed')
        $summary.Replace('1 passed; 0 failed; 0 ignored', '0 passed; 0 failed; 1 ignored')
        $summary.Replace('0 measured', '1 measured')
    )) {
        Assert-Findings (Compare-CargoTests ($valid[0..2] + $invalid) $sample).Problems 'results: demo Cargo verdict or status counts disagree with the test rows'
    }
    $malformed = $valid.Clone()
    $malformed[2] += ', ignored'
    if ('results: unrecognized or misplaced Cargo test row' -cnotin (Compare-CargoTests $malformed $sample).Problems) {
        throw 'A malformed passing row was credited.'
    }
    Assert-Findings (Compare-CargoTests ($valid + $summary) $sample).Problems 'results: expected one Cargo summary per test block'
    Assert-Findings (Compare-CargoTests ($valid + 'test late ... ok') $sample).Problems 'results: unrecognized or misplaced Cargo test row'
}
