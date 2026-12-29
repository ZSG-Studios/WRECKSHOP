param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Proof='concurrent-same-player'; Expected='No observed live-process overlap'; Change={
        param($e) $e.Lifecycle.OriginalExitOrder = 2; $e.Lifecycle.ReplacementStartOrder = 3
    }}
Assert-LegacyDisproof $case
[pscustomobject]@{Id='overlap-after-exit'; Proof=$case.Proof; Expected=$case.Expected}
