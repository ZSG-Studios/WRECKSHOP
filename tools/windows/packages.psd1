# Windows x64. Official releases and source archives, pinned by SHA-256 or SHA-512.
@{
    xmake = @{
        Directory = 'xmake/3.1.3'
        Probe = 'xmake/xmake.exe'
        Strip = 0
        Url = 'https://github.com/xmake-io/xmake/releases/download/v3.1.3/xmake-v3.1.3.win64.zip'
        Hash = '8f16f3753b4df38b2f5dc45c106d7ff853dbd8cffc406b6c70c7eda909e5eb3f'
    }
    zig = @{
        Directory = 'zig/0.17.1'
        Probe = 'zig.exe'
        Strip = 1
        Url = 'https://ziglang.org/download/0.17.1/zig-x86_64-windows-0.17.1.zip'
        Hash = 'b03f477a1943673e02aca0f570e8030dffd536ce1f45cbc4d3326ec31159562e'
    }
    odin = @{
        Directory = 'odin/dev-2026-12a'
        Probe = 'odin.exe'
        Strip = 1
        Url = 'https://github.com/odin-lang/Odin/releases/download/dev-2026-12a/odin-windows-amd64-dev-2026-12a-christmas.zip'
        Hash = 'd5553b2200d810cdaf8b0a5bb9926a9b69d5626e7d857640327395a8045400d3'
    }
    wasi = @{
        Directory = 'wasi/29.0'
        Probe = 'bin/clang.exe'
        Strip = 1
        Url = 'https://github.com/WebAssembly/wasi-sdk/releases/download/wasi-sdk-29/wasi-sdk-29.0-x86_64-windows.tar.gz'
        Hash = '6c19b820577486f00332ad8d04ac506da67b0892316b8d485371a58cbf216dee'
    }
    node = @{
        Directory = 'node/26.15.1'
        Probe = 'node.exe'
        Strip = 1
        Url = 'https://nodejs.org/dist/v26.15.1/node-v26.15.1-win-x64.zip'
        Hash = 'd2547f11d5f9b9d227c73ae32ce7c47ea9acfdf1fe77421268909c5e0c37de1e'
    }
    dotnet = @{
        Directory = 'dotnet/11.0.101'
        Probe = 'dotnet.exe'
        Strip = 0
        Url = 'https://builds.dotnet.microsoft.com/dotnet/Sdk/11.0.101/dotnet-sdk-11.0.101-win-x64.zip'
        Hash = '990af75124d50732a6a9455cef83ed6bdccb47e46a0aec558cddebcc7767efb7e2d84e1464dbf14f9343d00fbbee24ab43d3a82be0752e0736103a6be73d788f'
    }
    monowasi = @{
        Directory = 'mono/11.0.1/Microsoft.NETCore.App.Runtime.Mono.wasi-wasm'
        Probe = 'runtimes/wasi-wasm/native/System.Private.CoreLib.dll'
        Strip = 0
        Url = 'https://api.nuget.org/v3-flatcontainer/microsoft.netcore.app.runtime.mono.wasi-wasm/11.0.1/microsoft.netcore.app.runtime.mono.wasi-wasm.11.0.1.nupkg'
        Hash = 'd3e8cf12aa9392e056c644e33765b036486eb9d2e54d34cf88cbe3634048d629'
    }
    monosdk = @{
        Directory = 'mono/11.0.1/Microsoft.NET.Runtime.WebAssembly.Wasi.Sdk'
        Probe = 'tasks/net/WasmAppBuilder.dll'
        Strip = 0
        Url = 'https://api.nuget.org/v3-flatcontainer/microsoft.net.runtime.webassembly.wasi.sdk/11.0.1/microsoft.net.runtime.webassembly.wasi.sdk.11.0.1.nupkg'
        Hash = '094191dff69e77c5c8c2915af08bec9323cec772a10a3e25d7353d4089a9b600'
    }
    luauc = @{
        Directory = 'luau/0.751/bin'
        Probe = 'luau-compile.exe'
        Strip = 0
        Url = 'https://github.com/luau-lang/luau/releases/download/0.751/luau-windows.zip'
        Hash = '07381c4c45006cbf4e26082729163ad89a7dea41430430c5dbb1322ab99e1752'
    }
    quickjs = @{
        Directory = 'quickjs/2026-06-04'
        Probe = 'quickjs.c'
        Strip = 1
        Url = 'https://bellard.org/quickjs/quickjs-2026-06-04.tar.xz'
        Hash = 'b376e839b322978313d929fd20663b11ba58b75df5a46c126dd19ea2fa70ad2a'
    }
    monotargets = @{
        Directory = 'mono/11.0.1/Microsoft.NET.Runtime.MonoTargets.Sdk'
        Probe = 'tasks/net/MonoTargetsTasks.dll'
        Strip = 0
        Url = 'https://api.nuget.org/v3-flatcontainer/microsoft.net.runtime.monotargets.sdk/11.0.1/microsoft.net.runtime.monotargets.sdk.11.0.1.nupkg'
        Hash = '113917266516a97f8f580843438474925a26575c6c49013ae59ef3c9e6f0d5af'
    }
    asc = @{
        Directory = 'assemblyscript/0.28.21/node_modules/assemblyscript'
        Probe = 'bin/asc.js'
        Strip = 1
        Url = 'https://registry.npmjs.org/assemblyscript/-/assemblyscript-0.28.21.tgz'
        Hash = '76531f276674450fbf0e4414e2d475b98ba5929fac42426de888e3493c1dc6cf971a449f53c8e60a28443fbcf40a483759a77d5fd7263f6b920de07adaf9eb9f'
    }
    binaryen = @{
        Directory = 'assemblyscript/0.28.21/node_modules/binaryen'
        Probe = 'package.json'
        Strip = 1
        Url = 'https://registry.npmjs.org/binaryen/-/binaryen-131.0.0-nightly.20260721.tgz'
        Hash = '0004089217db61787814139bc01ae53bee4bfba469e8e38c3a387a01d4f433e18b34bcabc0a5a0b56f84ce68b3360c7d0960df4c93df0ed2a8662eb640449bb6'
    }
    long = @{
        Directory = 'assemblyscript/0.28.21/node_modules/long'
        Probe = 'package.json'
        Strip = 1
        Url = 'https://registry.npmjs.org/long/-/long-5.3.2.tgz'
        Hash = '98d0206751a6c8d843ec0baa9d31b7fd5436ea8efad3e65804f2a33efba03bcfa72db61f5fa4d5a493ec781be8a5b758faaa59fe52949e611cd4b799612dd000'
    }
    ts = @{
        Directory = 'typescript/7.1.2'
        Probe = 'lib/tsc.exe'
        Strip = 1
        Url = 'https://registry.npmjs.org/@typescript/typescript-win32-x64/-/typescript-win32-x64-7.1.2.tgz'
        Hash = '48d55d19a20eab526edc3c206c5a7a6603b798b8d1d8695abfc55991355c7e5df2ad55675395d72872c7cd236eb90ce1fde07bd80ffe7a4a9e277bebf287ef81'
    }
    c3 = @{
        Directory = 'c3/0.8.7'
        Probe = 'c3c.exe'
        Strip = 1
        Url = 'https://github.com/c3lang/c3c/releases/download/v0.8.7/c3-windows.zip'
        FileName = 'c3-0.8.7-windows.zip'
        Hash = 'e468785a513925577faa07b34856e3aea0cee7021820ab4f35b220c98722ec63'
    }
    luau = @{
        Directory = 'luau/0.751/source'
        Probe = 'VM/include/lua.h'
        Strip = 1
        Url = 'https://codeload.github.com/luau-lang/luau/tar.gz/658989e5a686c2983fc47bbf28c20a4733aef232'
        FileName = 'luau-658989e5a686c2983fc47bbf28c20a4733aef232.tar.gz'
        Hash = '0a57088d6fae0e1cad01fc7de6f8dfc0dafbeece10253c240549afeedfbea1f1'
    }
}
