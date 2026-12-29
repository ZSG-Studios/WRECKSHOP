param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-NativeReplacementMutation @(3,'"clockEpoch":5','"clockEpoch":6','clock differs')
'foreign-clock-epoch'
