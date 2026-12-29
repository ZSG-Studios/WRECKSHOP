param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Proof='concurrent-same-player'; Expected='Missing complete single-effect motion evidence'; Change={
        param($e) $e.Motion.MotionEffects += @{Generation=8;Tick=3240;DeltaXmm=-10;RequestId=67}
    }}
Assert-LegacyDisproof $case
[pscustomobject]@{Id='duplicate-generation-effect'; Proof=$case.Proof; Expected=$case.Expected}
