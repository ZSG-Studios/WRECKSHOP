param($copy)
Edit-Tooling $copy '.cargo/config.toml' 'windows-gnullvm' $targetExamples.Suffix
Assert-Findings (Get-SourceFindings $copy $subset) $targetExamples.LinkerFinding
