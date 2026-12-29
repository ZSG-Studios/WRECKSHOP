param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
Assert-NativeReplacementMutation @(2,'"oldExpiryNs":null','"oldExpiryNs":750','before expiry')
'legacy-expiry-substitution'
