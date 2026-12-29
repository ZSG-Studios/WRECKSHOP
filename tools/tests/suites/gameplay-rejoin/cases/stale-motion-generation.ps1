param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Proof='concurrent-same-player'; Expected='Wrong generation or movement request settled'; Change={
        param($e) $e.Motion.MotionEffects[0].Generation = 8
    }}
Assert-LegacyDisproof $case
[pscustomobject]@{Id='stale-motion-generation'; Proof=$case.Proof; Expected=$case.Expected}
