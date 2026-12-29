param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Proof='concurrent-same-player'; Expected='No observed live-process overlap'; Change={
        param($e) $e.Lifecycle.ReplacementAttemptOrder = 5
    }}
Assert-LegacyDisproof $case
[pscustomobject]@{Id='attempt-after-exit'; Proof=$case.Proof; Expected=$case.Expected}
