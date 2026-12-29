param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Proof='concurrent-same-player'; Expected='Missing complete single-effect motion evidence'; Change={
        param($e) $e.Motion.ObservedTicks = @(3201..3254)
    }}
Assert-LegacyDisproof $case
[pscustomobject]@{Id='gap-in-motion-window'; Proof=$case.Proof; Expected=$case.Expected}
