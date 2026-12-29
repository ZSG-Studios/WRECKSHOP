param($copy)
New-Checkout $copy
foreach ($name in 'config', 'config.toml') { Add-File "$copy/home/$name" }
Assert-Findings (Get-RefusedConfigs $copy) 'home/config', 'home/config.toml'
