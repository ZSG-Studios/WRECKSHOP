# Direct guests have no WASI imports. Keep compiler intermediates in the current build directory.
function Build-DirectGuest([string] $Id, [string] $OutputPath) {
    $src = "$packageRoot/shared/src"
    switch ($Id) {
        { $_ -in 'c','cpp' } {
            $compiler = if ($Id -eq 'cpp') { 'clang++.exe' } else { 'clang.exe' }
            [string[]]$flags = if ($Id -eq 'cpp') { '-std=c++23','-fno-exceptions','-fno-rtti' } else { '-std=c17' }
            $argsCC = @(
                '--target=wasm32-wasip1', '-O3', '-ffreestanding', '-nostdlib',
                '-Wl,--no-entry,--strip-all,--export-memory,--export=egp_buffer,--export=egp_exchange',
                '-Wl,--global-base=1024,-z,stack-size=4096,--initial-memory=65536,--max-memory=65536'
            )
            Invoke-Compiler "$($paths.wasi)/bin/$compiler" @flags @argsCC "$src/bridge.$Id" -o $OutputPath
        }
        'rust' {
            $flags = @(
                '--target', 'wasm32-unknown-unknown', '--crate-type', 'cdylib', '--edition', '2021',
                '-C', 'opt-level=3', '-C', 'panic=abort', '-C', 'strip=symbols',
                '-C', 'link-arg=--no-entry', '-C', 'link-arg=--export-memory',
                '-C', 'link-arg=-z', '-C', 'link-arg=stack-size=4096',
                '-C', 'link-arg=--initial-memory=65536', '-C', 'link-arg=--max-memory=65536'
            )
            Assert-RecordedCompiler
            Invoke-Compiler "$rust/bin/rustc.exe" @flags "$src/bridge.rs" -o $OutputPath
        }
        'zig' {
            $flags = @(
                'build-exe', "$src/bridge.zig", '-target', 'wasm32-freestanding', '-O', 'ReleaseSmall',
                '-fno-entry', '-fstrip', '--export-memory', '--global-base=4096',
                '--export=egp_buffer', '--export=egp_exchange',
                '--stack', '4096', '--initial-memory=65536', '--max-memory=65536'
            )
            Invoke-Compiler "$($paths.zig)/zig.exe" @flags "-femit-bin=$OutputPath"
        }
        'odin' {
            Invoke-Compiler "$($paths.odin)/odin.exe" build $src '-target:freestanding_wasm32' -no-entry-point -no-crt -default-to-nil-allocator '-o:size' "-out:$OutputPath"
        }
        'c3' {
            $flags = @(
                '--target', 'wasm32', '--use-stdlib=no', '--link-libc=no', '--no-entry',
                '--linker=builtin', '-O2', '-z', '--export-memory', '-z', '--export=egp_buffer',
                '-z', '--export=egp_exchange', '-z', '--strip-all'
            )
            Invoke-Compiler "$($paths.c3)/c3c.exe" compile "$src/addon.c3" @flags -o $OutputPath
        }
        'assemblyscript' {
            Invoke-Compiler "$($paths.node)/node.exe" "$($paths.asc)/bin/asc.js" "$src/addon.ts" --outFile $OutputPath --runtime stub --optimize --noAssert --maximumMemory 1
        }
        default { throw "Unknown direct compiler $Id" }
    }
}
