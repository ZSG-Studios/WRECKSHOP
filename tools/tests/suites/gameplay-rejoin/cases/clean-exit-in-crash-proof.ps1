param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Proof='crash-rejoin-inside-timeout'; Expected='Replacement did not follow the observed crash exit'; Change={
        param($e) $e.Lifecycle.OriginalExitKind = 'Clean'
    }}
Assert-LegacyDisproof $case
[pscustomobject]@{Id='clean-exit-in-crash-proof'; Proof=$case.Proof; Expected=$case.Expected}
