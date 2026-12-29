param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../disposal.ps1"

$problems = @(Complete-LiveRoleTeardown $ctx)
if ($problems.Count -or !$ctx.imageVerification.released -or $ctx.unavailable -or
    ($ctx.cleaned -join '|') -cne 'A|Host' -or $ctx.workers[0].process.Calls -ne 1) {
    throw 'Clean teardown must complete once with positive release evidence.'
}
