#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../suites/gameplay-common.ps1"
$report = & "$PSScriptRoot/../suites/gameplay-impairment/run.ps1"
$inventory = @(
    @{ Id = 'identity' }
    @{ Id = 'delay' }
    @{ Id = 'loss' }
    @{ Id = 'jitter' }
    @{ Id = 'duplicate' }
    @{ Id = 'reorder' }
    @{ Id = 'combined' }
    @{ Id = 'all-lost' }
    @{ Id = 'repeat-and-loss-ledger' }
    @{ Id = 'consumer-delivery' }
    @{ Id = 'empty' }
    @{ Id = 'duplicate-input-id' }
    @{ Id = 'invalid-input-id' }
    @{ Id = 'invalid-seed' }
    @{ Id = 'invalid-threshold' }
    @{ Id = 'negative-delay' }
)
Assert-GameplayOrder 'gameplay-impairment' $inventory.Id $report.Cases.Value
foreach ($row in $report.Cases) { "PASS $($row.Id)" }
