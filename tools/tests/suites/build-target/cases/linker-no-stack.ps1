param($copy)
Edit-Tooling $copy '.cargo/config.toml' ', "-C", "link-arg=--stack=8388608"' ''
Assert-Findings (Get-LinkerFindings $copy) 'linker: .cargo/config.toml lacks --stack=8388608'
