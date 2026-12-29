param($copy)
New-Program "$copy/a.exe" 0x8160 ($runtime + 'MSVCR120.dll') 'VCRUNTIME140.dll'
Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
    'program: a.exe imports MSVCR120.dll', 'program: a.exe imports VCRUNTIME140.dll')
