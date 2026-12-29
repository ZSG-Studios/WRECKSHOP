param($copy)
$settings = Invoke-InWorkspace { [Environment]::GetEnvironmentVariables().Keys }
Assert-Findings (Get-InstallFindings $data $settings) @()
