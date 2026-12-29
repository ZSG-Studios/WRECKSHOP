param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../descriptors.ps1"
$leg = 'impaired'
$f = New-Case $leg
$f.Launcher.trialHandoff.observedFinish.SourceSequence=3L
Publish-Documents $f
Refusal "$leg genuine Host contradicts fresh launcher pin" 'Selected finish differs in SourceSequence' {Read-Case $f}
