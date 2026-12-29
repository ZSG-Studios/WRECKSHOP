#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    New-AbiLauncher $copy
    Remove-Item -LiteralPath "$copy/tools/stub-guests/movement-c3.log"
    $receipt = Assert-AbiRun $copy 'results: missing case movement-c3'
    if (($receipt.guests | Where-Object addon -ceq 'movement-c3').result -cne 'not run') { throw 'The receipt hides the guest.' }
}
