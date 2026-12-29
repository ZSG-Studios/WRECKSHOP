param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../fixture.ps1"
. "$PSScriptRoot/../descriptors.ps1"
$zero=New-Case zero
$zero.Reviewed.Leg=@('zero')
Refusal 'array-wrapped leg' 'exactly one reviewed selected leg' {Read-Case $zero}
