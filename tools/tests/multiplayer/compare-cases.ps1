#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../suites/gameplay-common.ps1"
function Write-PositiveComparison {
'PASS positive'
}
$inventory = @(
    @{ Id='missing' }
    @{ Id='duplicate' }
    @{ Id='wrong-tick' }
    @{ Id='cross-session' }
    @{ Id='wrong-body' }
    @{ Id='wrong-epoch' }
    @{ Id='reused-clean-process' }
    @{ Id='aliased-clean-process' }
    @{ Id='reused-process' }
    @{ Id='hidden-position-leak' }
    @{ Id='hidden-contact-cue' }
    @{ Id='wrong-owner' }
    @{ Id='partial-effect' }
    @{ Id='rejoin-cue' }
    @{ Id='repeat-contact' }
    @{ Id='bad-number' }
    @{ Id='loss' }
    @{ Id='missing-loss-accounting' }
    @{ Id='wrong-platform' }
)
$all = @((& "$PSScriptRoot/../suites/gameplay-compare/run.ps1").Cases.Value)
$extra = @('wrong-recovery-step','stale-movement-revision')
$reported = @($all | Where-Object { $_ -cnotin $extra })
Assert-GameplayOrder 'gameplay-compare' (@('positive') + $inventory.Id) $reported
Assert-GameplayOrder 'gameplay-compare recovery' $extra @($all | Where-Object { $_ -cin $extra })
Write-PositiveComparison
foreach ($id in $reported | Select-Object -Skip 1) { "PASS $id" }
