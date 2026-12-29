param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Proof='concurrent-same-player'; Expected='Original holding state or replacement generation differs'; Change={
        param($e) $e.Host.Replacement.Player = 41
    }}
Assert-LegacyDisproof $case
[pscustomobject]@{Id='changed-replacement-player'; Proof=$case.Proof; Expected=$case.Expected}
