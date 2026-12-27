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
    # Windows libraries that locked crates link by name and rust-mingw does not carry.
    # Setup makes them from the definitions in the pinned Zig.
    ImportLibraries = 'advapi32','bcrypt','credui','ole32','oleaut32','secur32'
}
