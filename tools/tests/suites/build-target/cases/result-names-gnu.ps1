param($copy)
# A finished result is history. 'plan-names-gnu' has the same line one folder higher.
Edit-Tooling $copy '.cargo/config.toml' 'windows-gnullvm' 'windows-gnullvm'
$line = $targetExamples.ResultRow
Add-File "$copy/markdowns/plan/results/N0.md" $line
Assert-Findings (Get-SourceFindings $copy ($subset + 'markdowns/plan/results/N0.md')) @()
