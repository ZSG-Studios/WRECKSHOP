param($copy)
# Only a record's text is history. Code beside it is checked as anywhere else.
Edit-Tooling $copy '.cargo/config.toml' 'windows-gnullvm' 'windows-gnullvm'
$code = 'build.ps1', 'pins.psd1', 'Cargo.toml', 'config.toml', 'main.rs' | ForEach-Object { "markdowns/plan/results/$_" }
foreach ($file in $code) { Add-File "$copy/$file" $targetExamples.Triple }
Assert-Findings (Get-SourceFindings $copy ($subset + $code)) @($code | ForEach-Object { "source: ${_}:1 $($targetExamples.Triple)" })
