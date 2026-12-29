#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-Launcher $copy
    Add-Content -LiteralPath "$copy/tools/addons/direct.ps1" -Value @'

function Build-DirectGuest([string] $Id, [string] $OutputPath) { Set-Content -LiteralPath $OutputPath -Value 'guest' }
'@
    # The real matrix and limit, with a program that never finishes in place of the worker.
    $builder = "$copy/tools/addons/build.ps1"
    $slow = 'Invoke-Bounded $workerSeconds (Get-Process -Id $PID).Path @(''-NoProfile'', ''-c'', ''Start-Sleep 120'')'
    Edit-File $builder '$workerSeconds = 600' '$workerSeconds = 3'
    Edit-File $builder 'Invoke-Bounded $workerSeconds $worker $fixtureArgs' $slow
    $run = Invoke-Launcher $copy 'addons/rust/movement' 'check-addon', 'movement-rust'
    if (!$run.Exit -or $run.Receipt.result -cne 'fail' -or !$run.Receipt.exitCode -or
        $run.Receipt.counts.started -ne 1 -or $run.Receipt.counts.passed -ne 0 -or
        !"$($run.Receipt.error)".Contains('did not finish within 3 seconds and was stopped')) {
        throw "no timeout failure: exit $($run.Exit), $($run.Receipt.result), $($run.Receipt.error)"
    }

    $partial = 'Invoke-Bounded $workerSeconds (Get-Process -Id $PID).Path @(''-NoProfile'', ''-c'', ''Write-Output "CASES V1"'')'
    Edit-File $builder $slow $partial
    $run = Invoke-Launcher $copy 'addons/rust/movement' 'check-addon', 'movement-rust'
    $log = "$copy/.data/logs/addons/rust/movement/$($run.Receipt.run)/test.log"
    if (!$run.Exit -or $run.Receipt.result -cne 'fail' -or $run.Receipt.counts.started -ne 1 -or
        $run.Receipt.counts.passed -ne 0 -or $run.Receipt.error -cnotlike '*missing case movement-rust: V2*' -or
        $run.Receipt.testLogSha256 -cne (Get-FileHash -LiteralPath $log).Hash) {
        throw "incomplete worker report was credited or changed: $(Format-Run $run)"
    }
    Edit-File $builder $partial 'Invoke-Bounded $workerSeconds "$PSScriptRoot/missing-worker.exe" $fixtureArgs'
    $run = Invoke-Launcher $copy 'addons/rust/movement' 'check-addon', 'movement-rust'
    if (!$run.Exit -or $run.Receipt.result -cne 'fail' -or $run.Receipt.counts.fixtures -ne 1 -or
        $run.Receipt.counts.started -ne 0 -or $run.Receipt.counts.passed -ne 0) {
        throw "launch failure counted as execution: $(Format-Run $run)"
    }
}
