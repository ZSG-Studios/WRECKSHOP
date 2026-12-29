param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../disposal.ps1"

$ctx.imageOutcome = 'fault'
$problems = @(Complete-LiveRoleTeardown $ctx)
if ($problems.Count -ne 1 -or $problems[0] -cne 'Reviewed image lease disposal failed for client' -or
    $ctx.imageVerification.released -or ($ctx.cleaned -join '|') -cne 'A|Host') {
    throw 'Image disposal failure must withhold release even after clean process teardown.'
}
