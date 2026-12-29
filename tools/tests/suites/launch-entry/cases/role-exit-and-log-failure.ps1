#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../../../../live/session/processes.ps1"
. "$PSScriptRoot/../../../../live/session/observations.ps1"
$session = Get-Content -LiteralPath "$PSScriptRoot/../../../../live/session.ps1" -Raw
if (!$session.Contains('Test-LiveRoleFailureMessage $_.Exception.Message')) { throw 'Session dropped the role failure filter.' }
foreach ($role in 'Host','Blank','A','B','BClean','BCrash','Incompatible') {
    $child = @{process=@{HasExited=$true}; pumps=@(); record=@{attempt=1}}
    $ctx = @{clock=@{Elapsed=@{TotalSeconds=1}}; timeoutSeconds=60; active=@{}}
    $ctx.active[$role] = $child
    foreach ($code in -1073741510,0,1) {
        $child.process.ExitCode = $code
        try { Assert-LiveTime $ctx; throw 'Early role exit passed.' }
        catch {
            if ($_.Exception.Message -cne "$role exited early with code $code" -or
                !(Test-LiveRoleFailureMessage $_.Exception.Message)) { throw }
        }
    }
    $child.process.HasExited = $false
    $child.pumps = @(@{IsFaulted=$true; IsCanceled=$false})
    try { Assert-LiveTime $ctx; throw 'Faulted role log passed.' }
    catch {
        if ($_.Exception.Message -cne "$role log capture failed" -or
            !(Test-LiveRoleFailureMessage $_.Exception.Message)) { throw }
    }
}
foreach ($invalid in 'Unknown exited early with code 1','A exited early with code 1 detail','A exited early with code 2147483648',
    'Host log capture failed extra','BClean did not finish its ordinary stop extra') {
    if (Test-LiveRoleFailureMessage $invalid) { throw 'Unbounded role diagnostic accepted.' }
}
