param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"

$options = @{ EventIds = @('e0','e0'); Seed = 1 }
$observed = $null
try { $null = Invoke-LiveImpairmentModel @options } catch { $observed = $_ }
if ($observed.Exception.Message -cne 'Event IDs must be unique opaque synthetic IDs') { throw 'Expected an event ID refusal' }
'duplicate-input-id'
