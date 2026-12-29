param($copy)
Edit-Tooling $copy '.cargo/config.toml' ', "-C", "link-arg=-Xlink=-lldignoreenv"' ''
Assert-Findings (Get-LinkerFindings $copy) 'linker: .cargo/config.toml lacks -Xlink=-lldignoreenv'
