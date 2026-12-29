param($copy)
New-Program "$copy/a.exe" 0x8160 ($runtime + 'wreck-unknown.dll') 'wreck-delayed.dll'
New-Program "$copy/helper.dll" 0x8160 'wreck-nested.dll'
New-Program "$copy/b.exe" 0x8160 ($runtime + 'helper.dll')
Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
    'program: a.exe lacks wreck-unknown.dll beside it', 'program: a.exe lacks wreck-delayed.dll beside it',
    'program: helper.dll is none of our libraries')
Assert-Findings (Get-ProgramFindings "$copy/b.exe") @(
    'program: helper.dll lacks wreck-nested.dll beside it', 'program: helper.dll is none of our libraries')
