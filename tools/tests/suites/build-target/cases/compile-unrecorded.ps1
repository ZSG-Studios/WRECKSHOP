param($copy)
# A GNU toolchain copied under the pinned name looks like this. Reading the graph starts Cargo too.
$installed = New-Toolchain $copy
Remove-Item -LiteralPath "$installed/.record"
$no = "${refused}no file record in $([IO.Path]::GetFullPath($installed))"
$answers = Get-CargoAnswers $copy ($compiling + 'metadata', 'tree') | ForEach-Object { $_.Replace('/', '\') }
Assert-Findings $answers (@($no) * 7)
