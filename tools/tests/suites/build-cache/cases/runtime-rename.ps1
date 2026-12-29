#Requires -Version 7.2
param([hashtable] $Inputs, [string] $CaseRoot)

Invoke-CacheFixture $CaseRoot 'runtime' {
    param($copy)
    $vm = Get-RuntimeKey $copy 'luau'
    $managed = Get-RuntimeKey $copy 'dotnet'
    $source = "$copy/sdk/runtimes/luau/adapter.cpp"
    # Keep the file's sort position and bytes. Only its name contributes a change.
    $renamed = "$source.old"
    [IO.File]::Move($source, $renamed)
    try {
        if ((Get-RuntimeKey $copy 'luau') -ceq $vm -or (Get-RuntimeKey $copy 'dotnet') -cne $managed) {
            throw 'Renaming the Luau adapter must invalidate only the VM.'
        }
    } finally { [IO.File]::Move($renamed, $source) }
    if ((Get-RuntimeKey $copy 'luau') -cne $vm) { throw 'Restoring the adapter name did not restore the VM key.' }
}
