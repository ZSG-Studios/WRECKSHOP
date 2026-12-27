# What tools/windows/target.ps1 rejects, and the reviewed names that stay.
@{
    # Case-insensitive, one match is enough.
    Rejected = 'windows[-_]gnu(?!llvm)|windows[-_]msvc|mingw|dlltool|\bgcc\b|lib(gcc|stdc\+\+|winpthread)'
    # Never read: upstream trees, lockfiles that name every platform, generated crate lists, this check,
    # and finished results, which name the toolchain they ran on. Only their text is exempt, never code.
    Unread = 'engine/*','markdowns/plan/results/*.md','Cargo.lock','website/package-lock.json','LICENSES/*','THIRD-PARTY-NOTICES.md','tools/windows/gnu-names.psd1','tools/tests/target.ps1'
    Packages = 'windows_x86_64_gnu','winapi-x86_64-pc-windows-gnu','windows_x86_64_msvc'
    Libraries = '^(libgcc|libstdc\+\+|libwinpthread|libunwind|libc\+\+|vcruntime|msvcp|msvcr|concrt)'
    Runtime = '^(api-ms-win-crt-|ucrtbase\.dll$)'
    # Each line must appear exactly once, trimmed, in its file.
    Kept = @(
        @{ Path = 'tools/windows/zig.rs'; Line = 'if arg == "--target=x86_64-pc-windows-gnu" {'
           Reason = 'The cc crate passes this Clang triple for the LLVM Rust target.' }
        @{ Path = 'tools/windows/zig.rs'; Line = 'zig.arg("--target=x86_64-windows-gnu");'
           Reason = 'Zig has no other name for the MinGW-w64 C runtime ABI that Rust''s LLVM target uses.' }
        @{ Path = 'tools/windows/toolchain.ps1'; Line = 'Invoke-Compiler "$($paths.zig)/zig.exe" cc --target=x86_64-windows-gnu ''-E'' ''-P'' -w -x c `'
           Reason = 'The same Zig triple, used to expand a library definition.' }
        @{ Path = 'tools/windows/toolchain.ps1'; Line = 'Invoke-Compiler "$($paths.zig)/zig.exe" dlltool -m i386:x86-64 -d $source -l $library'
           Reason = 'The name of the LLVM import-library command inside Zig.' }
        @{ Path = 'tools/windows/toolchain.ps1'; Line = '$definitions = "$($paths.zig)/lib/libc/mingw"'
           Reason = 'The folder inside the pinned Zig that holds the Windows library definitions.' }
        @{ Path = 'tools/windows/toolchain.ps1'; Line = 'if (Test-Path -LiteralPath $library) { throw "rust-mingw already carries lib$Name.a. Remove $Name from rust.psd1." }'
           Reason = 'Rust''s name for its Windows runtime component on every target.' }
        @{ Path = 'tools/windows/rust.psd1'; Line = '''rust-mingw'' = ''54a03aa8b821b0d0bc4bc826e7e66771483ebaf896fd26d826d67a3bcdfd6006'''
           Reason = 'Rust''s name for its Windows runtime component on every target.' }
        @{ Path = 'tools/windows/rust.psd1'; Line = '# Windows libraries that locked crates link by name and rust-mingw does not carry.'
           Reason = 'Rust''s name for its Windows runtime component on every target.' }
        @{ Path = 'tools/tests/expected.psd1'; Line = '''tools/windows/rust.psd1'' = ''cargo'', ''rustc'', ''rustfmt'', ''rust-std'', ''rust-mingw'', ''wasm-std'','
           Reason = 'Rust''s name for its Windows runtime component on every target.' }
        @{ Path = 'tools/windows/setup.ps1'; Line = '''rust-mingw'' = "$libraries/self-contained/libunwind.a"'
           Reason = 'Rust''s name for its Windows runtime component on every target.' }
        @{ Path = 'tools/windows/target.ps1'; Line = '$name = $item.Name -replace ''^rust-mingw-'''
           Reason = 'Rust''s name for its Windows runtime component on every target.' }
        @{ Path = 'tools/tests/expected.psd1'; Line = '''tools/windows/rust.psd1'' = ''cargo'', ''rustc'', ''rustfmt'', ''rust-std'', ''rust-mingw'', ''wasm-std'''
           Reason = 'Rust''s name for its Windows runtime component on every target.' }
    )
}
