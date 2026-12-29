param($copy)
New-Checkout $copy
Assert-Findings (Get-RefusedConfigs $copy) @()
