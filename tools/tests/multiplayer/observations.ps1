#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../suites/gameplay-common.ps1"
$report = & "$PSScriptRoot/../suites/gameplay-observations/run.ps1"
$inventory = @(
    @{ Name='missing-recipient' }
    @{ Name='duplicate-recipient' }
    @{ Name='wrong-tick' }
    @{ Name='missing-cues' }
    @{ Name='dropped' }
    @{ Name='different-run' }
    @{ Name='wrong-worker-tick' }
    @{ Name='missing-worker' }
    @{ Name='wrong-crash-process' }
    @{ Name='wrong-clean-process' }
    @{ Name='wrong-clean-epoch' }
    @{ Name='reused-clean-process' }
    @{ Name='missing-clean-trace' }
    @{ Name='different-host-row-session' }
)
$result = [pscustomobject]@{
    Result = $report.Result
    Positive = @('matched-process-attempts','preserve-recipient-disagreement')
    Negative = @($inventory.Name)
}
Assert-GameplayOrder 'gameplay-observations' ($result.Positive + $result.Negative) $report.Cases.Value
$result

& "$PSScriptRoot/full-display-readiness.ps1"
& "$PSScriptRoot/full-plan-cases.ps1"
& "$PSScriptRoot/d29-projection-cases.ps1"
