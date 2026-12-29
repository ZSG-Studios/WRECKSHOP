param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$ids = 'e0','e1','e2','e3','e4'
$options = @{ DuplicatePer10000 = 5000 }
$result = Invoke-LiveImpairmentModel -EventIds $ids -Seed 1 @options
Assert-ImpairmentVector $result 'e0@0/0 e0@1/1 e1@1/0 e1@2/1 e2@2/0 e2@3/1 e3@3/0 e4@4/0' '5/0/3/0/0/8'
'duplicate'
