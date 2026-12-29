#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    Assert-TestRun $copy 'test tests::accepts_an_empty_wasm_module ... ok' 'test tests::accepts_an_empty_wasm_module - should panic ... ok' ''
}
