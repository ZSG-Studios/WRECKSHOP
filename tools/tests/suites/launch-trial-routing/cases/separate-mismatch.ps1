param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
if ($zero.MismatchSchema -ne 4 -or $zero.MismatchClient -ceq $zero.Programs.client -or
    $zero.MismatchClient -cnotlike '*gameplay-trial*' -or
    $zero.MismatchClient -cin $zero.Programs.Values) { throw 'Mismatch role leaked into collection.' }
