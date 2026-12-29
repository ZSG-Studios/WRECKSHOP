param($copy)
Edit-Tooling $copy '.cargo/config.toml' 'rustflags = ' '# rustflags = '
Assert-Findings (Get-LinkerFindings $copy) @('linker: .cargo/config.toml lacks --stack=8388608',
    'linker: .cargo/config.toml lacks -Xlink=-lldignoreenv')
