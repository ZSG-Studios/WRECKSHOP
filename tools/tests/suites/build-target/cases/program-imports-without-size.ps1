param($copy)
# The table and the delayed one, each with an address and size 0.
foreach ($at in 0xd4, 0x134) {
    New-Program "$copy/a.exe" 0x8160 ($runtime + $targetExamples.CompilerRuntime) 'msvcrt.dll'
    Edit-Bytes "$copy/a.exe" $at ([byte[]]::new(4))
    Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
        "program: a.exe imports $($targetExamples.CompilerRuntime)", 'program: a.exe imports msvcrt.dll')
}
