param($copy, $list)
Edit-File "$copy/sdk/runtimes/dotnet/reactor.c" 'resolve(bridge, "Ticks", 0, MONO_TYPE_I4);' `
    'resolve(bridge, "Ticks", 0, MONO_TYPE_I4); resolve(bridge, "Missing", 0, MONO_TYPE_I4);'
Assert-Findings (Get-Findings $copy $list) @(
    'consumers: unlisted Bridge method Missing 0 int')
