param($copy)
Assert-Findings (Get-GraphFindings (Get-Graph '--features', 'wreckshop/steam')) @()
