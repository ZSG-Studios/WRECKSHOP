#Requires -Version 7.2
param([Parameter(Mandatory)][hashtable]$Inputs)

. "$PSScriptRoot/../fixture.ps1"
$bad=$legs.zero.Clone()
$m=Read-EV47PinnedDocument $bad.Launch.Path $bad.Launch.Sha256 'synthetic'
$m.Launcher.Remove('TerminalComplete')
$bad.Launch=Save-SH29Json 'missing-terminal' $m
Expect-SH29Failure 'missing reviewed launcher TerminalComplete' { New-SH29Leg zero $bad }
[pscustomobject]@{ Checked='zero-reject-missing-terminal-status' }
