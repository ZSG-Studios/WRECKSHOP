#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../../../../live/session/processes.ps1"
$context = @{ timeoutSeconds=60; clock=@{Elapsed=@{TotalSeconds=59.999}} }
$launch = @{ substep='open-logs' }
Assert-LiveRoleStartDeadline $context $launch
if ($launch.substep -cne 'open-logs') { throw 'An unexpired launch was changed.' }
foreach ($elapsed in 60,61) {
    $context.clock.Elapsed.TotalSeconds = $elapsed
    $launch = @{}
    try { Assert-LiveRoleStartDeadline $context $launch; throw 'Expired role was allowed.' }
    catch {
        if ($_.Exception.Message -cne 'Session deadline expired' -or
            $launch.substep -cne 'verify-session-deadline' -or $launch.reason -cne 'session-deadline-expired') { throw }
    }
}
$source = Get-Content -LiteralPath "$PSScriptRoot/../../../../live/session/processes.ps1" -Raw
if ($source -cnotmatch 'Assert-LiveRoleStartDeadline \$Context \$launch\s+\$launch\.substep = ''start-native-process''\s+\$timing\.nativeStartStartedMilliseconds = [^\r\n]+\s+try \{ \$process = \[Diagnostics\.Process\]::Start\(\$info\)') {
    throw 'Deadline must be checked immediately before native start.'
}
