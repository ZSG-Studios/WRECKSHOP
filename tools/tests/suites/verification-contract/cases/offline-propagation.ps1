#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../batch-fixture.ps1"

# These are synthetic plans. No native launcher or evidence reader is called.
foreach ($selector in 'native-world', 'native-world/g1-runtime-graph',
        'launch-trial-rust', 'launch-trial-rust/client-exact-modes-and-window', 'native-abi') {
    $name, $id = $selector.Split('/')
    $plan = [pscustomobject]@{ Name = $name; CaseId = [string]$id }
    $source = @{}
    $actual = Get-VerificationArguments $plan $source
    if ($actual.Offline -isnot [bool] -or !$actual.Offline -or $source.ContainsKey('Offline')) {
        throw "Expected offline execution and unchanged caller inputs for $selector."
    }
    $explicit = Get-VerificationArguments $plan @{ Offline = $true }
    if ($explicit.Offline -isnot [bool] -or !$explicit.Offline) { throw "Lost explicit offline mode for $selector." }
    foreach ($invalid in $false, 'true', 1) {
        Assert-ContractRefusal {
            Get-VerificationArguments $plan @{ Offline = $invalid }
        } -Reasons 'Offline must be true'
    }
}
$replay = [pscustomobject]@{ Name = 'native-abi'; CaseId = 'guest-inventory' }
$source = @{ RunId = 'evidence' }
$actual = Get-VerificationArguments $replay $source
if ($actual.ContainsKey('Offline') -or $actual.RunId -cne 'evidence' -or [object]::ReferenceEquals($source, $actual)) {
    throw 'Focused ABI replay must receive only its own copied evidence arguments.'
}
