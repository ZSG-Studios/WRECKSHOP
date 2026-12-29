param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../disposal.ps1"

$ctx.imageOutcome = 'throw'
$problems = @(Complete-LiveRoleTeardown $ctx)
if ($problems.Count -ne 1 -or $problems[0] -cne 'Process or image finalization did not complete' -or
    $ctx.imageVerification.released -or $ctx.workers[0].process.Calls -ne 1) {
    throw 'A thrown finalizer must leave release unconfirmed.'
}
