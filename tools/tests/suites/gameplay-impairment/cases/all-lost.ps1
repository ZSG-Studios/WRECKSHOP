param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$ids = 'e0','e1','e2','e3','e4'
$options = @{ LossPer10000 = 10000; DuplicatePer10000 = 10000 }
$result = Invoke-LiveImpairmentModel -EventIds $ids -Seed 1 @options
Assert-ImpairmentVector $result '' '5/5/0/0/0/0'
'all-lost'
