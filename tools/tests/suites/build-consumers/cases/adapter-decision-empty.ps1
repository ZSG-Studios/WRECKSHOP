param($copy, $list)
(Get-Row $list.Adapters 'sdk/runtimes/luau/adapter.cpp').Decision = ''
Assert-Findings (Get-Findings $copy $list) @(
    'consumers: adapter decision, owner or state changed: sdk/runtimes/luau/adapter.cpp'
    'consumers: no decision for sdk/runtimes/luau/adapter.cpp')
