param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../descriptors.ps1"
$leg = 'impaired'
$f = New-Case $leg
$f.Launcher.trialHandoff.Baselines.Remove('B')
Publish-Documents $f
Refusal "$leg absent original B baseline" 'lacks the B baseline projection' {Read-Case $f}
