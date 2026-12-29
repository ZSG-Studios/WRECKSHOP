param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$ids = 'e0','e1','e2','e3','e4'
$options = @{ JitterTicks = 2 }
$result = Invoke-LiveImpairmentModel -EventIds $ids -Seed 1 @options
Assert-ImpairmentVector $result 'e0@0/0 e1@3/0 e3@3/0 e2@4/0 e4@6/0' '5/0/0/0/1/5'
'jitter'
