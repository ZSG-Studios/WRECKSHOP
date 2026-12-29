param($copy)
. Use-Sources $copy
New-Program "$copy/a.exe" 0x8160 ($runtime + $libraries)
foreach ($name in $libraries) {
    New-Library $copy $name 0x8160 $runtime
    # Inside the section, after the names. Headers and sizes stay.
    Edit-Bytes "$copy/$name" 0xf00 (1, 2, 3, 4)
}
Assert-Findings (Get-ProgramFindings "$copy/a.exe") ($libraries | ForEach-Object { "program: $_ differs from its source" })
