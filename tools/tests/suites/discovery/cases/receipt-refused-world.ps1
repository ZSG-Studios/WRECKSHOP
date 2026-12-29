#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    Assert-RefusedReceipt $copy 'game/platform/world' 'world'
}
