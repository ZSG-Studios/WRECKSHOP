param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-RejoinPlan 'concurrent-same-player'
[pscustomobject]@{Id='concurrent-same-player'; Directory=$scratch}
