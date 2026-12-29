param($copy)
New-Checkout $copy
Add-Content -LiteralPath "$copy/main/.cargo/config.toml" -Value '[env]'
Assert-Findings (Get-RefusedConfigs $copy) 'main/.cargo/config.toml'
# Neither staging the edit nor telling git to ignore it may hide it.
Invoke-Git "$copy/main" add -A
Assert-Findings (Get-RefusedConfigs $copy) 'main/.cargo/config.toml'
Invoke-Git "$copy/main" reset -q
Invoke-Git "$copy/main" update-index --assume-unchanged .cargo/config.toml
Assert-Findings (Get-RefusedConfigs $copy) 'main/.cargo/config.toml'
