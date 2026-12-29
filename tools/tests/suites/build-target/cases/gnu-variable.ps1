param($copy)
Edit-Tooling $copy 'tools/workspace.ps1' ' CC_x86_64_pc_windows_gnullvm' " $($targetExamples.Variable)"
Assert-Findings @(Get-SourceFindings $copy $subset | ForEach-Object { $_ -replace ':\d+ .*', '' }) 'source: tools/workspace.ps1'
