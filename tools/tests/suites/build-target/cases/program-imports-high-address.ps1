param($copy)
foreach ($at in 0xd0, 0x130, 0x20c) {
    New-Program "$copy/a.exe" 0x8160 $runtime 'user32.dll'
    Edit-Bytes "$copy/a.exe" $at (0, 0, 0, 0x80)
    Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe is damaged or no Windows program'
}
