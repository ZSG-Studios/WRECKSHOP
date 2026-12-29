param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$ids = 'e0','e1','e2','e3','e4'
$options = Get-CombinedImpairmentOptions
$result = Invoke-LiveImpairmentModel -EventIds $ids -Seed 1 @options
Assert-ImpairmentVector $result 'e1@5/0 e3@5/0 e1@6/1 e0@7/0 e0@8/1 e4@13/0' '5/1/2/2/1/6'
'combined'
