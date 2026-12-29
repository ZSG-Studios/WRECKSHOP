param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$empty = Invoke-LiveImpairmentModel -EventIds @() -Seed 1
Assert-Equal "$($empty.Decisions.Count)/$($empty.Deliveries.Count)" '0/0' 'empty'
'empty'
