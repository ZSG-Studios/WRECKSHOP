# Direct guests have no WASI imports. Keep compiler intermediates in the current build directory.
# Each guest gets exactly one 64 KiB page, with 4 KiB of it for the stack.
function Build-DirectGuest([string] $Id, [string] $OutputPath) {
    $src = "$packageRoot/shared/src"
    switch ($Id) {
        { $_ -in 'c','cpp' } {
            $compiler = if ($Id -eq 'cpp') { 'clang++.exe' } else { 'clang.exe' }
            [string[]]$flags = if ($Id -eq 'cpp') { '-std=c++23','-fno-exceptions','-fno-rtti' } else { '-std=c17' }
            $argsCC = @(
                '--target=wasm32-wasip1', '-O3', '-ffreestanding', '-nostdlib',
                '-Wl,--no-entry,--strip-all,--export-memory,--export=wreck_buffer,--export=wreck_exchange',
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
                '--export=wreck_buffer', '--export=wreck_exchange',
                '--stack', '4096', '--initial-memory=65536', '--max-memory=65536'
            )
            Invoke-Compiler "$($paths.zig)/zig.exe" @flags "-femit-bin=$OutputPath"
        }
        'odin' {
            $flags = @(
                '-target:freestanding_wasm32', '-no-entry-point', '-no-crt', '-default-to-nil-allocator', '-o:size',
                '-extra-linker-flags:--initial-memory=65536 --max-memory=65536 -z stack-size=4096'
            )
            Invoke-Compiler "$($paths.odin)/odin.exe" build $src @flags "-out:$OutputPath"
        }
        'c3' {
            $flags = @(
                '--target', 'wasm32', '--use-stdlib=no', '--link-libc=no', '--no-entry',
                '--linker=builtin', '-O2', '-z', '--export-memory', '-z', '--export=wreck_buffer',
                '-z', '--export=wreck_exchange', '-z', '--strip-all',
                '-z', '--initial-memory=65536', '-z', '--max-memory=65536', '-z', '-zstack-size=4096'
            )
            Invoke-Compiler "$($paths.c3)/c3c.exe" compile "$src/addon.c3" @flags -o $OutputPath
        }
        'assemblyscript' {
            Invoke-Compiler "$($paths.node)/node.exe" "$($paths.asc)/bin/asc.js" "$src/addon.ts" --outFile $OutputPath --runtime stub --optimize --noAssert --maximumMemory 1
        }
        default { throw "Unknown direct compiler $Id" }
    }
}
