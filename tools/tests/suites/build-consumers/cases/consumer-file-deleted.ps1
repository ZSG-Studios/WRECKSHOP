param($copy, $list)
Remove-Item -LiteralPath "$copy/tools/website/build.ps1"
Assert-Findings (Get-Findings $copy $list) 'consumers: listed path is gone: tools/website/build.ps1'
