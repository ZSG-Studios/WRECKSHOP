#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../../../../live/session/processes.ps1"
. "$PSScriptRoot/../../../../live/session/observations.ps1"
foreach ($reason in 'has no active attempt', 'quit marker appeared before the stop request',
    'needs an independently observed baseline before clean leave', 'stop deadline elapsed before pixel evidence',
    'exited before the requested Clean', 'exited before the requested Crash', 'did not stop within its deadline',
    'stop logs did not drain', 'leave request does not match the observed epoch',
    'disconnect did not follow the matching leave request', 'local exit diagnostic missing or ambiguous') {
    if (!(Test-LiveRoleFailureMessage "BClean $reason") -or (Test-LiveRoleFailureMessage "BClean $reason extra")) {
        throw "Incorrect public stop diagnostic for $reason"
    }
}
foreach ($role in 'Host','A','B','Blank','Incompatible','BClean','BCrash') {
    try { Confirm-LiveStopTrace $role Clean 1 9 @() @(); throw 'Nonzero clean stop passed.' }
    catch {
        if ($_.Exception.Message -cne "$role did not finish its ordinary stop" -or
            !(Test-LiveRoleFailureMessage $_.Exception.Message)) { throw }
    }
}
try { Confirm-LiveStopTrace B Crash 1 0 @() @(); throw 'Zero crash exit passed.' }
catch {
    if ($_.Exception.Message -cne 'B did not produce a distinct crash exit' -or
        !(Test-LiveRoleFailureMessage $_.Exception.Message)) { throw }
}
$crash = Confirm-LiveStopTrace B Crash 1 9 @() @()
if ($crash.verdict -cne 'crash-exit' -or $crash.epoch -ne 1) { throw 'Distinct crash exit lost.' }
