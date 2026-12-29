param($copy)
New-Checkout $copy
foreach ($folder in '.cargo', 'main/.data/.cargo') {
    foreach ($name in 'config', 'config.toml') { Add-File "$copy/$folder/$name" }
}
Add-File "$copy/main/.cargo/config"
Assert-Findings (Get-RefusedConfigs $copy) @('.cargo/config', '.cargo/config.toml', 'main/.cargo/config',
    'main/.data/.cargo/config', 'main/.data/.cargo/config.toml')
