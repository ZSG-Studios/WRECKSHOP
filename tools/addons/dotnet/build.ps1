# Build Mono as a WASI reactor, then pack the addon's managed assemblies separately.
# Only framework metadata is inspected by the build host.
function Build-ManagedRuntime([string] $OutputPath) {
    $stage = (Get-Location).Path
    $runtime = "$($paths.monowasi)/runtimes/wasi-wasm"
    $native = "$runtime/native"
    $src = "$sdkRoot/runtimes/dotnet"
    $cc = "$($paths.wasi)/bin/clang.exe"
    $node = "$($paths.node)/node.exe"

    [string[]]$files = (Get-ChildItem -LiteralPath "$runtime/lib/net11.0" -Filter '*.dll' -File).FullName
    [Array]::Sort($files, [StringComparer]::Ordinal)
    $files += "$native/System.Private.CoreLib.dll"
    if ($files.Count -ne 181) { throw 'Unexpected .NET 11.0.1 framework' }
    $rows = [Collections.Generic.List[string]]::new()
    $offset = 0
    $catalog = foreach ($path in $files) {
        $file = Get-Item -LiteralPath $path
        $core = $file.Name -ceq 'System.Private.CoreLib.dll'
        $id = [Reflection.AssemblyName]::GetAssemblyName($file.FullName)
        $token = [Convert]::ToHexString($id.GetPublicKeyToken()).ToLowerInvariant()
        if ($token.Length -ne 16 -or $id.CultureName -or "$($id.Name).dll" -cne $file.Name) { throw $path }
        $version = $id.Version.ToString().Split('.')
        $start = if ($core) { 0 } else { $offset }
        $rows.Add(('    {{{0}, {1}, {{{2}}}, "{3}", "{4}"}},' -f $start,$file.Length,($version -join ','),$token,$file.Name))
        [ordered]@{ name = $file.Name; size = $file.Length; offset = $start }
        if (!$core) { $offset += $file.Length }
    }
    if ($offset -ne 17777928 -or $file.Length -ne 5372712) { throw 'Framework image sizes changed' }
    $catalog | ConvertTo-Json | Set-Content catalog.json -Encoding utf8
    @('static const Framework framework[] = {'; $rows.ToArray(); '};') | Set-Content framework.h -Encoding ascii
    Copy-Item -LiteralPath "$native/System.Private.CoreLib.dll","$src/noncrypto.h" -Destination $stage -Force

    # Generate interpreter bindings from the pinned runtime, with no project restore.
    $argsMSBuild = @(
        'msbuild', "$PSScriptRoot/bindings.proj", '/t:Generate', '/nologo', '/nr:false', '/m:1',
        "/p:SdkPack=$($paths.monosdk)", "/p:Runtime=$runtime", "/p:Out=$stage",
        '-noAutoResponse', '-p:ImportDirectoryBuildProps=false', '-p:ImportDirectoryBuildTargets=false',
        '-p:ImportDirectoryPackagesProps=false', "-p:MSBuildUserExtensionsPath=$stage/no-user-extensions"
    )
    Assert-NoOutsideSdk $stage, $PSScriptRoot
    Invoke-Compiler "$($paths.dotnet)/dotnet.exe" @argsMSBuild
    & "$PSScriptRoot/bindings.ps1" "$stage/pinvoke-table.h" "$stage/pinvoke-tables-default.h"
    $bytes = [IO.File]::ReadAllBytes("$stage/runtimeconfig.bin")
    "static const unsigned char runtime_options[] = { $($bytes -join ',') };" | Add-Content framework.h -Encoding ascii

    $target = '--target=wasm32-wasip1'
    $flags = @(
        $target, '-Oz', '-msimd128', '-DINVARIANT_GLOBALIZATION', '-DINVARIANT_TIMEZONE',
        '-DWASM_LIBRARY_MODE', '-DTARGET_WASI', '-I.', "-I$native/include/wasm",
        "-I$native/include/mono-2.0", "-I$native/include"
    )
    $objects = foreach ($unit in 'reactor.c','network-deny.c','driver.c','runtime.c','pinvoke.c','stubs.c','synthetic-pthread.c') {
        $source = if ($unit -in 'reactor.c','network-deny.c') { "$src/$unit" } else { "$native/src/$unit" }
        [string[]]$extra = if ($unit -eq 'runtime.c') { '-DGEN_PINVOKE' } else { @() }
        Invoke-Compiler $cc @flags @extra -c $source -o "$unit.o"
        "$unit.o"
    }
    Invoke-Compiler $cc $target -c "$src/framework.s" -o framework.o
    $libs = 'monosgen-2.0','mono-ee-interp','mono-icall-table','mono-wasm-simd',
        'mono-component-marshal-ilgen-static','mono-component-debugger-stub-static',
        'mono-component-diagnostics_tracing-stub-static','mono-component-hot_reload-stub-static',
        'System.Native','System.Globalization.Native','System.IO.Compression.Native','z',
        'zstd','System.Native.TimeZoneData.Invariant' | ForEach-Object { "$native/lib$_.a" }
    $link = @(
        '-Wl,-z,stack-size=262144,--export=copy_passive,--gc-sections,--strip-all,--max-memory=67108864,--fatal-warnings',
        '-lwasi-emulated-process-clocks', '-lwasi-emulated-signal', '-lwasi-emulated-mman', '-lpthread'
    )
    Invoke-Compiler "$($paths.wasi)/bin/clang++.exe" $target '-mexec-model=reactor' @objects framework.o @libs @link -o linked.wasm
    Invoke-Compiler $node "$PSScriptRoot/pack.mjs" $OutputPath "$runtime/lib/net11.0"
    Invoke-Compiler $node "$PSScriptRoot/validate.mjs" $OutputPath
}

# A global.json in or above these folders chooses another .NET SDK, and no option turns it off.
function Assert-NoOutsideSdk([string[]] $Folders) {
    $found = @($Folders | ForEach-Object { Get-FilesAbove "$_/project" 'global.json' } | Select-Object -Unique)
    if ($found) { throw "The C# build would read $($found -join ', ')" }
}

function Build-ManagedPayload([string] $OutputPath, [string[]] $Assemblies) {
    $stage = (Get-Location).Path
    $projects = @(Get-ChildItem -LiteralPath "$packageRoot/shared/src" -Filter '*.csproj' -File)
    if ($projects.Count -ne 1) { throw "Expected one C# project in $packageRoot/shared/src, found $($projects.Count)" }
    $project = $projects[0].FullName
    # Stale assemblies from an earlier build must not enter the payload.
    if (Test-Path -LiteralPath "$stage/assemblies") { Remove-Item -LiteralPath "$stage/assemblies" -Recurse }
    '<configuration><packageSources><clear /></packageSources></configuration>' | Set-Content NuGet.Config
    $argsBuild = @(
        'build', $project, '--configuration', 'Release', '--artifacts-path', "$stage/artifacts",
        '--output', "$stage/assemblies", '--nologo', '--disable-build-servers', '-m:1',
        "-p:RestoreConfigFile=$stage/NuGet.Config", '-p:NuGetAudit=false', '-p:UseSharedCompilation=false',
        '-p:DebugType=None', '-p:DebugSymbols=false',
        '-noAutoResponse', '-p:ImportDirectoryBuildProps=false', '-p:ImportDirectoryBuildTargets=false',
        '-p:ImportDirectoryPackagesProps=false', "-p:MSBuildUserExtensionsPath=$stage/no-user-extensions"
    )
    Assert-NoOutsideSdk $stage, (Split-Path -Parent $project)
    Invoke-Compiler "$($paths.dotnet)/dotnet.exe" @argsBuild
    # The entry assembly is first. Dependencies follow in ordinal order.
    $entry = "$($projects[0].BaseName).dll"
    [string[]]$others = @(Get-ChildItem -LiteralPath "$stage/assemblies" -Filter '*.dll' -File |
        ForEach-Object Name | Where-Object { $_ -cne $entry })
    [Array]::Sort($others, [StringComparer]::Ordinal)
    $names = @($entry) + $others
    if (($names -join ',') -cne ($Assemblies -join ',')) { throw "Unexpected C# assemblies: $($names -join ', ')" }
    $writer = [IO.BinaryWriter]::new([IO.File]::Create($OutputPath))
    try {
        $writer.Write([Text.Encoding]::ASCII.GetBytes('EGPD'))
        $writer.Write([uint32]1)
        $writer.Write([uint32]$names.Count)
        $writer.Write([uint32]0)
        foreach ($name in $names) {
            $image = [IO.File]::ReadAllBytes("$stage/assemblies/$name")
            $writer.Write([uint32]$name.Length)
            $writer.Write([uint32]$image.Length)
            $writer.Write([Text.Encoding]::ASCII.GetBytes($name))
            $writer.Write([byte[]]::new((4 - $name.Length % 4) % 4))
            $writer.Write($image)
            $writer.Write([byte[]]::new((4 - $image.Length % 4) % 4))
        }
        $size = $writer.BaseStream.Position
        if ($size -gt 4MB) { throw 'C# payload exceeds the 4 MiB guest limit' }
        $writer.BaseStream.Position = 12
        $writer.Write([uint32]$size)
    } finally { $writer.Dispose() }
}
