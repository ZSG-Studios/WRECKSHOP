param($copy, $list)
Edit-File "$copy/sdk/runtimes/dotnet/reactor.c" '"WRKD"' '"AAAA"'
Edit-File "$copy/tools/addons/dotnet/pack/src/bundle.rs" 'b"WRKD"' 'b"BBBB"'
Assert-Findings (Get-Findings $copy $list) @(
    'consumers: bundle tag check is gone from sdk/runtimes/dotnet/reactor.c'
    'consumers: bundle tag writer is gone from tools/addons/dotnet/pack/src/bundle.rs')
