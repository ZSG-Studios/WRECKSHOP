param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
function Get-LiveManagedTrialNativeObservation { throw 'An inert test must never invoke the managed provider.' }
Assert-ClosureRefusal 'missing-bound-companion' '*Get-LiveManagedTrialHostReceipt*' {
    Assert-LiveTrialLauncherCompanions
}
