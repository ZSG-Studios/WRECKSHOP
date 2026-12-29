#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-DiscoveryControl $PSCommandPath {
    param($copy)
    $keys = { foreach ($name in 'luau', 'dotnet') { Get-RuntimeKey $copy $name } }
    $before = @(& $keys)
    $header = "$copy/sdk/abi/abi.h"
    $original = [IO.File]::ReadAllBytes($header)
    Add-Content -LiteralPath $header -Value '// changed'
    $changed = @(& $keys)
    if ($changed[0] -ceq $before[0]) { throw 'A consumed header kept the cached build.' }
    if ($changed[1] -cne $before[1]) { throw 'The managed runtime does not consume abi.h.' }
    [IO.File]::WriteAllBytes($header, $original)
    if ((@(& $keys) -join ',') -cne ($before -join ',')) { throw 'Restoring the header did not restore the key.' }
}
