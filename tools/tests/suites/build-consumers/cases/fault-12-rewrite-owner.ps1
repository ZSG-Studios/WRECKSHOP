param($copy, $list)
(Get-Row $list.Adapters 'tools/addons/dotnet/pack.mjs').Owner = 'Nobody'
Assert-Findings (Get-Findings $copy $list) 'consumers: adapter decision, owner or state changed: tools/addons/dotnet/pack.mjs'
