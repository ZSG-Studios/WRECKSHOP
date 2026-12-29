param([hashtable] $Inputs = @{})
. "$PSScriptRoot/../fixtures.ps1"
. "$PSScriptRoot/../first-return.ps1"
$linked = Confirm-LiveFirstReturn $first $entry $next $actor @($retired) @($take,$move) 1854 2054
if ($linked.retirement -ne 15 -or $linked.reason -cne 'unknown' -or $linked.move -ne 19) { throw 'Wrong first return evidence' }
'first-return-retirement'
