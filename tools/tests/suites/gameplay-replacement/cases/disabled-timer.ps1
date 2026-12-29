param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-NativeReplacementMutation @(2,'"active"','"disabled"','snapshot')
'disabled-timer'
