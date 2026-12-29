#Requires -Version 7.2
# Definitions only. Every case builds a fresh fixture in its own script scope.
. "$PSScriptRoot/cases.ps1"

function Assert-ContactWitnessRefusal($Name, $Reason, [scriptblock]$Edit) {
    $w = New-Witness
    & $Edit $w
    $actual = try { $null = Compare-QA46PhysicalTrial @w; 'accepted' } catch { $_.Exception.Message }
    if ($actual -cne $Reason) { throw "Unexpected verdict for $Name : $actual" }
    "PASS $Name"
}
