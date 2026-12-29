param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Proof='concurrent-same-player'; Expected='Missing replacement retirement before timeout'; Change={
        param($e) $e.Host.Retirement.HostProcess = 84
    }}
Assert-LegacyDisproof $case
[pscustomobject]@{Id='foreign-retirement-host'; Proof=$case.Proof; Expected=$case.Expected}
