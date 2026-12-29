param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$ids = 'e0','e1','e2','e3','e4'
$options = @{ EventIds = $ids; Seed = 1; LatencyTicks = -1 }
$observed = $null
try { $null = Invoke-LiveImpairmentModel @options } catch { $observed = $_ }
if ($observed.FullyQualifiedErrorId -cnotlike 'ParameterArgumentValidationError*' -or
    $observed.Exception.ParameterName -cne 'LatencyTicks') { throw 'Expected argument refusal for LatencyTicks' }
'negative-delay'
