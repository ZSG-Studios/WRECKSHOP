param($copy)
. Use-Sources $copy
New-Program "$copy/a.exe" 0x8160 ($runtime + $libraries)
foreach ($name in $libraries) {
    New-Library $copy $name 0x8160 $runtime
    # Turn over the bit that marks a DLL.
    Edit-Bytes "$copy/$name" 0x57 (0x20)
}
Assert-Findings (Get-ProgramFindings "$copy/a.exe") ($libraries | ForEach-Object { "program: $_ differs from its source" })
