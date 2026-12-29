param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$ids = 'e0','e1','e2','e3','e4'
$options = @{ LatencyTicks = 3 }
$result = Invoke-LiveImpairmentModel -EventIds $ids -Seed 1 @options
Assert-ImpairmentVector $result 'e0@3/0 e1@4/0 e2@5/0 e3@6/0 e4@7/0' '5/0/0/0/0/5'
'delay'
