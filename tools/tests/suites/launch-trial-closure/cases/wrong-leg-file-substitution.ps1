param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../descriptors.ps1"
$zero=New-Case zero
$impaired=New-Case impaired
Refusal 'wrong-leg file substitution' 'terminal receipt differs' {
    Read-LiveTrialLauncherDescriptor $zero.ReceiptFile $impaired.LauncherFile $zero.AuthorityFile $zero.Reviewed
}
