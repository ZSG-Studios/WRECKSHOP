param($copy, $list)
$row = $list.Heavy | Where-Object Id -ceq 'exports-built'
$row.State = 'passed'
$row.Result = New-Result $copy 'exports-built' $list
# Recording the result edits the list, which must not stale it.
Add-Content -LiteralPath "$copy/tools/tests/consumers.psd1" -Value '# recorded'
Assert-Findings (Get-Findings $copy $list) @()
$reference = $list.Reference['dotnet.wasm']
$list.Reference['dotnet.wasm'] = 'changed'
Assert-Findings (Get-Findings $copy $list) 'consumers: exports-built names a result for other expected values'
$list.Reference['dotnet.wasm'] = $reference
Add-Content -LiteralPath "$copy/game/main.rs" -Value '// changed'
Assert-Findings (Get-Findings $copy $list) `
    'consumers: exports-built names a result that is stale: game/main.rs'
$row.Result = New-Result $copy 'startup-catalog' $list
Assert-Findings (Get-Findings $copy $list) 'consumers: exports-built names a result that did not pass exports-built'
