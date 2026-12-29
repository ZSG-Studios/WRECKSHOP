@{
    Name = 'build-notices'
    Coordinator = 'run.ps1'
    Cases = @(
        @{ Id = 'rust-list'; File = 'cases/rust-list.ps1' }
        @{ Id = 'rust-texts'; File = 'cases/rust-texts.ps1' }
        @{ Id = 'website-list'; File = 'cases/website-list.ps1' }
        @{ Id = 'upstream-revisions'; File = 'cases/upstream-revisions.ps1' }
        @{ Id = 'tool-versions'; File = 'cases/tool-versions.ps1' }
        @{ Id = 'website-bundle'; File = 'cases/website-bundle.ps1' }
        @{ Id = 'literal-cache-home'; File = 'cases/literal-cache-home.ps1' }
    )
}
