param($copy)
Edit-Tooling $copy '.cargo/config.toml' '--stack=8388608' '--stack=1048576'
Assert-Findings (Get-LinkerFindings $copy) 'linker: .cargo/config.toml lacks --stack=8388608'
