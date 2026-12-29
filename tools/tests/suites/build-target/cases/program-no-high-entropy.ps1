param($copy)
New-Program "$copy/a.exe" 0x8140 $runtime
Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe has header flags 0x8140'
