param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../publication.ps1"

$publication = 'receipt'
$problem = Publish-LiveSessionResult $paths @{} $result $primary
if ($problem -cne "$primary; Session receipt publication failed" -or $result.error -cne $primary -or
    $result.exitCode -ne 1 -or $result.result -cne 'fail' -or $result.launcherSha256 -cne ('A' * 64) -or
    $calls.manifest -ne 1 -or $calls.hash -ne 1 -or $calls.receipt -ne 1) {
    throw 'Receipt publication masked the original launcher failure.'
}
