param($copy)
Edit-Tooling $copy 'tools/windows/rust.psd1' "windows-gnullvm'" "$($targetExamples.Suffix)'"
Assert-Findings (Get-SourceFindings $copy $subset) $targetExamples.PinFinding
