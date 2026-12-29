param($copy, $list)
Set-Content -LiteralPath "$copy/addons/collect.ps1" -Value '# reads movement-rust'
Assert-Findings (Get-Findings $copy $list) 'consumers: unlisted consumer addons/collect.ps1'
