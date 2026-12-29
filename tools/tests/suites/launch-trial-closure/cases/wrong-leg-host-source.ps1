param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../descriptors.ps1"
$zero=New-Case zero
$impaired=New-Case impaired
Refusal 'wrong-leg Host source' 'Original Host capture reference differs' {
    Read-LiveTrialLauncherDescriptor $zero.ReceiptFile $zero.LauncherFile $impaired.AuthorityFile $zero.Reviewed
}
