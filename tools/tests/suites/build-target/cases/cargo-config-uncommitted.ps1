param($copy)
New-Checkout $copy
Invoke-Git "$copy/main" rm -q --cached .cargo/config.toml
Invoke-Git "$copy/main" commit -q -m removed
Assert-Findings (Get-RefusedConfigs $copy) 'main/.cargo/config.toml'
