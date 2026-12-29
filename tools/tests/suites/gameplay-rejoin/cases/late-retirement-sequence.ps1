param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Proof='concurrent-same-player'; Expected='Missing replacement retirement before timeout'; Change={
        param($e) $e.Host.Retirement.Sequence = 34
    }}
Assert-LegacyDisproof $case
[pscustomobject]@{Id='late-retirement-sequence'; Proof=$case.Proof; Expected=$case.Expected}
