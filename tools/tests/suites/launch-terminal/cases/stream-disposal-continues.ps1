param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../disposal.ps1"

$ctx.children[1].streams[0].Fault = $true
$ctx.imageOutcome = 'fault'
$problems = @(Complete-LiveRoleTeardown $ctx)
if ($problems.Count -ne 2 -or $problems[0] -cne 'Could not dispose A log stream' -or
    $problems[1] -cne 'Reviewed image lease disposal failed for client' -or $ctx.imageVerification.released -or
    !$ctx.unavailable -or ($ctx.cleaned -join '|') -cne 'Host' -or
    $ctx.children[1].streams[0].Calls -ne 1 -or $ctx.children[1].streams[1].Calls -ne 1 -or
    $ctx.children[1].process.Calls -ne 1 -or $ctx.children[0].process.Calls -ne 1 -or
    $ctx.workers[0].process.Calls -ne 1) { throw 'Disposal lost an error, skipped cleanup or claimed release.' }
