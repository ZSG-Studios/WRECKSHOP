param($copy, $list)
Edit-File "$copy/sdk/runtimes/dotnet/reactor.c" '"Wreck.Managed"' '"Other.Managed"'
Edit-File "$copy/sdk/runtimes/dotnet/reactor.c" '"Wreck.Addon.dll"' '"Other.Addon.dll"'
Assert-Findings (Get-Findings $copy $list) @(
    'consumers: entry assembly check is gone from sdk/runtimes/dotnet/reactor.c'
    'consumers: managed namespace lookup is gone from sdk/runtimes/dotnet/reactor.c')
