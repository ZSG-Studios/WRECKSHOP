param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../first-return.ps1"
$first.stopDiagnostics.requestedTick = 1839
$previous = $entry.Clone()
$previous.tick = 1840
$previous.sequence = 12
$previous.action = 'right'
$linked = Confirm-LiveFirstReturn $first $entry $next $actor @($retired) @($previous,$take,$move) 1854 2054
if ($linked.move -ne 19 -or $linked.take -ne 17) { throw 'Previous recovery action crossed the Host checkpoint' }
'first-return-lagging-client'
