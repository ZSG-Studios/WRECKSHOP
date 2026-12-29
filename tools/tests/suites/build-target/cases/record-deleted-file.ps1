param($copy)
New-Tool $copy
Remove-Item -LiteralPath "$copy/lib/libc/advapi32.def"
Assert-Findings (Compare-ToolRecord $copy 'pins') "missing file $copy/lib/libc/advapi32.def"
