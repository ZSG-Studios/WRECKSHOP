#Requires -Version 7.2
$ErrorActionPreference = 'Stop'
# Execute every case. The legacy performance aggregate has a frozen ordered output.
$additional = @(
    'PASS fixed work during solo pause'
    'PASS send before fixed completion'
    'PASS extra solve after last fixed visit'
    'PASS unarmed update with cached samples'
    'PASS underfilled shared debt update'
    'PASS confirmation from future frame'
    'PASS wrong extraction screen'
    'PASS confirmation after paused Host commit'
    'PASS displacement without a fixed visit'
    'PASS resume after receive completed'
)
$proof = & "$PSScriptRoot/../suites/rendering-physics/run.ps1"
$rows = @($proof.Cases.Label)
foreach ($label in $additional) {
    if (@($rows | Where-Object { $_ -ceq $label }).Count -ne 1) { throw "Missing rendering-physics result [$label]" }
}
$rows | Where-Object { $_ -cnotin $additional }
