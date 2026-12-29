#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    Assert-RefusedReceipt $copy 'game/runtime/addon-worker/abi' 'abi'
}
