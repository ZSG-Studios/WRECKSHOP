param($copy)
# The import table, the delayed one, then a library name, each at an address past the end.
foreach ($at in 0xd0, 0x130, 0x20c) {
    New-Program "$copy/b.dll" 0x8160 'KERNEL32.dll' 'user32.dll'
    $image = [IO.File]::ReadAllBytes("$copy/b.dll")
    [BitConverter]::GetBytes(0x9000).CopyTo($image, $at)
    [IO.File]::WriteAllBytes("$copy/b.dll", $image)
    New-Program "$copy/a.exe" 0x8160 ($runtime + 'b.dll')
    Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: b.dll is damaged or no Windows program', 'program: b.dll is none of our libraries'
    Assert-Findings (Get-ProgramFindings "$copy/b.dll") 'program: b.dll is damaged or no Windows program'
}
