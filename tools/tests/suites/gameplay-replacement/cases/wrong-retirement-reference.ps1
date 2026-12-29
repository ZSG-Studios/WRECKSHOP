param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-NativeReplacementMutation @(3,'"retirementRef":2','"retirementRef":1','reference differs')
'wrong-retirement-reference'
