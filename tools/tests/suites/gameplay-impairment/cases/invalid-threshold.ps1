param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$ids = 'e0','e1','e2','e3','e4'
$options = @{ EventIds = $ids; Seed = 1; LossPer10000 = 10001 }
$observed = $null
try { $null = Invoke-LiveImpairmentModel @options } catch { $observed = $_ }
if ($observed.FullyQualifiedErrorId -cnotlike 'ParameterArgumentValidationError*' -or
    $observed.Exception.ParameterName -cne 'LossPer10000') { throw 'Expected argument refusal for LossPer10000' }
'invalid-threshold'
