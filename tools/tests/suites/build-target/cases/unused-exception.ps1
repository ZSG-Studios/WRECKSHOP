param($copy)
Edit-Tooling $copy 'tools/windows/zig.rs' "--target=$($targetExamples.Triple)" '--target=x86_64-pc-windows-gnullvm'
Assert-Findings (Get-SourceFindings $copy $subset) $targetExamples.MissingKeptLine
