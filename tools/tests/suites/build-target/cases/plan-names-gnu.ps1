param($copy)
Edit-Tooling $copy '.cargo/config.toml' 'windows-gnullvm' 'windows-gnullvm'
$line = $targetExamples.ResultRow
Add-File "$copy/markdowns/plan/N0.md" $line
Assert-Findings (Get-SourceFindings $copy ($subset + 'markdowns/plan/N0.md')) "source: markdowns/plan/N0.md:1 $line"
