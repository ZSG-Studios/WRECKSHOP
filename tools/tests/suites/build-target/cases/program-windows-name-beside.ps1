param($copy)
New-Program "$copy/a.exe" 0x8160 ($runtime + 'version.dll')
Assert-Findings (Get-ProgramFindings "$copy/a.exe") @()
New-Program "$copy/version.dll" 0x8160 $targetExamples.CompilerRuntime, 'wreck-absent.dll'
Assert-Findings (Get-ProgramFindings "$copy/a.exe") @(
    "program: version.dll imports $($targetExamples.CompilerRuntime)", 'program: version.dll lacks wreck-absent.dll beside it',
    'program: version.dll is none of our libraries')
