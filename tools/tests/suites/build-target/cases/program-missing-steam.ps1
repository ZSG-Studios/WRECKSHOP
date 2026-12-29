param($copy)
New-Program "$copy/a.exe" 0x8160 ($runtime + 'steam_api64.dll')
Assert-Findings (Get-ProgramFindings "$copy/a.exe") 'program: a.exe lacks steam_api64.dll beside it'
