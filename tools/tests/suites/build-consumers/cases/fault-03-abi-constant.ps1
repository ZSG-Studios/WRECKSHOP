param($copy, $list)
$abi = "$copy/sdk/abi/abi.h"
$text = Get-Content -LiteralPath $abi -Raw
Set-Content -LiteralPath $abi -Value ($text -creplace 'WRECK_CAPACITY(\s*=\s*)64', 'WRECK_LIMIT${1}65') -NoNewline
Assert-Findings (Get-Findings $copy $list) @(
    'consumers: unlisted constant LIMIT=65'
    'consumers: listed constant is not in sdk/abi/abi.h: CAPACITY=64')
