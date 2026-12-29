param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../../launch-startup/process-tree.ps1"
$tree = [pscustomobject]@{ Disposals = 0; Fault = $true; DisposeFault = $false }
Add-Member -InputObject $tree -MemberType ScriptMethod -Name Stop -Value {
    if ($this.Fault) { throw 'Synthetic job stop failure' }
}
Add-Member -InputObject $tree -MemberType ScriptMethod -Name Dispose -Value {
    $this.Disposals++
    if ($this.DisposeFault) { throw 'Synthetic job disposal failure' }
}
try {
    Invoke-StartupTreeObservation $tree { throw 'Synthetic timeout' }
    throw 'Timeout accepted.'
} catch {
    if ($_.Exception.Message -cne 'Synthetic timeout; startup job stop failed' -or $tree.Disposals -ne 1) { throw }
}
try {
    Invoke-StartupTreeObservation $tree { @{ExitCode=7} }
    throw 'Failed job stop accepted.'
} catch {
    if ($_.Exception.Message -cne 'startup exit 7; startup job stop failed' -or $tree.Disposals -ne 2) { throw }
}
$tree.Fault = $false
$outcome = Invoke-StartupTreeObservation $tree { @{ExitCode=0} }
if ($outcome.ExitCode -ne 0 -or $tree.Disposals -ne 3) { throw 'Clean startup teardown changed the result.' }
$tree.DisposeFault = $true
try {
    Invoke-StartupTreeObservation $tree { throw 'Synthetic timeout' }
    throw 'Disposal failure accepted.'
} catch {
    if ($_.Exception.Message -cne 'Synthetic timeout; startup job disposal failed' -or $tree.Disposals -ne 4) { throw }
}
try {
    Invoke-StartupTreeObservation $tree { throw [OperationCanceledException]::new() }
    throw 'Cancellation accepted.'
} catch [OperationCanceledException] {
    if ($tree.Disposals -ne 5) { throw 'Cancellation skipped cleanup.' }
}
