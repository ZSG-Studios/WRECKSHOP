param($copy)
New-Program "$copy/a.exe" 0x8160 ($runtime + 'version.dll')
New-Program "$copy/version.dll" 0x8160 $runtime
Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: version.dll is none of our libraries'
