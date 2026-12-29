param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
$case = @{Expected='Native clock is absent or differs across observations'; Change={param($e) $e.NativeExpiry.Journal.Rows[2].nativePoint.clockEpoch=4}}
Assert-NativeDisproof $case
[pscustomobject]@{Id='foreign-clock-epoch'; Expected=$case.Expected}
