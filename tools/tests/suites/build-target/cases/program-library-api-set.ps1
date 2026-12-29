param($copy)
New-Program "$copy/a.exe" 0x8160 ($runtime + 'api-ms-win-wreck-l1-1-0.dll')
New-Program "$copy/api-ms-win-wreck-l1-1-0.dll" 0x8160 $runtime
Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: api-ms-win-wreck-l1-1-0.dll is none of our libraries'
