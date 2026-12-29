param($copy, $list)
Set-Content -LiteralPath "$copy/addons/rust/movement/shared/src/stray.rs" -Value '// stray'
Assert-Findings (Get-Findings $copy $list) 'inventory: unexpected file addons/rust/movement/shared/src/stray.rs'
