param($copy, $list)
Add-Content -LiteralPath "$copy/sdk/abi/abi.h" -Value 'int egp_buffer(void);'
Assert-Findings (Get-Findings $copy $list) 'consumers: retired name egp_buffer'
