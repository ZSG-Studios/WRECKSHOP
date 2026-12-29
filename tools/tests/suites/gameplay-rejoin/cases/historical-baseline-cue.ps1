param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Proof='concurrent-same-player'; Expected='Replacement baseline disagrees or replayed a cue'; Change={
        param($e) $e.Host.Baseline.CueIds = @(44)
    }}
Assert-LegacyDisproof $case
[pscustomobject]@{Id='historical-baseline-cue'; Proof=$case.Proof; Expected=$case.Expected}
