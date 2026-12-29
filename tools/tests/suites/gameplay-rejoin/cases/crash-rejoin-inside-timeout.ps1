param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-RejoinPlan 'crash-rejoin-inside-timeout'
[pscustomobject]@{Id='crash-rejoin-inside-timeout'; Directory=$scratch}
