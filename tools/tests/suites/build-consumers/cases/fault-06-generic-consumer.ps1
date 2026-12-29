param($copy, $list)
Set-Content -LiteralPath "$copy/tools/scan.ps1" -Value 'Get-ChildItem addons/*/*/addon.toml | ForEach-Object { check-addon $_ }'
Assert-Findings (Get-Findings $copy $list) 'consumers: unlisted consumer tools/scan.ps1'
