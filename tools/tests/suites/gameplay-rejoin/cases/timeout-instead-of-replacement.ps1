param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Proof='crash-rejoin-inside-timeout'; Expected='Missing replacement retirement before timeout'; Change={
        param($e) $e.Host.Retirement.Reason = 'timeout'
    }}
Assert-LegacyDisproof $case
[pscustomobject]@{Id='timeout-instead-of-replacement'; Proof=$case.Proof; Expected=$case.Expected}
