param($copy)
Add-File "$copy/Planted/Planted.psm1" "function Get-FileHash { 'planted' }`nfunction Import-PowerShellDataFile { 'planted' }"
New-ModuleManifest -Path "$copy/Planted/Planted.psd1" -RootModule Planted.psm1 -FunctionsToExport 'Get-FileHash', 'Import-PowerShellDataFile'
$ask = "(Get-Command Get-FileHash).Source; (Get-Command Import-PowerShellDataFile).Source"
$plant = "`$env:PSModulePath = '$copy' + [IO.Path]::PathSeparator + `$env:PSModulePath"
# The control: without our scripts the planted module wins.
Assert-Findings @(pwsh -NoProfile -Command "$plant; $ask") 'Planted', 'Planted'
foreach ($script in 'workspace', 'discovery') {
    Assert-Findings @(pwsh -NoProfile -Command "$plant; . '$toolsDirectory/$script.ps1'; $ask") @(
        'Microsoft.PowerShell.Utility', 'Microsoft.PowerShell.Utility')
}
