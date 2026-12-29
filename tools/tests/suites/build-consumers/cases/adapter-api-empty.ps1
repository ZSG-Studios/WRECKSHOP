param($copy, $list)
(Get-Row $list.Adapters 'sdk/runtimes/luau/adapter.cpp').Serves = ''
Assert-Findings (Get-Findings $copy $list) 'consumers: shim names nothing it serves: sdk/runtimes/luau/adapter.cpp'
