param($copy, $list)
foreach ($name in 'movement-javascript', 'movement-TypeScript', 'QuickJS') {
    Set-Content -LiteralPath "$copy/probe.ps1" -Value "`$x = '$name'"
    Assert-Findings (Test-Retired $copy @('probe.ps1')) 'consumers: retired consumer named in probe.ps1'
}
foreach ($crate in 'rquickjs', 'libquickjs-sys') {
    Set-Content -LiteralPath "$copy/probe.ps1" -Value "'$crate'"
    Assert-Findings (Test-Retired $copy @('probe.ps1')) 'consumers: retired consumer named in probe.ps1'
}
# TypeScript as AssemblyScript and the website use it.
Set-Content -LiteralPath "$copy/probe.ps1" -Value "'typescript', 'quickjson'"
Assert-Findings (Test-Retired $copy @('probe.ps1')) @()
