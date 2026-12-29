param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../authority.ps1" -Leg 'impaired'
$closed = Resolve-LiveTrialLauncherClosure $context $required
if (!$closed.Finish.AuthorityClosed -or $closed.Finish.Leg -cne $leg -or
    $closed.Finish.LaneCommitSequence -ne 1 -or $closed.Finish.SourceSequence -ne 2 -or
    $closed.AuthoritySha256 -cne (Get-FileHash -LiteralPath $path).Hash) {
    throw "Unexpected $leg closed authority proof."
}
"PASS $leg-closed-finish"
