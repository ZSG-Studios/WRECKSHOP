param($copy, $list)
Set-Content -LiteralPath "$copy/sdk/runtimes/luau/more.c" -Value '// more'
Assert-Findings (Get-Findings $copy $list) 'consumers: no adapter decision for sdk/runtimes/luau/more.c'
