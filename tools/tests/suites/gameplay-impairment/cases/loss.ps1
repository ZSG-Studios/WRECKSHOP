param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$ids = 'e0','e1','e2','e3','e4'
$options = @{ LossPer10000 = 6800 }
$result = Invoke-LiveImpairmentModel -EventIds $ids -Seed 1 @options
Assert-ImpairmentVector $result 'e0@0/0 e1@1/0 e3@3/0 e4@4/0' '5/1/0/0/0/4'
'loss'
