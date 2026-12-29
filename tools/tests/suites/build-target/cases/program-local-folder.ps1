param($copy)
New-Program "$copy/a.exe" 0x8160 $runtime
New-Program "$copy/a.exe.local/version.dll" 0x8160 $runtime
Assert-Findings (Get-ProgramFindings "$copy/a.exe") "program: a.exe.local can replace a program's libraries"
