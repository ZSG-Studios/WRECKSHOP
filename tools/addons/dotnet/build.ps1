# Build Mono as a WASI reactor, then pack the addon's managed assemblies separately.
# Only framework metadata is inspected by the build host.

# Runs the Rust packer and checker in pack/. Paths in the arguments are absolute.
function Invoke-DotnetPack([string[]] $Arguments) {
    $argsCargo = @('run', '--locked', '--manifest-path', "$root/Cargo.toml", '--package', 'wreckshop-dotnet-pack')
    if ($Offline) { $argsCargo += '--offline' }
    $argsCargo += @('--') + $Arguments
    # Cargo reads .cargo/config.toml from the current folder, so run at the repository root.
    Push-Location -LiteralPath $root
    try { Invoke-Compiler "$rust/bin/cargo.exe" @argsCargo }
    finally { Pop-Location }
}

# Checks a new output and removes it if the check fails. The writer only creates new files, so
# with one build at a time this run owns it.
function Test-DotnetOutput([string] $OutputPath, [string[]] $Arguments) {
    try { Invoke-DotnetPack $Arguments }
    catch {
        $failure = $_
        # A failed removal must not replace the reason the check failed.
        try { [IO.File]::Delete($OutputPath) }
        catch { Write-Warning "Could not remove ${OutputPath}: $_" }
        throw $failure
    }
}

function Build-ManagedRuntime([string] $OutputPath) {
    $stage = (Get-Location).Path
    $runtime = "$($paths.monowasi)/runtimes/wasi-wasm"
    $native = "$runtime/native"
    $src = "$sdkRoot/runtimes/dotnet"
    $cc = "$($paths.wasi)/bin/clang.exe"

    [string[]]$files = (Get-ChildItem -LiteralPath "$runtime/lib/net11.0" -Filter '*.dll' -File).FullName
    [Array]::Sort($files, [StringComparer]::Ordinal)
    $files += "$native/System.Private.CoreLib.dll"
    if ($files.Count -ne 181) { throw 'Unexpected .NET 11.0.1 framework' }
    $rows = [Collections.Generic.List[string]]::new()
    $offset = 0
    $names = foreach ($path in $files) {
        $file = Get-Item -LiteralPath $path
        $core = $file.Name -ceq 'System.Private.CoreLib.dll'
        $id = [Reflection.AssemblyName]::GetAssemblyName($file.FullName)
        $token = [Convert]::ToHexString($id.GetPublicKeyToken()).ToLowerInvariant()
        if ($token.Length -ne 16 -or $id.CultureName -or "$($id.Name).dll" -cne $file.Name) { throw $path }
        $version = $id.Version.ToString().Split('.')
        $start = if ($core) { 0 } else { $offset }
        $rows.Add(('    {{{0}, {1}, {{{2}}}, "{3}", "{4}"}},' -f $start,$file.Length,($version -join ','),$token,$file.Name))
        $file.Name
        if (!$core) { $offset += $file.Length }
    }
    if ($offset -ne 17777928 -or $file.Length -ne 5372712) { throw 'Framework image sizes changed' }
    $names | Set-Content framework.txt -Encoding ascii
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
        '-DWASM_LIBRARY_MODE', '-DTARGET_WASI', '-I.', "-ffile-prefix-map=$native=mono", "-I$native/include/wasm",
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
    $framework = "$runtime/lib/net11.0"
    Invoke-DotnetPack 'image', "$stage/linked.wasm", "$stage/framework.txt", $framework, $OutputPath
    Test-DotnetOutput $OutputPath 'check-image', $OutputPath, $framework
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
        '-p:ImportDirectoryPackagesProps=false', "-p:MSBuildUserExtensionsPath=$stage/no-user-extensions",
        # The SDK would add the Git commit to every assembly, so each commit would change the payload.
        '-p:IncludeSourceRevisionInInformationalVersion=false'
    )
    Assert-NoOutsideSdk $stage, (Split-Path -Parent $project)
    Invoke-Compiler "$($paths.dotnet)/dotnet.exe" @argsBuild
    # The entry assembly is first. Dependencies follow in ordinal order.
    $entry = "$($projects[0].BaseName).dll"
    # An earlier failed run may have left this fixed name, and the writer only creates new files.
    [IO.File]::Delete($OutputPath)
    Invoke-DotnetPack (@('bundle', $OutputPath, "$stage/assemblies", $entry) + $Assemblies)
    Test-DotnetOutput $OutputPath (@('check-bundle', $OutputPath, "$stage/assemblies") + $Assemblies)
}
