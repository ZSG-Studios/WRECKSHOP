param($copy, $list)
(Get-Row $list.Adapters 'tools/addons/dotnet/pack.mjs').State = 'pending'
Assert-Findings (Get-Findings $copy $list) @(
    'consumers: adapter decision, owner or state changed: tools/addons/dotnet/pack.mjs'
    'consumers: adapter removed before its rewrite was recorded: tools/addons/dotnet/pack.mjs')
