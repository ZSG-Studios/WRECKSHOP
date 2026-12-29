param($copy)
New-Checkout $copy
Add-File "$copy/main/.data/tmp/tree/.cargo/config"
Assert-Findings (Get-RefusedConfigs $copy) 'main/.data/tmp/tree/.cargo/config'
