param($copy)
foreach ($folder in $targetExamples.Install, 'tools/rust/1.0.0-x86_64-pc-windows-gnullvm', 'tools/bin', 'cache/downloads') {
    [void][IO.Directory]::CreateDirectory("$copy/$folder")
}
foreach ($file in $targetExamples.Tool, $targetExamples.CompilerArchive, $targetExamples.Archive) { [IO.File]::WriteAllText("$copy/$file", '') }
Assert-Findings (Get-InstallFindings $copy $targetExamples.Variable, 'CC_x86_64_pc_windows_gnullvm') $targetExamples.InstallFindings
