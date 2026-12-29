param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Proof='concurrent-same-player'; Expected='Replacement baseline disagrees or replayed a cue'; Change={
        param($e) $e.Host.Baseline.RecipientOwnerGeneration = 8
    }}
Assert-LegacyDisproof $case
[pscustomobject]@{Id='stale-baseline-owner'; Proof=$case.Proof; Expected=$case.Expected}
