param($copy)
New-Program "$copy/a.exe" 0x8160 'KERNEL32.dll', 'msvcrt.dll'
Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
    'program: a.exe imports msvcrt.dll', 'program: a.exe does not import the Universal C Runtime')
