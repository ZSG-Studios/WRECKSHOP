param($copy, $list)
Set-Content -LiteralPath "$copy/tools/addons/dotnet/pack.mjs" -Value ''
Assert-Findings (Get-Findings $copy $list) 'consumers: old adapter still beside its replacement: tools/addons/dotnet/pack.mjs'
