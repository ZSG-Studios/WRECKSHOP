param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../publication.ps1"

$publication = 'manifest'
$problem = Publish-LiveSessionResult $paths @{} $result $primary
if ($problem -cne "$primary; Launcher manifest publication failed" -or $result.error -cne $problem -or
    $result.exitCode -ne 1 -or $result.result -cne 'fail' -or $null -ne $result.launcherSha256 -or
    $calls.manifest -ne 1 -or $calls.hash -ne 0 -or $calls.receipt -ne 1) {
    throw 'Manifest failure lost the original error or the failed receipt.'
}
