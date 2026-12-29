param($copy, $list)
# With the old file back, the relabelled decision is the only fault.
Set-Content -LiteralPath "$copy/tools/addons/dotnet/pack.mjs" -Value ''
$row = Get-Row $list.Adapters 'tools/addons/dotnet/pack.mjs'
$row.Decision = 'keep'
$row.Reason = 'Works.'
Assert-Findings (Get-Findings $copy $list) 'consumers: adapter decision, owner or state changed: tools/addons/dotnet/pack.mjs'
