param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../publication.ps1"

$publication = 'downgrade'
$problem = Publish-LiveSessionResult $paths @{} $result $null
if ($problem -cne 'Session receipt rejected the result' -or $result.exitCode -ne 1 -or
    $result.result -cne 'fail' -or $calls.receipt -ne 1) { throw 'A receipt downgrade was ignored.' }
