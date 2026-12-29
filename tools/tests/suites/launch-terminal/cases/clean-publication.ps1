param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../publication.ps1"

$publication = 'pass'
$problem = Publish-LiveSessionResult $paths @{} $result $null
if ($problem -or $result.exitCode -ne 0 -or $result.result -cne 'pass' -or
    $result.launcher -cne 'launcher.json' -or $result.launcherSha256 -cne ('A' * 64) -or
    $calls.manifest -ne 1 -or $calls.hash -ne 1 -or $calls.receipt -ne 1) {
    throw 'Clean publication lost the launcher identity or the successful receipt.'
}
