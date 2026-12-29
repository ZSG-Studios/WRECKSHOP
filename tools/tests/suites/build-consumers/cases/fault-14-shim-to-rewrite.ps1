param($copy, $list)
$row = Get-Row $list.Adapters 'sdk/runtimes/luau/adapter.cpp'
$row.Decision = 'rewrite'
$row.Owner = 'Tooling & Builds'
$row.ClosedBy = 'adapter-bytes'
$row.Replacement = 'tools/addons/dotnet/pack'
$row.State = 'pending'
Assert-Findings (Get-Findings $copy $list) 'consumers: adapter decision, owner or state changed: sdk/runtimes/luau/adapter.cpp'
