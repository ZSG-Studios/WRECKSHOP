param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-NativeReplacementMutation @(2,'4022000000000000','4024000000000000','before expiry')
'retirement-at-deadline'
