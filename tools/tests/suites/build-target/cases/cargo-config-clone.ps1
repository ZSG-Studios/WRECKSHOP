param($copy)
New-Checkout $copy
Invoke-Git "$copy/main" clone -q "$copy/main" "$copy/main/.data/tmp/clone"
Assert-Findings (Get-RefusedConfigs $copy "$copy/main/.data/tmp/clone") 'main/.cargo/config.toml'
