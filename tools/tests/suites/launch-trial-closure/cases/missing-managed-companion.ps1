param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
Assert-ClosureRefusal 'missing-managed-companion' '*Get-LiveManagedTrialNativeObservation*' {
    Assert-LiveTrialLauncherCompanions
}
