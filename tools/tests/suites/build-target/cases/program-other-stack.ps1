param($copy)
New-Program "$copy/a.exe" 0x8160 $runtime -Stack 0x100000
Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe reserves a 0x100000 byte stack'
