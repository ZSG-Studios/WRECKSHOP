#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    Assert-Findings (Compare-Cases 'a', 'b' 'a') 'results: missing case b'
}
