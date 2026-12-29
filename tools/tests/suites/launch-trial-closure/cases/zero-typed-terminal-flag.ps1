param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../descriptors.ps1"
$leg = 'zero'
$f = New-Case $leg
$f.Launcher.trialHandoff.TerminalComplete='true'
Publish-Documents $f
Refusal "$leg typed terminal flag" 'lacks true TerminalComplete' {Read-Case $f}
