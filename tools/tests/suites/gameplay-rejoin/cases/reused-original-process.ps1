param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Proof='concurrent-same-player'; Expected='Missing distinct observed process order'; Change={
        param($e) $e.Lifecycle.ReplacementProcess = $e.Lifecycle.OriginalProcess
    }}
Assert-LegacyDisproof $case
[pscustomobject]@{Id='reused-original-process'; Proof=$case.Proof; Expected=$case.Expected}
