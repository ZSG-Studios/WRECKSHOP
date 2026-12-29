param($copy)
New-Program "$copy/a.exe" 0x8160 ($runtime + $targetExamples.CompilerRuntime)
Assert-Findings (Get-ProgramFindings "$copy/a.exe") "program: a.exe imports $($targetExamples.CompilerRuntime)"
