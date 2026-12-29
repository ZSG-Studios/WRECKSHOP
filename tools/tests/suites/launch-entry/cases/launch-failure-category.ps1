#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../../../../live/session/processes.ps1"
$native = [ComponentModel.Win32Exception]::new(2)
$wrapped = [InvalidOperationException]::new('fixture', $native)
foreach ($sample in @(
    @{Step='start-native-process'; Error=$wrapped; Kind='native-os-error'}
    @{Step='start-native-process'; Error=[UnauthorizedAccessException]::new(); Kind='access-denied'}
    @{Step='open-logs'; Error=[IO.IOException]::new(); Kind='filesystem-io-error'}
    @{Step='verify-session-deadline'; Error=[TimeoutException]::new(); Kind='local-start-failure'}
    @{Step='approved-issue-hook'; Error=$wrapped; Kind='opaque-hook-threw'}
)) {
    $attempt = @{substep=$sample.Step}
    Set-LiveLaunchFailureKind $attempt $sample.Error
    if ($attempt.kind -cne $sample.Kind -or
        ($sample.Kind -ceq 'native-os-error' -and $attempt.osErrorCode -ne 2) -or
        ($sample.Kind -cne 'native-os-error' -and $attempt.ContainsKey('osErrorCode'))) {
        throw "Incorrect public failure category for $($sample.Step)"
    }
}
