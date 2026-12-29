#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)
. "$PSScriptRoot/../common.ps1"

$inventory = Get-Inventory
# Fixture links into the SDK.
foreach ($package in $inventory.Packages | Where-Object State -eq 'current') {
    $source = "$($package.Path)/$($package.Shared)"
    switch ($package.Language) {
        { $_ -in 'c', 'cpp' } {
            Assert-Content "$source/bridge.$_" '(?m)^\s*#include\s+"(?:\.\./){5}sdk/abi/abi\.h"'
        }
        'csharp' {
            $project = @($package.Sources -like '*.csproj' -notlike '*/*')[0]
            Assert-Content "$source/$project" '<ManagedSdkDirectory>(?:\.\./){5}sdk/languages/csharp</ManagedSdkDirectory>'
        }
    }
}
