# SHA-256 values from the corresponding static.rust-lang.org distribution manifest.
@{
    Date = '2026-12-24'
    Version = '1.101.0'
    Target = 'x86_64-pc-windows-gnullvm'
    Components = @{
        rustfmt = '4efb88daec973ebec1a693562c9ddac3248b41800f5f703500de1a49b7cbe8d1'
        'wasm-std' = '1ab16d107993f17138ce172dcb414fa9d382b05e937e6467847008dff3bf801a'
        cargo = '68b1137b0fb4af8e3f59e3b04c70a2a399cba65d22f3876b5b0af47c59e10c86'
        rustc = 'd559b91431082b8a85b37962b3d21c65cc61ae06408ada69f8d1bd9ca75efc7f'
        'rust-mingw' = '54a03aa8b821b0d0bc4bc826e7e66771483ebaf896fd26d826d67a3bcdfd6006'
        'rust-std' = 'eea693227714dc4f48a582105d2cd794deaebf37dd0ee6fea5fae737d669c33a'
    }
    # Rust's own libraries for the targets that only Wasmtime's full test suite builds for.
    # Plain setup leaves them out. `setup --engine-tests` installs them with everything else.
    EngineTests = @{
        'wasm32-wasip1' = @{ Size = 24772452; Hash = '1c3f2ed2d67298a7eb30cda94c782005558855d56c8ef64990301a656f4bce62' }
        'wasm32-wasip2' = @{ Size = 25608180; Hash = '770077f904cdcb0b10b07d5906c892547c220b540695f5a5563263e24de94c50' }
        'wasm32-wasip3' = @{ Size = 25760224; Hash = '360b82c4ca8b01a3b9f54173fbb87a9ea004eca0ac9ad0ba65b19f877b6704bf' }
    }
    # Windows libraries that locked crates link by name and rust-mingw does not carry.
    # Setup makes them from the definitions in the pinned Zig.
    ImportLibraries = 'advapi32','bcrypt','credui','ole32','oleaut32','secur32'
}
