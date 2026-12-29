param($copy, $list)
Add-Content -LiteralPath "$copy/sdk/abi/abi.h" -Value 'int wreck_extra(void);'
Assert-Findings (Get-Findings $copy $list) 'consumers: unlisted export wreck_extra'
