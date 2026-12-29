param($copy)
New-Program "$copy/a.exe" 0x8160 $runtime 'user32.dll'
Assert-Findings (Get-ProgramFindings "$copy/a.exe") @()
