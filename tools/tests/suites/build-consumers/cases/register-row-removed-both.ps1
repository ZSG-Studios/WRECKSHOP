param($copy, $list)
Edit-File "$copy/$register" (Get-RegisterLine $copy) ''
$frozen = "$copy/tools/tests/register.psd1"
Set-Content -LiteralPath $frozen -Value (Get-Content -LiteralPath $frozen | Where-Object { !$_.Contains(";$source;") })
Assert-Findings (Get-Findings $copy $list) 'consumers: register Scene has 47 rows, expected 48'
